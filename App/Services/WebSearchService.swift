import Foundation

struct WebSearchResult: Sendable {
    let summaryText: String
    let sources: [WebSource]
    /// Wenn gesetzt (z. B. bei reinen Wetterabfragen), enthält dies eine 100 % verifizierte,
    /// direkt aus den Live-Messdaten gebaute deutsche Markdown-Antwort ohne Halluzinations-Risiko.
    let directVerifiedMarkdown: String?

    init(summaryText: String, sources: [WebSource], directVerifiedMarkdown: String? = nil) {
        self.summaryText = summaryText
        self.sources = sources
        self.directVerifiedMarkdown = directVerifiedMarkdown
    }

    var isEmpty: Bool {
        summaryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && sources.isEmpty
            && (directVerifiedMarkdown?.isEmpty ?? true)
    }
}

/// Kostenlose Live-Internetsuche ohne API-Key:
/// - Wetter: Echte DWD-Messstationen (Bright Sky, in Deutschland) + Open-Meteo (DWD ICON / weltweit) inkl. direktem Orts-Wetter-Link
/// - Aktuelle Nachrichten & Sport: Google News RSS (DE)
/// - Fakten & Wissen: Wikipedia DE API + DuckDuckGo Instant Answer API
final class WebSearchService: Sendable {
    static let shared = WebSearchService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 7
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    func resolve(intent: WebSearchIntent, fallbackPrompt: String) async -> WebSearchResult {
        switch intent {
        case .weather(let location):
            if let location, !location.isEmpty {
                let weather = await fetchWeather(for: location)
                if !weather.isEmpty { return weather }
            }

            // Kein Ortsname genannt → automatisch aktuellen GPS-Standort abrufen!
            let gpsResult = await LocationService.shared.fetchCurrentLocation()
            switch gpsResult {
            case .resolved(let loc):
                let weather = await fetchWeather(
                    latitude: loc.latitude,
                    longitude: loc.longitude,
                    placeLabel: loc.cityName ?? "deinem aktuellen Standort"
                )
                if !weather.isEmpty { return weather }
            case .denied:
                return WebSearchResult(
                    summaryText: "Standortzugriff ist für FoundationAI in den iOS-Einstellungen ausgeschaltet und es wurde keine Stadt genannt. Sag dem Nutzer freundlich, dass er entweder den Standortzugriff unter Einstellungen → Datenschutz → Ortungsdienste erlauben oder kurz seine Stadt nennen kann (erfinde KEINE Wetterdaten).",
                    sources: []
                )
            case .unavailable:
                break
            }

            return WebSearchResult(
                summaryText: "Der aktuelle Standort konnte gerade nicht ermittelt werden und es wurde keine Stadt genannt. Frag kurz nach der Stadt (erfinde KEINE Wetterdaten).",
                sources: []
            )

        case .currentLocation:
            let gpsResult = await LocationService.shared.fetchCurrentLocation()
            switch gpsResult {
            case .resolved(let loc):
                let city = loc.cityName ?? String(format: "%.3f, %.3f", loc.latitude, loc.longitude)
                return WebSearchResult(
                    summaryText: "Aktueller GPS-Standort des Nutzers: \(city) (Koordinaten: \(String(format: "%.4f", loc.latitude)), \(String(format: "%.4f", loc.longitude))).",
                    sources: []
                )
            case .denied:
                return WebSearchResult(
                    summaryText: "Standortzugriff wurde nicht erlaubt. Erkläre kurz, wie man ihn in den iOS-Einstellungen für FoundationAI einschaltet.",
                    sources: []
                )
            case .unavailable:
                return WebSearchResult(
                    summaryText: "Der GPS-Standort konnte gerade nicht ermittelt werden.",
                    sources: []
                )
            }

        case .liveSearch(let query):
            return await searchWeb(query: query)

        case .none:
            return await searchWeb(query: WebSearchHeuristics.cleanSearchQuery(from: fallbackPrompt))
        }
    }

    // MARK: - 1. Live-Wetter über Open-Meteo (kostenlos, ohne Key, per Stadtname ODER GPS)

