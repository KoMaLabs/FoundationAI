import Foundation
import Observation
import UIKit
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

    private static let pyodideVersion = "0.27.2"
    private let cacheDirectory: URL
    private let schemeHandler: PyodideOfflineSchemeHandler
    private var webView: WKWebView?
    private var isBootstrapped = false
    private var pendingRunContinuation: CheckedContinuation<PythonExecutionResult, Error>?
    private var pendingReadyContinuation: CheckedContinuation<Void, Error>?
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
        if let items = try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey]) {
            for url in items {
                if url.lastPathComponent == "pyodide.asm.wasm" {
                    hasCoreWasm = true
                }
                if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    total += Int64(size)
                }
            }
        }
        cachedBytes = total
        isOfflineReady = hasCoreWasm
    }

    func clearCache() {
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "pyBridge")
        webView = nil
        isBootstrapped = false
        isEngineLoaded = false
        statusText = "Cache geleert"
        refreshCacheStatus()
    }

    /// Lädt Python + numpy + matplotlib einmalig vor und speichert sie dauerhaft für den Flugmodus.
    func preloadForOffline() async throws {
        let warmupCode = """
        import math, statistics
        import numpy as np
        import matplotlib
        matplotlib.use("AGG")
        import matplotlib.pyplot as plt
        print("Python, NumPy und Matplotlib sind offline bereit.")
        """
        let result = try await execute(code: warmupCode)
        refreshCacheStatus()
        if !result.succeeded {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(
                domain: "PythonRunner",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: detail.isEmpty ? "Python-Pakete konnten nicht geladen werden." : detail]
            )
        }
    }

    func execute(code: String) async throws -> PythonExecutionResult {
        guard !isBusy else {
            throw NSError(
                domain: "PythonRunner",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Python führt gerade schon ein Skript aus."]
            )
        }

        isBusy = true
        runStartTime = Date()
        defer {
            isBusy = false
            refreshCacheStatus()
        }

        statusText = isEngineLoaded ? "Führt Python aus…" : "Startet Python-Engine…"
        try await ensureWebViewReady()

        let payloadData = try JSONSerialization.data(withJSONObject: ["code": code])
        guard let payloadString = String(data: payloadData, encoding: .utf8) else {
            throw NSError(domain: "PythonRunner", code: 2, userInfo: [NSLocalizedDescriptionKey: "Code konnte nicht vorbereitet werden."])
        }

        let result: PythonExecutionResult = try await withCheckedThrowingContinuation { continuation in
            self.pendingRunContinuation = continuation
            // Wichtig: `runPythonPayload` ist `async` und gibt ein JS-Promise zurück – `evaluateJavaScript`
            // lehnt Promise-Rückgaben mit „Nicht unterstützter Typ“ ab. Mit `void ...; true;` erhält WebKit
            // sauber `true`, während das echte Ergebnis per `pyBridge.postMessage` ankommt.
            self.webView?.evaluateJavaScript("void window.runPythonPayload(\(payloadString)); true;") { [weak self] _, error in
                if let error {
                    Task { @MainActor [weak self] in
                        guard let self, let pending = self.pendingRunContinuation else { return }
                        self.pendingRunContinuation = nil
                        pending.resume(throwing: error)
                    }
                }
            }
        }

        isEngineLoaded = true
        statusText = "Bereit"
        return result
    }

    private func ensureWebViewReady() async throws {
        if isBootstrapped, webView != nil { return }

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "pylocal")
        config.userContentController.add(self, name: "pyBridge")

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), configuration: config)
        self.webView = wv

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.pendingReadyContinuation = continuation
            wv.load(URLRequest(url: URL(string: "pylocal://app/index.html")!))
        }
        isBootstrapped = true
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
            if let pending = self.pendingReadyContinuation {
                self.pendingReadyContinuation = nil
                pending.resume()
            }

        case "status":
            if let text = body["text"] as? String {
                self.statusText = text
            }

        case "result":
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
            if let pending = self.pendingReadyContinuation {
                self.pendingReadyContinuation = nil
                pending.resume(throwing: err)
            }
            if let pending = self.pendingRunContinuation {
                self.pendingRunContinuation = nil
                pending.resume(throwing: err)
            }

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

      let pyodideInstance = null;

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
    `;

      window.runPythonPayload = async function(payload) {
        try {
          const pyodide = await ensurePyodide();
          const code = payload.code || '';

          if (/\\b(matplotlib|pyplot|numpy|np|PIL|Image|scipy|pandas|sympy)\\b/.test(code)) {
            post({ type: 'status', text: 'Lädt Python-Pakete (werden offline gecached)…' });
          } else {
            post({ type: 'status', text: 'Führt Python aus…' });
          }

          await pyodide.loadPackagesFromImports(code);
          pyodide.runPython(setupHelperPython);
          pyodide.globals.set('_fai_user_code', code);

          const runnerScript = `
    _fai_captured_images.clear()
    _fai_patch_matplotlib()
    _out = io.StringIO()
    _err = io.StringIO()
    _old_out, _old_err = sys.stdout, sys.stderr
    sys.stdout, sys.stderr = _out, _err
    _ok = True
    try:
        _ns = {'__name__': '__main__', 'show_image': show_image}
        exec(_fai_user_code, _ns, _ns)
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
