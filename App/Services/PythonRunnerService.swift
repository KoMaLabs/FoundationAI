import Foundation
import Observation
import WebKit

struct PythonExecutionResult: Identifiable, Sendable {
    let id = UUID()
    let stdout: String
    let stderr: String
    let imageDataList: [Data]
    let durationSeconds: Double
    let succeeded: Bool

    var hasVisibleOutput: Bool {
        !stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !imageDataList.isEmpty
    }
}

/// Führt echtes Python 3 (CPython + numpy + matplotlib + Pillow + … via Pyodide/WebAssembly)
/// in einer unsichtbaren WKWebView aus und cached alle Dateien automatisch lokal für den Offline-Betrieb!
@MainActor
@Observable
final class PythonRunnerService: NSObject {
    static let shared = PythonRunnerService()

    var isEngineLoaded = false
    var isBusy = false
    var statusText: String = "Bereit"
    var cachedBytes: Int64 = 0
    var isOfflineReady: Bool = false
    var installedPackageIDs: Set<String> = []
    var downloadingPackageIDs: Set<String> = []

    private static let pyodideVersion = "0.27.2"
    private let cacheDirectory: URL
    private let schemeHandler: PyodideOfflineSchemeHandler
    private var webView: WKWebView?
    private var isBootstrapped = false
    private var pendingRunContinuation: CheckedContinuation<PythonExecutionResult, Error>?
    private var pendingReadyContinuation: CheckedContinuation<Void, Error>?
    private var readyTimeoutTask: Task<Void, Never>?
    private var runTimeoutTask: Task<Void, Never>?
    private var runStartTime = Date()

    private override init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base
            .appendingPathComponent("FoundationAI", isDirectory: true)
            .appendingPathComponent("PyodideCache", isDirectory: true)
            .appendingPathComponent("v\(Self.pyodideVersion)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheDirectory = dir
        self.schemeHandler = PyodideOfflineSchemeHandler(
            cacheDirectory: dir,
            remoteBaseURL: URL(string: "https://cdn.jsdelivr.net/pyodide/v\(Self.pyodideVersion)/full/")!
        )
        super.init()
        refreshCacheStatus()
    }

    var cachedSizeLabel: String {
        guard cachedBytes > 0 else { return "Noch nicht geladen" }
        let mb = Double(cachedBytes) / (1024.0 * 1024.0)
        return String(format: "%.1f MB lokal gespeichert", mb)
    }