    func fetchWeather(for cityName: String) async -> WebSearchResult {
        guard let encodedCity = cityName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let geoURL = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(encodedCity)&count=1&language=de&format=json") else {
            return WebSearchResult(summaryText: "", sources: [])
        }

        do {
            let (geoData, _) = try await session.data(from: geoURL)
            let geo = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: geoData)
            guard let place = geo.results?.first else {
                return WebSearchResult(
                    summaryText: "Für den Ort „\(cityName)“ wurden keine Wetterdaten gefunden. Erfinde keine eigenen Werte.",
                    sources: []
                )
            }

            let placeLabel = [place.name, place.admin1, place.country]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")

            return await fetchWeather(
                latitude: place.latitude,
                longitude: place.longitude,
                placeLabel: placeLabel,
                shortTitle: place.name
            )
        } catch {
            return WebSearchResult(summaryText: "", sources: [])
        }
    }

    func fetchWeather(
        latitude: Double,
        longitude: Double,
        placeLabel: String,
        shortTitle: String? = nil
    ) async -> WebSearchResult {
        let forecastURLString = "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&current=temperature_2m,apparent_temperature,weather_code,cloud_cover,is_day,wind_speed_10m,precipitation&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code&timezone=auto&forecast_days=3"
        guard let forecastURL = URL(string: forecastURLString) else {
            return WebSearchResult(summaryText: "", sources: [])
        }

        // Parallel abrufen: Open-Meteo (weltweit + 3-Tage-Vorhersage) & Bright Sky (echte DWD-Messstation in Deutschland).
        async let openMeteoTask = fetchOpenMeteo(url: forecastURL)
        async let dwdTask = fetchBrightSkyDWD(latitude: latitude, longitude: longitude)

        let forecast = await openMeteoTask
        let dwdObservation = await dwdTask

        guard forecast != nil || dwdObservation != nil else {
            return WebSearchResult(summaryText: "", sources: [])
        }

        let displayPlace = shortTitle ?? placeLabel
        let currentTemp: Double? = dwdObservation?.temperature ?? forecast?.current?.temperature_2m
        let feelsLikeTemp: Double? = forecast?.current?.apparent_temperature
        let isDay: Bool = (forecast?.current?.is_day ?? 1) == 1
        let cloudCover: Int? = dwdObservation?.cloudCover ?? forecast?.current?.cloud_cover
        let windSpeed: Double? = dwdObservation?.windSpeed ?? forecast?.current?.wind_speed_10m
        let precipitation: Double? = dwdObservation?.precipitation ?? forecast?.current?.precipitation

        let conditionText: String
        if let dwdIcon = dwdObservation?.icon {
            conditionText = Self.brightSkyDescription(icon: dwdIcon, cloudCover: cloudCover, isDay: isDay)
        } else if let code = forecast?.current?.weather_code {
            conditionText = Self.wmoDescription(code, isDay: isDay)
        } else {
            conditionText = "Aktuelle Daten"
        }

        let stationAttribution: String
        if let station = dwdObservation?.stationName, !station.isEmpty {
            let timeNote = dwdObservation?.localTimeHHMM.map { ", Stand \($0) Uhr" } ?? ""
            stationAttribution = "DWD-Station \(station)\(timeNote)"
        } else {
            stationAttribution = "Open-Meteo Live-Daten"
        }

        // 1. Prompt-Kontext fürs lokale Modell (mit ausgeschriebenen Minuszeichen gegen 3B-Halluzinationen!)
        var modelLines: [String] = ["VERIFIZIERTES LIVE-WETTER (\(stationAttribution)) für \(placeLabel):"]
        if let temp = currentTemp {
            let tempExplicit = WebSearchHeuristics.formatTemperatureExplicitForModel(temp, decimals: 1)
            let feelsExplicit = feelsLikeTemp.map {
                " (gefühlt \(WebSearchHeuristics.formatTemperatureExplicitForModel($0, decimals: 1)))"
            } ?? ""
            let cloudText = cloudCover.map { ", Bewölkung \($0) %" } ?? ""
            let windText = windSpeed.map { ", Wind \(GermanNumberFormatter.format($0, maxDecimals: 0)) km/h" } ?? ""
            let precipText = precipitation.map { ", Niederschlag \(GermanNumberFormatter.format($0, maxDecimals: 1)) mm" } ?? ""
            modelLines.append("- Aktuell: \(tempExplicit)\(feelsExplicit), \(conditionText)\(cloudText)\(windText)\(precipText)")
        }

        // 2. Direkt verifizierte, 100 % exakte deutsche Markdown-Antwort für reine Wetterfragen
        var mdLines: [String] = [
            "**Aktuelles Wetter in \(displayPlace)** *(\(stationAttribution))*"
        ]
        if let temp = currentTemp {
            let tempStr = WebSearchHeuristics.formatTemperature(temp, decimals: 1)
            if let feels = feelsLikeTemp, abs(feels - temp) >= 0.8 {
                let feelsStr = WebSearchHeuristics.formatTemperature(feels, decimals: 1)
                mdLines.append("- **Temperatur:** \(tempStr) *(gefühlt \(feelsStr))*")
            } else {
                mdLines.append("- **Temperatur:** \(tempStr)")
            }
        }

        if let clouds = cloudCover {
            mdLines.append("- **Wetter:** \(conditionText) *(\(clouds) % Bewölkung)*")
        } else {
            mdLines.append("- **Wetter:** \(conditionText)")
        }

        var extraBullets: [String] = []
        if let wind = windSpeed {
            extraBullets.append("**Wind:** \(GermanNumberFormatter.format(wind, maxDecimals: 0)) km/h")
        }
        if let precip = precipitation {
            extraBullets.append("**Niederschlag:** \(GermanNumberFormatter.format(precip, maxDecimals: 1)) mm")
        }
        if !extraBullets.isEmpty {
            mdLines.append("- " + extraBullets.joined(separator: " · "))
        }

        if let daily = forecast?.daily {
            let count = min(daily.time.count, daily.temperature_2m_max.count, daily.temperature_2m_min.count)
            if count > 0 {
                mdLines.append("")
                mdLines.append("| Tag | Tiefst | Höchst | Wetter | Regen |")
                mdLines.append("| --- | ---: | ---: | --- | ---: |")

                for i in 0..<min(3, count) {
                    let dayLabel = i == 0 ? "Heute" : (i == 1 ? "Morgen" : "Übermorgen")
                    let germanDate = GermanDateFormatter.formatISODate(daily.time[i])
                    let codeText = i < daily.weather_code.count ? Self.wmoDescription(daily.weather_code[i], isDay: true) : "–"
                    let rainVal = i < daily.precipitation_probability_max.count ? "\(daily.precipitation_probability_max[i]) %" : "–"
                    let minStr = WebSearchHeuristics.formatTemperature(daily.temperature_2m_min[i], decimals: 0)
                    let maxStr = WebSearchHeuristics.formatTemperature(daily.temperature_2m_max[i], decimals: 0)

                    mdLines.append("| \(dayLabel) (\(germanDate)) | \(minStr) | \(maxStr) | \(codeText) | \(rainVal) |")

                    let minExplicit = WebSearchHeuristics.formatTemperatureExplicitForModel(daily.temperature_2m_min[i], decimals: 0)
                    let maxExplicit = WebSearchHeuristics.formatTemperatureExplicitForModel(daily.temperature_2m_max[i], decimals: 0)
                    modelLines.append("- \(dayLabel) (\(germanDate)): Tiefstwert \(minExplicit), Höchstwert \(maxExplicit), \(codeText), Regenrisiko \(rainVal)")
                }
            }
        }

        let summary = modelLines.joined(separator: "\n")
        let verifiedMarkdown = mdLines.joined(separator: "\n")

        // Echte, direkt funktionierende Orts-Links (zeigen sofort das Wetter für genau diesen Ort statt einer API-Startseite!)
        let meteoblueURL = WebSearchHeuristics.weatherWebURL(latitude: latitude, longitude: longitude)
        let windyURL = WebSearchHeuristics.weatherRadarURL(latitude: latitude, longitude: longitude)

        let sources: [WebSource] = [
            WebSource(
                title: "Wetter in \(displayPlace)",
                urlString: meteoblueURL,
                publisher: "Wetter \(displayPlace) · meteoblue",
                snippet: modelLines.dropFirst().joined(separator: " | ")
            ),
            WebSource(
                title: "Wetterkarte \(displayPlace)",
                urlString: windyURL,
                publisher: "Wetterkarte \(displayPlace)",
                snippet: stationAttribution
            )
        ]

        return WebSearchResult(
            summaryText: summary,
            sources: sources,
            directVerifiedMarkdown: verifiedMarkdown
        )
    }

    private func fetchOpenMeteo(url: URL) async -> OpenMeteoForecastResponse? {
        do {
            let (weatherData, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return try JSONDecoder().decode(OpenMeteoForecastResponse.self, from: weatherData)
        } catch {
            return nil
        }
    }

    /// Fragt die kostenlose, schlüsselfreie DWD-Open-Data-Schnittstelle Bright Sky für echte deutsche Messstationen ab.
    private func fetchBrightSkyDWD(latitude: Double, longitude: Double) async -> BrightSkyObservation? {
        // Nur im erweiterten DWD-Abdeckungsbereich (Deutschland + direkte Nachbarregionen) abfragen.
        guard (46.5...55.5).contains(latitude), (5.5...15.5).contains(longitude),
              let url = URL(string: "https://api.brightsky.dev/current_weather?lat=\(latitude)&lon=\(longitude)") else {
            return nil
        }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 4
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(BrightSkyCurrentResponse.self, from: data)
            guard let w = decoded.weather, let temp = w.temperature else { return nil }

            let primarySource = decoded.sources?.first(where: { $0.id == w.source_id }) ?? decoded.sources?.first
            // Nur nutzen, wenn die DWD-Messstation wirklich in der Nähe liegt (< 45 km).
            if let dist = primarySource?.distance, dist > 45_000 {
                return nil
            }

            var hhmm: String?
            if let ts = w.timestamp {
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime]
                if let date = iso.date(from: ts) {
                    let df = DateFormatter()
                    df.locale = Locale(identifier: "de_DE")
                    df.dateFormat = "HH:mm"
                    hhmm = df.string(from: date)
                }
            }

            return BrightSkyObservation(
                temperature: temp,
                cloudCover: w.cloud_cover,
                windSpeed: w.wind_speed_10 ?? w.wind_speed_30 ?? w.wind_speed_60,
                precipitation: w.precipitation_60 ?? w.precipitation_10,
                icon: w.icon,
                stationName: primarySource?.station_name,
                localTimeHHMM: hhmm
            )
        } catch {
            return nil
        }
    }

    // MARK: - 2. Kombinierte Websuche (News RSS DE + Wikipedia DE + DuckDuckGo Instant)

    func searchWeb(query: String) async -> WebSearchResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return WebSearchResult(summaryText: "", sources: [])
        }

        async let newsTask = fetchGoogleNewsRSS(query: trimmed)
        async let wikiTask = fetchWikipediaDE(query: trimmed)
        async let ddgTask = fetchDuckDuckGoInstant(query: trimmed)

        let newsSources = await newsTask
        let wikiSources = await wikiTask
        let ddgSources = await ddgTask

        var merged: [WebSource] = []
        var seenURLs: Set<String> = []

        func appendUnique(_ list: [WebSource], maxCount: Int) {
            var added = 0
            for item in list {
                guard added < maxCount else { break }
                if !seenURLs.contains(item.urlString) {
                    seenURLs.insert(item.urlString)
                    merged.append(item)
                    added += 1
                }
            }
        }

        // Priorität: Aktuelle Nachrichten/Ergebnisse zuerst, dann DuckDuckGo-Fakten & Wikipedia.
        appendUnique(newsSources, maxCount: 4)
        appendUnique(ddgSources, maxCount: 2)
        appendUnique(wikiSources, maxCount: 2)

        let capped = Array(merged.prefix(6))
        let formatted = WebSearchHeuristics.formatWebContext(sources: capped)
        return WebSearchResult(summaryText: formatted, sources: capped)
    }

    // MARK: - Google News RSS (Deutsch, tagesaktuell, kein Key, kein CAPTCHA)

    private func fetchGoogleNewsRSS(query: String) async -> [WebSource] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://news.google.com/rss/search?q=\(encoded)&hl=de&gl=DE&ceid=DE:de") else {
            return []
        }

        do {
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 27_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            return RSSNewsParser.parse(data: data, limit: 4)
        } catch {
            return []
        }
    }

    // MARK: - Wikipedia DE Search API

    private func fetchWikipediaDE(query: String) async -> [WebSource] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://de.wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&srlimit=2&utf8=&format=json") else {
            return []
        }

        do {
            var req = URLRequest(url: url)
            req.setValue("FoundationAI/2.1 (komaLabs)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(WikipediaSearchResponse.self, from: data)
            return decoded.query.search.compactMap { hit in
                let cleanSnippet = Self.stripHTML(hit.snippet)
                let slug = hit.title.replacingOccurrences(of: " ", with: "_")
                    .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? hit.title
                return WebSource(
                    title: hit.title,
                    urlString: "https://de.wikipedia.org/wiki/\(slug)",
                    publisher: "Wikipedia",
                    snippet: cleanSnippet
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - DuckDuckGo Instant Answer API

    private func fetchDuckDuckGoInstant(query: String) async -> [WebSource] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.duckduckgo.com/?q=\(encoded)&format=json&no_html=1&skip_disambig=1&kl=de-de") else {
            return []
        }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let ddg = try JSONDecoder().decode(DuckDuckGoResponse.self, from: data)
            var results: [WebSource] = []

            if !ddg.AbstractText.isEmpty {
                results.append(
                    WebSource(
                        title: ddg.Heading.isEmpty ? query : ddg.Heading,
                        urlString: ddg.AbstractURL.isEmpty ? "https://duckduckgo.com/?q=\(encoded)" : ddg.AbstractURL,
                        publisher: ddg.AbstractSource.isEmpty ? "DuckDuckGo" : ddg.AbstractSource,
                        snippet: ddg.AbstractText
                    )
                )
            }

            if !ddg.Answer.isEmpty {
                results.append(
                    WebSource(
                        title: "Direktantwort",
                        urlString: "https://duckduckgo.com/?q=\(encoded)",
                        publisher: "DuckDuckGo",
                        snippet: ddg.Answer
                    )
                )
            }

            return results
        } catch {
            return []
        }
    }

    // MARK: - Helfer

    private static func stripHTML(_ html: String) -> String {
        html
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func brightSkyDescription(icon: String, cloudCover: Int?, isDay: Bool) -> String {
        switch icon {
        case "clear-day": return "Sonnig / Klar"
        case "clear-night": return "Klarer Nachthimmel"
        case "partly-cloudy-day": return "Teilweise bewölkt"
        case "partly-cloudy-night": return "Teilweise bewölkt (Nacht)"
        case "cloudy":
            if let c = cloudCover, c >= 85 { return "Stark bewölkt / Bedeckt" }
            return "Bewölkt"
        case "fog": return "Nebel"
        case "wind": return "Windig"
        case "rain": return "Regen"
        case "sleet": return "Schneeregen"
        case "snow": return "Schneefall"
        case "hail": return "Hagel"
        case "thunderstorm": return "Gewitter"
        default: return isDay ? "Wechselhaft" : "Bewölkt"
        }
    }

    private static func wmoDescription(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "Sonnig / Klar" : "Klarer Nachthimmel"
        case 1: isDay ? "Überwiegend sonnig" : "Überwiegend klar"
        case 2: "Teilweise bewölkt"
        case 3: "Stark bewölkt / Bedeckt"
        case 45: "Nebel"
        case 48: "Reifnebel"
        case 51, 53, 55: "Nieselregen"
        case 56, 57: "Gefrierender Nieselregen"
        case 61, 63, 65: "Regen"
        case 66, 67: "Gefrierender Regen"
        case 71, 73, 75: "Schneefall"
        case 77: "Schneegriesel"
        case 80, 81, 82: "Regenschauer"
        case 85, 86: "Schneeschauer"
        case 95: "Gewitter"
        case 96, 99: "Gewitter mit Hagel"
        default: "Wechselhaft"
        }
    }
}

