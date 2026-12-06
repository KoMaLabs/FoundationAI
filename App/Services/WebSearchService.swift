import Foundation

struct WebSearchResult: Sendable {
    let summaryText: String
    let sources: [WebSource]

    var isEmpty: Bool {
        summaryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && sources.isEmpty
    }
}

/// Kostenlose Live-Internetsuche ohne API-Key:
/// - Wetter: Open-Meteo (Geocoding + 3-Tage-Vorhersage auf Deutsch)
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

        do {
            let (weatherData, _) = try await session.data(from: forecastURL)
            let forecast = try JSONDecoder().decode(OpenMeteoForecastResponse.self, from: weatherData)

            var lines: [String] = ["VERIFIZIERTES LIVE-WETTER (Open-Meteo) für \(placeLabel):"]
            if let current = forecast.current {
                let isDay = (current.is_day ?? 1) == 1
                let condition = Self.wmoDescription(current.weather_code, isDay: isDay)
                let cloudText = current.cloud_cover.map { ", Bewölkung \($0) %" } ?? ""
                let daylightText = isDay ? "Tag" : "Nacht / nach Sonnenuntergang"
                lines.append(
                    String(
                        format: "- Aktuell (%@): %.1f °C (gefühlt %.1f °C), %@%@, Wind %.0f km/h, Niederschlag %.1f mm",
                        daylightText,
                        current.temperature_2m,
                        current.apparent_temperature,
                        condition,
                        cloudText,
                        current.wind_speed_10m,
                        current.precipitation
                    )
                )
            }

            if let daily = forecast.daily {
                let count = min(daily.time.count, daily.temperature_2m_max.count, daily.temperature_2m_min.count)
                for i in 0..<min(3, count) {
                    let dayLabel = i == 0 ? "Heute" : (i == 1 ? "Morgen" : "Übermorgen")
                    let germanDate = GermanDateFormatter.formatISODate(daily.time[i])
                    let codeText = i < daily.weather_code.count ? Self.wmoDescription(daily.weather_code[i], isDay: true) : ""
                    let rainText = i < daily.precipitation_probability_max.count
                        ? ", Regenrisiko \(daily.precipitation_probability_max[i]) %"
                        : ""
                    lines.append(
                        String(
                            format: "- %@ (%@): Tiefstwert %.0f °C, Höchstwert %.0f °C, %@%@",
                            dayLabel,
                            germanDate,
                            daily.temperature_2m_min[i],
                            daily.temperature_2m_max[i],
                            codeText,
                            rainText
                        )
                    )
                }
            }

            let summary = lines.joined(separator: "\n")
            let titleName = shortTitle ?? placeLabel
            let source = WebSource(
                title: "Wetter in \(titleName)",
                urlString: "https://open-meteo.com/",
                publisher: "Open-Meteo",
                snippet: lines.dropFirst().joined(separator: " | ")
            )
            return WebSearchResult(summaryText: summary, sources: [source])
        } catch {
            return WebSearchResult(summaryText: "", sources: [])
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

    private static func wmoDescription(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "Sonnig / Klar" : "Klarer Nachthimmel"
        case 1: isDay ? "Überwiegend sonnig" : "Überwiegend klar"
        case 2: "Teilweise bewölkt"
        case 3: "Stark bewölkt / Bedeckt"
        case 45, 48: "Nebel"
        case 51, 53, 55: "Nieselregen"
        case 56, 57: "Gefrierender Nieselregen"
        case 61, 63, 65: "Regen"
        case 66, 67: "Gefrierender Regen"
        case 71, 73, 75, 77: "Schneefall"
        case 80, 81, 82: "Regenschauer"
        case 85, 86: "Schneeschauer"
        case 95: "Gewitter"
        case 96, 99: "Gewitter mit Hagel"
        default: "Wechselhaft"
        }
    }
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