    func refreshCacheStatus() {
        let fm = FileManager.default
        var total: Int64 = 0
        var hasCoreWasm = false
        var fileNames: [String] = []
        if let items = try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey]) {
            for url in items {
                let name = url.lastPathComponent
                fileNames.append(name)
                if name == "pyodide.asm.wasm" {
                    hasCoreWasm = true
                }
                if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    total += Int64(size)
                }
            }
        }
        cachedBytes = total
        isOfflineReady = hasCoreWasm
        installedPackageIDs = PythonPackageCatalog.detectInstalledIDs(fromCachedFileNames: fileNames)
    }

    var installedCoreCount: Int {
        PythonPackageCatalog.coreBundleIDs.filter { installedPackageIDs.contains($0) }.count
    }

    var isCoreBundleInstalled: Bool {
        isOfflineReady && installedCoreCount == PythonPackageCatalog.coreBundleIDs.count
    }

    func clearCache() {
        cancelPendingOperations(with: CancellationError())
        tearDownWebView()
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        statusText = "Cache geleert"
        refreshCacheStatus()
    }

    /// Bricht ein aktuell laufendes oder hängendes Python-Skript sauber ab und startet die WebKit-Engine beim nächsten Mal frisch.
    func cancelCurrentRun() {
        let err = NSError(
            domain: "PythonRunner",
            code: 5,
            userInfo: [NSLocalizedDescriptionKey: "Python-Ausführung wurde abgebrochen."]
        )
        cancelPendingOperations(with: err)
        tearDownWebView()
        isBusy = false
        statusText = "Abgebrochen"
    }

    private func tearDownWebView() {
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "pyBridge")
        webView?.stopLoading()
        webView = nil
        isBootstrapped = false
        isEngineLoaded = false
    }

    private func cancelPendingOperations(with error: Error) {
        readyTimeoutTask?.cancel()
        readyTimeoutTask = nil
        runTimeoutTask?.cancel()
        runTimeoutTask = nil

        if let pending = pendingReadyContinuation {
            pendingReadyContinuation = nil
            pending.resume(throwing: error)
        }
        if let pending = pendingRunContinuation {
            pendingRunContinuation = nil
            pending.resume(throwing: error)
        }
    }

    /// Lädt das Standard-Paket (NumPy, Matplotlib, Pillow, pandas, SciPy, SymPy & SQLite3)
    /// einmalig vor und speichert alle Dateien dauerhaft lokal für den Offline-Betrieb.
    func preloadForOffline() async throws {
        try await installPackages(PythonPackageCatalog.coreBundleIDs)
    }

    /// Lädt eine oder mehrere ausgewählte Python-Bibliotheken herunter und cached sie dauerhaft offline.
    func installPackages(_ packageIDs: [String]) async throws {
        let uniqueIDs = Array(NSOrderedSet(array: packageIDs)) as? [String] ?? packageIDs
        guard !uniqueIDs.isEmpty else { return }
        guard !isBusy else {
            throw NSError(
                domain: "PythonRunner",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Python führt gerade schon eine Aufgabe aus."]
            )
        }

        isBusy = true
        downloadingPackageIDs = Set(uniqueIDs)
        runStartTime = Date()
        defer {
            isBusy = false
            downloadingPackageIDs.removeAll()
            refreshCacheStatus()
        }

        statusText = isEngineLoaded ? "Lädt Python-Module…" : "Startet Python-Engine…"
        try await ensureWebViewReady()

        let payloadData = try JSONSerialization.data(withJSONObject: ["packages": uniqueIDs])
        guard let payloadString = String(data: payloadData, encoding: .utf8) else {
            throw NSError(domain: "PythonRunner", code: 2, userInfo: [NSLocalizedDescriptionKey: "Paketliste konnte nicht vorbereitet werden."])
        }

        let timeoutSeconds = min(300, max(90, uniqueIDs.count * 35))
        let result: PythonExecutionResult = try await withCheckedThrowingContinuation { continuation in
            self.pendingRunContinuation = continuation
            self.runTimeoutTask?.cancel()
            self.runTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                guard !Task.isCancelled, let self, let pending = self.pendingRunContinuation else { return }
                self.pendingRunContinuation = nil
                self.tearDownWebView()
                pending.resume(
                    throwing: NSError(
                        domain: "PythonRunner",
                        code: 6,
                        userInfo: [NSLocalizedDescriptionKey: "Der Modul-Download hat zu lange gedauert (\(timeoutSeconds) s). Bereits geladene Dateien bleiben gespeichert – versuche es einfach noch einmal."]
                    )
                )
            }

            self.webView?.evaluateJavaScript("void window.installPythonPackagesPayload(\(payloadString)); true;") { [weak self] _, error in
                if let error {
                    Task { @MainActor [weak self] in
                        guard let self, let pending = self.pendingRunContinuation else { return }
                        self.runTimeoutTask?.cancel()
                        self.runTimeoutTask = nil
                        self.pendingRunContinuation = nil
                        pending.resume(throwing: error)
                    }
                }
            }
        }

        runTimeoutTask?.cancel()
        runTimeoutTask = nil
        isEngineLoaded = true
        refreshCacheStatus()

        if !result.succeeded {
            statusText = "Fehler beim Laden"
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(
                domain: "PythonRunner",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: detail.isEmpty ? "Python-Module konnten nicht geladen werden. Prüfe kurz deine Internetverbindung." : detail]
            )
        }
        statusText = "Bereit"
    }

    func execute(code: String) async throws -> PythonExecutionResult {
        do {
            return try await executeOnce(code: code)
        } catch let error as NSError where error.domain == "PythonRunner" && error.code == 8 {
            // Falls iOS den unsichtbaren WebKit-Prozess im Hintergrund beendet hatte,
            // einmalig transparent frisch starten statt den Nutzer doppelt tippen zu lassen.
            return try await executeOnce(code: code)
        }
    }

    private func executeOnce(code: String) async throws -> PythonExecutionResult {
        guard !isBusy else {
            throw NSError(
                domain: "PythonRunner",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Python führt gerade schon ein Skript aus."]
            )
        }

        let sanitizedCode = PythonCodeSanitizer.sanitize(code)

        isBusy = true
        runStartTime = Date()
        defer {
            isBusy = false
            refreshCacheStatus()
        }

        statusText = isEngineLoaded ? "Führt Python aus…" : "Startet Python-Engine…"
        try await ensureWebViewReady()

        let payloadData = try JSONSerialization.data(withJSONObject: ["code": sanitizedCode])
        guard let payloadString = String(data: payloadData, encoding: .utf8) else {
            throw NSError(domain: "PythonRunner", code: 2, userInfo: [NSLocalizedDescriptionKey: "Code konnte nicht vorbereitet werden."])
        }

        let timeoutSeconds: Int = isEngineLoaded ? 60 : 120
        let result: PythonExecutionResult = try await withCheckedThrowingContinuation { continuation in
            self.pendingRunContinuation = continuation
            self.runTimeoutTask?.cancel()
            self.runTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                guard !Task.isCancelled, let self, let pending = self.pendingRunContinuation else { return }
                self.pendingRunContinuation = nil
                self.tearDownWebView()
                pending.resume(
                    throwing: NSError(
                        domain: "PythonRunner",
                        code: 6,
                        userInfo: [NSLocalizedDescriptionKey: "Die Python-Ausführung hat zu lange gedauert (\(timeoutSeconds) s) und wurde automatisch zurückgesetzt. Bitte prüfe das Skript (z. B. auf Endlosschleifen) oder starte es noch einmal."]
                    )
                )
            }

            // Wichtig: `runPythonPayload` ist `async` und gibt ein JS-Promise zurück – `evaluateJavaScript`
            // lehnt Promise-Rückgaben mit „Nicht unterstützter Typ“ ab. Mit `void ...; true;` erhält WebKit
            // sauber `true`, während das echte Ergebnis per `pyBridge.postMessage` ankommt.
            self.webView?.evaluateJavaScript("void window.runPythonPayload(\(payloadString)); true;") { [weak self] _, error in
                if let error {
                    Task { @MainActor [weak self] in
                        guard let self, let pending = self.pendingRunContinuation else { return }
                        self.runTimeoutTask?.cancel()
                        self.runTimeoutTask = nil
                        self.pendingRunContinuation = nil
                        pending.resume(throwing: error)
                    }
                }
            }
        }

        runTimeoutTask?.cancel()
        runTimeoutTask = nil
        isEngineLoaded = true
        statusText = "Bereit"
        return result
    }

    private func ensureWebViewReady() async throws {
        if isBootstrapped, webView != nil { return }

        tearDownWebView()

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "pylocal")
        config.userContentController.add(self, name: "pyBridge")

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), configuration: config)
        wv.navigationDelegate = self
        self.webView = wv

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.pendingReadyContinuation = continuation
            self.readyTimeoutTask?.cancel()
            self.readyTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self, let pending = self.pendingReadyContinuation else { return }
                self.pendingReadyContinuation = nil
                self.tearDownWebView()
                pending.resume(
                    throwing: NSError(
                        domain: "PythonRunner",
                        code: 7,
                        userInfo: [NSLocalizedDescriptionKey: "Die Python-Engine konnte nicht rechtzeitig gestartet werden (Zeitüberschreitung). Bitte tippe einfach noch einmal auf „Ausführen“."]
                    )
                )
            }
            wv.load(URLRequest(url: URL(string: "pylocal://app/index.html")!))
        }
        readyTimeoutTask?.cancel()
        readyTimeoutTask = nil
        isBootstrapped = true
    }
}