private struct BrightSkyObservation: Sendable {
    let temperature: Double
    let cloudCover: Int?
    let windSpeed: Double?
    let precipitation: Double?
    let icon: String?
    let stationName: String?
    let localTimeHHMM: String?
}

private struct BrightSkyCurrentResponse: Decodable {
    struct Weather: Decodable {
        let source_id: Int?
        let timestamp: String?
        let temperature: Double?
        let cloud_cover: Int?
        let wind_speed_10: Double?
        let wind_speed_30: Double?
        let wind_speed_60: Double?
        let precipitation_10: Double?
        let precipitation_60: Double?
        let icon: String?
    }
    struct Source: Decodable {
        let id: Int
        let station_name: String?
        let distance: Double?
    }
    let weather: Weather?
    let sources: [Source]?
}

// MARK: - JSON- & XML-Antwortmodelle

private struct OpenMeteoGeocodingResponse: Decodable {
    struct Place: Decodable {
        let name: String
        let latitude: Double
        let longitude: Double
        let country: String?
        let admin1: String?
    }
    let results: [Place]?
}

private struct OpenMeteoForecastResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let apparent_temperature: Double
        let weather_code: Int
        let cloud_cover: Int?
        let is_day: Int?
        let wind_speed_10m: Double
        let precipitation: Double
    }
    struct Daily: Decodable {
        let time: [String]
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
        let precipitation_probability_max: [Int]
        let weather_code: [Int]
    }
    let current: Current?
    let daily: Daily?
}

private struct WikipediaSearchResponse: Decodable {
    struct Query: Decodable {
        struct Hit: Decodable {
            let title: String
            let snippet: String
        }
        let search: [Hit]
    }
    let query: Query
}

private struct DuckDuckGoResponse: Decodable {
    let Heading: String
    let AbstractText: String
    let AbstractSource: String
    let AbstractURL: String
    let Answer: String
}

private final class RSSNewsParser: NSObject, XMLParserDelegate {
    private var sources: [WebSource] = []
    private let limit: Int

    private var insideItem = false
    private var currentElement = ""
    private var itemTitle = ""
    private var itemLink = ""
    private var itemPubDate = ""
    private var itemSource = ""

    private init(limit: Int) {
        self.limit = limit
    }

    static func parse(data: Data, limit: Int) -> [WebSource] {
        let delegate = RSSNewsParser(limit: limit)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.sources
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        if elementName == "item" {
            insideItem = true
            itemTitle = ""
            itemLink = ""
            itemPubDate = ""
            itemSource = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem else { return }
        switch currentElement {
        case "title": itemTitle += string
        case "link": itemLink += string
        case "pubDate": itemPubDate += string
        case "source": itemSource += string
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "item" {
            insideItem = false
            let cleanTitle = itemTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanLink = itemLink.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanSource = itemSource.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanDate = itemPubDate.trimmingCharacters(in: .whitespacesAndNewlines)

            if !cleanTitle.isEmpty, !cleanLink.isEmpty, sources.count < limit {
                // Google News hängt oft " - Verlag" an den Titel an → sauber kürzen, wenn Publisher separat vorliegt.
                var displayTitle = cleanTitle
                if !cleanSource.isEmpty, displayTitle.hasSuffix(" - \(cleanSource)") {
                    displayTitle = String(displayTitle.dropLast(cleanSource.count + 3))
                }
                let snippet = cleanDate.isEmpty ? "" : "Veröffentlicht: \(cleanDate)"
                sources.append(
                    WebSource(
                        title: displayTitle,
                        urlString: cleanLink,
                        publisher: cleanSource.isEmpty ? "Nachrichten" : cleanSource,
                        snippet: snippet
                    )
                )
            }
        }
        currentElement = ""
    }
}