extension PythonRunnerService: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        tearDownWebView()
        cancelPendingOperations(with: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        tearDownWebView()
        cancelPendingOperations(with: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        let err = NSError(
            domain: "PythonRunner",
            code: 8,
            userInfo: [NSLocalizedDescriptionKey: "Das System hat die Python-Umgebung im Hintergrund beendet. Tippe einfach noch einmal auf „Ausführen“."]
        )
        tearDownWebView()
        cancelPendingOperations(with: err)
    }
}

extension PythonRunnerService: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else {
            return
        }

        switch type {
        case "pageReady":
            self.readyTimeoutTask?.cancel()
            self.readyTimeoutTask = nil
            if let pending = self.pendingReadyContinuation {
                self.pendingReadyContinuation = nil
                pending.resume()
            }

        case "status":
            if let text = body["text"] as? String {
                self.statusText = text
            }

        case "result":
            self.runTimeoutTask?.cancel()
            self.runTimeoutTask = nil
            guard let pending = self.pendingRunContinuation else { return }
            self.pendingRunContinuation = nil
            let stdout = (body["stdout"] as? String) ?? ""
            let stderr = (body["stderr"] as? String) ?? ""
            let ok = (body["ok"] as? Bool) ?? false
            let base64Images = (body["images"] as? [String]) ?? []
            let imageDatas = base64Images.compactMap { Data(base64Encoded: $0) }
            let duration = Date().timeIntervalSince(self.runStartTime)
            pending.resume(
                returning: PythonExecutionResult(
                    stdout: stdout,
                    stderr: stderr,
                    imageDataList: imageDatas,
                    durationSeconds: duration,
                    succeeded: ok
                )
            )

        case "fatal":
            let msg = (body["message"] as? String) ?? "Python-Engine konnte nicht geladen werden."
            let err = NSError(domain: "PythonRunner", code: 3, userInfo: [NSLocalizedDescriptionKey: msg])
            self.tearDownWebView()
            self.cancelPendingOperations(with: err)

        default:
            break
        }
    }
}

// MARK: - Lokaler Offline-Caching-SchemeHandler (pylocal://app & pylocal://cdn)

private final class PyodideOfflineSchemeHandler: NSObject, WKURLSchemeHandler, @unchecked Sendable {
    private let cacheDirectory: URL
    private let remoteBaseURL: URL
    private let session: URLSession
    private let lock = NSLock()
    private var stoppedTasks: Set<ObjectIdentifier> = []

    init(cacheDirectory: URL, remoteBaseURL: URL) {
        self.cacheDirectory = cacheDirectory
        self.remoteBaseURL = remoteBaseURL
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config)
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        if url.host == "app" {
            let html = Self.bootstrapHTML
            let data = Data(html.utf8)
            respond(task: urlSchemeTask, url: url, data: data, mimeType: "text/html; charset=utf-8")
            return
        }

        if url.host == "cdn" {
            let relativePath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !relativePath.isEmpty, !relativePath.contains("..") else {
                urlSchemeTask.didFailWithError(URLError(.badURL))
                return
            }

            let safeFileName = relativePath.replacingOccurrences(of: "/", with: "__")
            let cachedFile = cacheDirectory.appendingPathComponent(safeFileName)
            let mime = Self.mimeType(for: relativePath)

            // 1. Sofort aus dem lokalen Offline-Cache liefern, falls vorhanden!
            if let localData = try? Data(contentsOf: cachedFile), !localData.isEmpty {
                respond(task: urlSchemeTask, url: url, data: localData, mimeType: mime)
                return
            }

            // 2. Sonst einmalig vom CDN laden und dauerhaft lokal für Offline-Nutzung sichern!
            let remoteURL = remoteBaseURL.appendingPathComponent(relativePath)
            let taskID = ObjectIdentifier(urlSchemeTask)
            let dataTask = session.dataTask(with: remoteURL) { [weak self] data, response, error in
                guard let self, !self.isStopped(taskID) else { return }
                if let error {
                    urlSchemeTask.didFailWithError(error)
                    return
                }
                guard let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode),
                      let data else {
                    urlSchemeTask.didFailWithError(URLError(.cannotLoadFromNetwork))
                    return
                }
                try? data.write(to: cachedFile, options: [.atomic])
                self.respond(task: urlSchemeTask, url: url, data: data, mimeType: mime)
            }
            dataTask.resume()
            return
        }

        urlSchemeTask.didFailWithError(URLError(.unsupportedURL))
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        lock.lock()
        stoppedTasks.insert(ObjectIdentifier(urlSchemeTask))
        lock.unlock()
    }

    private func isStopped(_ id: ObjectIdentifier) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stoppedTasks.contains(id)
    }

    private func respond(task: any WKURLSchemeTask, url: URL, data: Data, mimeType: String) {
        let id = ObjectIdentifier(task)
        guard !isStopped(id) else { return }
        let headers: [String: String] = [
            "Content-Type": mimeType,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=31536000"
        ]
        if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) {
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        } else {
            task.didFailWithError(URLError(.cannotDecodeContentData))
        }
    }

    private static func mimeType(for path: String) -> String {
        let lower = path.lowercased()
        if lower.hasSuffix(".wasm") { return "application/wasm" }
        if lower.hasSuffix(".js") || lower.hasSuffix(".mjs") { return "application/javascript; charset=utf-8" }
        if lower.hasSuffix(".json") { return "application/json; charset=utf-8" }
        if lower.hasSuffix(".zip") || lower.hasSuffix(".whl") { return "application/zip" }
        if lower.hasSuffix(".svg") { return "image/svg+xml" }
        return "application/octet-stream"
    }

    private static let bootstrapHTML = """
    <!doctype html>
    <html>
    <head>
      <meta charset="utf-8" />
    </head>
    <body>
    <script>
      function post(msg) {
        window.webkit.messageHandlers.pyBridge.postMessage(msg);
      }

      window.onerror = function(message) {
        post({ type: 'fatal', message: 'Python-Engine-Fehler: ' + String(message) });
      };

      window.onunhandledrejection = function(event) {
        const reason = event && event.reason ? (event.reason.message || String(event.reason)) : 'Unbekannter Fehler';
        post({ type: 'fatal', message: 'Python-Engine-Fehler: ' + reason });
      };

      let pyodideInstance = null;
      let pyodideHelperReady = false;

      async function loadScript(src) {
        return new Promise((resolve, reject) => {
          const s = document.createElement('script');
          s.src = src;
          s.onload = resolve;
          s.onerror = () => reject(new Error('Python-Engine konnte nicht geladen werden. Für den allerersten Start wird kurz eine Internetverbindung benötigt – danach läuft Python komplett offline.'));
          document.head.appendChild(s);
        });
      }

      async function ensurePyodide() {
        if (pyodideInstance) return pyodideInstance;
        post({ type: 'status', text: 'Lädt Python-Engine (wird lokal gespeichert)…' });
        await loadScript('pylocal://cdn/pyodide.js');
        pyodideInstance = await loadPyodide({ indexURL: 'pylocal://cdn/' });
        return pyodideInstance;
      }

      const setupHelperPython = `
    import sys, io, base64, traceback

    _fai_captured_images = []

    def show_image(img):
        buf = io.BytesIO()
        img.save(buf, format='PNG')
        _fai_captured_images.append(base64.b64encode(buf.getvalue()).decode('ascii'))

    def _fai_patch_matplotlib():
        try:
            import matplotlib
            matplotlib.use('AGG')
            import matplotlib.pyplot as plt
            def _capture_show(*args, **kwargs):
                for num in plt.get_fignums():
                    fig = plt.figure(num)
                    buf = io.BytesIO()
                    fig.savefig(buf, format='png', dpi=180, bbox_inches='tight', facecolor='white')
                    _fai_captured_images.append(base64.b64encode(buf.getvalue()).decode('ascii'))
                plt.close('all')
            plt.show = _capture_show
        except Exception:
            pass
    def _fai_parse_number(raw):
        if isinstance(raw, (int, float)):
            return float(raw)
        import re
        m = re.search(r'-?[0-9]+(?:[.,][0-9]+)*', str(raw))
        if not m:
            return None
        s = m.group(0)
        if '.' in s and ',' in s:
            if s.rfind(',') > s.rfind('.'):
                s = s.replace('.', '').replace(',', '.')
            else:
                s = s.replace(',', '')
        elif s.count('.') > 1:
            s = s.replace('.', '')
        elif s.count(',') > 1:
            s = s.replace(',', '')
        elif s.count(',') == 1:
            s = s.replace(',', '.')
        try:
            return float(s)
        except Exception:
            return None

    def _fai_format_de(val, decimals=1):
        if abs(val - round(val)) < 1e-6:
            s = f"{int(round(val)):,}".replace(',', '.')
            return s
        s = f"{val:,.{decimals}f}".replace(',', '_').replace('.', ',').replace('_', '.')
        return s

    def _fai_normalize_date_labels(labels):
        import re
        iso_rx = re.compile(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$')
        years = {m.group(1) for lb in labels if (m := iso_rx.match(lb.strip()))}
        include_year = len(years) > 1
        out = []
        for lb in labels:
            m = iso_rx.match(lb.strip())
            if m:
                y, mo, d = m.group(1), m.group(2), m.group(3)
                out.append(f"{d}.{mo}.{y}" if include_year else f"{d}.{mo}.")
            else:
                out.append(lb)
        return out

    def createChart(dataPairs="", kind="line", title="Diagramm", unit="", valueMode="discrete", **kwargs):
        # Eingebaute Fallback-Brücke: Falls das On-Device-Modell createChart(...) in Python aufruft,
        # zeichnet diese Funktion sofort eine gestochen scharfe matplotlib-Grafik statt NameError zu werfen.
        import matplotlib
        matplotlib.use('AGG')
        import matplotlib.pyplot as plt
        _fai_patch_matplotlib()

        labels, values = [], []
        raw_input = dataPairs or kwargs.get('data') or kwargs.get('points') or ''
        if 'labels' in kwargs and 'values' in kwargs:
            labels = [str(x) for x in kwargs['labels']]
            values = [v for v in (_fai_parse_number(x) for x in kwargs['values']) if v is not None]
        elif isinstance(raw_input, dict):
            for k, v in raw_input.items():
                num = _fai_parse_number(v)
                if num is not None:
                    labels.append(str(k))
                    values.append(num)
        elif isinstance(raw_input, (list, tuple)):
            for item in raw_input:
                if isinstance(item, (list, tuple)) and len(item) >= 2:
                    num = _fai_parse_number(item[1])
                    if num is not None:
                        labels.append(str(item[0]))
                        values.append(num)
                elif isinstance(item, dict) and 'label' in item and 'value' in item:
                    num = _fai_parse_number(item['value'])
                    if num is not None:
                        labels.append(str(item['label']))
                        values.append(num)
                else:
                    s = str(item)
                    sep = '=' if '=' in s else (':' if ':' in s else None)
                    if sep:
                        idx = s.rfind(sep)
                        lb = s[:idx].strip(' -•*"' + chr(39))
                        num = _fai_parse_number(s[idx+1:])
                        if lb and num is not None:
                            labels.append(lb)
                            values.append(num)
        else:
            text = str(raw_input).replace(chr(10), ';')
            for part in text.replace('|', ';').split(';'):
                part = part.strip()
                if not part:
                    continue
                sep = '=' if '=' in part else (':' if ':' in part else None)
                if not sep:
                    continue
                idx = part.rfind(sep)
                lb = part[:idx].strip(' -•*"' + chr(39))
                num = _fai_parse_number(part[idx+1:])
                if lb and num is not None:
                    labels.append(lb)
                    values.append(num)

        if not labels or not values:
            print("Keine gültigen Datenpunkte für Diagramm gefunden.")
            return

        labels = _fai_normalize_date_labels(labels)
        kind_l = str(kind).strip().lower()
        mode_l = str(valueMode).strip().lower()
        fig, ax = plt.subplots(figsize=(6.4, 3.8), dpi=180)
        fig.patch.set_facecolor('white')
        ax.set_facecolor('white')
        accent = '#2F5BE0'

        if kind_l in ('pie', 'kreis', 'donut', 'torte'):
            ax.pie([max(0.0, v) for v in values], labels=labels, autopct='%1.1f%%', startangle=90)
        elif kind_l in ('bar', 'balken'):
            bars = ax.bar(labels, values, color=accent, width=0.56, zorder=3)
            for bar, val in zip(bars, values):
                ax.annotate(_fai_format_de(val), xy=(bar.get_x() + bar.get_width()/2, val),
                            xytext=(0, 5), textcoords='offset points', ha='center', va='bottom', fontsize=9, color='#333338')
            ax.grid(axis='y', linestyle='--', alpha=0.35, zorder=0)
        else:
            x = list(range(len(labels)))
            ax.plot(x, values, color=accent, linewidth=2.4, marker='o', markersize=6, zorder=4)
            ax.fill_between(x, values, color=accent, alpha=0.14, zorder=2)
            ax.set_xticks(x)
            ax.set_xticklabels(labels)
            for xi, val in zip(x, values):
                ax.annotate(_fai_format_de(val), xy=(xi, val), xytext=(0, 8),
                            textcoords='offset points', ha='center', va='bottom', fontsize=9, color='#333338')
            ax.grid(axis='y', linestyle='--', alpha=0.35, zorder=0)

        ax.set_title(str(title or 'Diagramm'), fontsize=13, fontweight='bold', pad=12, loc='left', color='#151517')
        if unit and kind_l not in ('pie', 'kreis', 'donut', 'torte'):
            ax.set_ylabel(str(unit), fontsize=10, color='#66666E')
        for spine in ('top', 'right'):
            if spine in ax.spines:
                ax.spines[spine].set_visible(False)

        if len(values) >= 2 and kind_l not in ('pie', 'kreis', 'donut', 'torte'):
            u = f" {unit}" if unit else ""
            if mode_l in ('cumulative', 'kumulativ', 'zählerstand', 'stand'):
                delta = values[-1] - values[0]
                sign = '+' if delta > 0 else ''
                footer = f"Δ {sign}{_fai_format_de(delta)}{u} · Stand {_fai_format_de(values[-1])}{u}"
            elif mode_l in ('level', 'zustand', 'messwert'):
                delta = values[-1] - values[0]
                sign = '+' if delta > 0 else ''
                footer = f"{_fai_format_de(min(values))}–{_fai_format_de(max(values))}{u} · Δ {sign}{_fai_format_de(delta)}{u}"
            else:
                footer = f"Σ {_fai_format_de(sum(values))}{u} · Ø {_fai_format_de(sum(values)/len(values))}{u}"
            fig.text(0.98, 0.015, footer, ha='right', va='bottom', fontsize=8.5, color='#66666E')

        plt.tight_layout(rect=[0, 0.04, 1, 1])
        plt.show()

    def _fai_sanitize_user_code(src):
        # Behebt automatisch typische 3B-On-Device-Muster wie "for a, b in strings: a, b = a.split('=')"
        # per sicherem Python-AST, ohne gültigen Python-Code zu verändern.
        import ast
        try:
            tree = ast.parse(src)
        except Exception:
            return src
        changed = False
        class _FixLoopSplit(ast.NodeTransformer):
            def visit_For(self, node):
                nonlocal changed
                self.generic_visit(node)
                if (isinstance(node.target, ast.Tuple) and len(node.target.elts) == 2
                        and all(isinstance(e, ast.Name) for e in node.target.elts)
                        and node.body and isinstance(node.body[0], ast.Assign)):
                    first_name = node.target.elts[0].id
                    val = node.body[0].value
                    if (isinstance(val, ast.Call) and isinstance(val.func, ast.Attribute)
                            and val.func.attr == 'split'
                            and isinstance(val.func.value, ast.Name)
                            and val.func.value.id == first_name):
                        node.target = ast.Name(id=first_name, ctx=ast.Store())
                        changed = True
                return node
        new_tree = _FixLoopSplit().visit(tree)
        if not changed:
            return src
        ast.fix_missing_locations(new_tree)
        return compile(new_tree, '<string>', 'exec')

    def _fai_install_seaborn_shim():
        # Leichtgewichtige Offline-Kompatibilitätsschicht, falls das Modell seaborn importiert
        # (seaborn ist in Pyodide 0.27.2 kein Builtin-Rad, lässt sich aber direkt über matplotlib zeichnen).
        if 'seaborn' in sys.modules:
            return
        import types
        sns_mod = types.ModuleType('seaborn')
        def _get_ax(ax=None):
            import matplotlib
            matplotlib.use('AGG')
            import matplotlib.pyplot as plt
            _fai_patch_matplotlib()
            return ax if ax is not None else plt.gca()
        def _resolve_xy(data=None, x=None, y=None):
            if data is not None:
                if isinstance(x, str) and hasattr(data, '__getitem__'):
                    x = data[x]
                if isinstance(y, str) and hasattr(data, '__getitem__'):
                    y = data[y]
            return x, y
        def set_theme(*args, **kwargs):
            pass
        def set_style(*args, **kwargs):
            pass
        def set_palette(*args, **kwargs):
            pass
        def despine(ax=None, **kwargs):
            target = _get_ax(ax)
            for sp in ('top', 'right'):
                if sp in target.spines:
                    target.spines[sp].set_visible(False)
        def lineplot(data=None, x=None, y=None, ax=None, marker=None, color=None, label=None, **kwargs):
            target = _get_ax(ax)
            xv, yv = _resolve_xy(data, x, y)
            if xv is not None and yv is not None:
                target.plot(xv, yv, marker=marker, color=color, label=label)
            elif yv is not None:
                target.plot(yv, marker=marker, color=color, label=label)
            elif data is not None:
                target.plot(data, marker=marker, color=color, label=label)
            return target
        def barplot(data=None, x=None, y=None, ax=None, color=None, **kwargs):
            target = _get_ax(ax)
            xv, yv = _resolve_xy(data, x, y)
            if xv is not None and yv is not None:
                target.bar(xv, yv, color=color)
            return target
        def scatterplot(data=None, x=None, y=None, ax=None, color=None, label=None, **kwargs):
            target = _get_ax(ax)
            xv, yv = _resolve_xy(data, x, y)
            if xv is not None and yv is not None:
                target.scatter(xv, yv, color=color, label=label)
            return target
        def histplot(data=None, x=None, bins='auto', ax=None, color=None, **kwargs):
            target = _get_ax(ax)
            vals = data[x] if (data is not None and isinstance(x, str)) else (x if x is not None else data)
            if vals is not None:
                target.hist(vals, bins=bins, color=color)
            return target
        def boxplot(data=None, x=None, y=None, ax=None, **kwargs):
            target = _get_ax(ax)
            vals = data[y] if (data is not None and isinstance(y, str)) else (y if y is not None else data)
            if vals is not None:
                target.boxplot(vals)
            return target
        def heatmap(data, annot=False, cmap='viridis', ax=None, **kwargs):
            import numpy as np
            target = _get_ax(ax)
            arr = np.asarray(data)
            im = target.imshow(arr, cmap=cmap, aspect='auto')
            if annot and arr.ndim == 2:
                for i in range(arr.shape[0]):
                    for j in range(arr.shape[1]):
                        target.text(j, i, f"{arr[i, j]:.2g}", ha='center', va='center', color='white')
            target.figure.colorbar(im, ax=target)
            return target
        sns_mod.set_theme = set_theme
        sns_mod.set_style = set_style
        sns_mod.set = set_theme
        sns_mod.set_palette = set_palette
        sns_mod.despine = despine
        sns_mod.lineplot = lineplot
        sns_mod.barplot = barplot
        sns_mod.scatterplot = scatterplot
        sns_mod.histplot = histplot
        sns_mod.boxplot = boxplot
        sns_mod.heatmap = heatmap
        sys.modules['seaborn'] = sns_mod

    create_chart = createChart
    `;

      window.installPythonPackagesPayload = async function(payload) {
        try {
          const pyodide = await ensurePyodide();
          const pkgs = Array.isArray(payload.packages) ? payload.packages : [];
          for (let i = 0; i < pkgs.length; i++) {
            const pkgName = String(pkgs[i]);
            post({ type: 'status', text: 'Lädt Modul ' + (i + 1) + '/' + pkgs.length + ': ' + pkgName + '…' });
            await pyodide.loadPackage([pkgName]);
          }
          post({
            type: 'result',
            ok: true,
            stdout: pkgs.length + ' Modul(e) lokal gespeichert.',
            stderr: '',
            images: []
          });
        } catch (err) {
          post({
            type: 'result',
            ok: false,
            stdout: '',
            stderr: String(err && err.message ? err.message : err),
            images: []
          });
        }
      };

      window.runPythonPayload = async function(payload) {
        try {
          const pyodide = await ensurePyodide();
          const code = payload.code || '';

          if (/\\b(matplotlib|pyplot|numpy|np|PIL|Image|scipy|pandas|sympy|sklearn|networkx|statsmodels|cv2|skimage|bs4|yaml|nltk|shapely|seaborn|sns|createChart|create_chart)\\b/.test(code)) {
            post({ type: 'status', text: 'Lädt Python-Module (werden offline gecached)…' });
          } else {
            post({ type: 'status', text: 'Führt Python aus…' });
          }

          try {
            await pyodide.loadPackagesFromImports(code);
          } catch (loadErr) {
            const msg = String(loadErr && loadErr.message ? loadErr.message : loadErr);
            post({
              type: 'result',
              ok: false,
              stdout: '',
              stderr: 'Ein benötigtes Python-Modul konnte nicht geladen werden (' + msg + '). Tipp: Öffne bei Internetverbindung Einstellungen -> Python-Module, um das Modul dauerhaft offline zu speichern.',
              images: []
            });
            return;
          }

          if (/\\b(createChart|create_chart|seaborn|sns)\\b/.test(code)) {
            await pyodide.loadPackage(['matplotlib', 'numpy']);
          }
          if (!pyodideHelperReady) {
            pyodide.runPython(setupHelperPython);
            pyodideHelperReady = true;
          }
          pyodide.globals.set('_fai_user_code', code);

          const runnerScript = `
    _fai_captured_images.clear()
    _fai_patch_matplotlib()
    _fai_install_seaborn_shim()
    _out = io.StringIO()
    _err = io.StringIO()
    _old_out, _old_err = sys.stdout, sys.stderr
    sys.stdout, sys.stderr = _out, _err
    _ok = True
    try:
        _ns = {'__name__': '__main__', 'show_image': show_image, 'createChart': createChart, 'create_chart': createChart}
        _fai_prepared = _fai_sanitize_user_code(_fai_user_code)
        exec(_fai_prepared, _ns, _ns)
        # Falls matplotlib-Figuren offen blieben ohne plt.show(), trotzdem erfassen!
        try:
            import matplotlib.pyplot as plt
            if plt.get_fignums():
                plt.show()
        except Exception:
            pass
    except Exception:
        _ok = False
        traceback.print_exc(file=_err)
    finally:
        sys.stdout, sys.stderr = _old_out, _old_err
    (_ok, _out.getvalue(), _err.getvalue(), list(_fai_captured_images))
    `;

          const res = pyodide.runPython(runnerScript).toJs();
          post({
            type: 'result',
            ok: Boolean(res[0]),
            stdout: String(res[1] || ''),
            stderr: String(res[2] || ''),
            images: Array.from(res[3] || [])
          });
        } catch (err) {
          post({
            type: 'result',
            ok: false,
            stdout: '',
            stderr: String(err && err.message ? err.message : err),
            images: []
          });
        }
      };

      post({ type: 'pageReady' });
    </script>
    </body>
    </html>
    """
}
