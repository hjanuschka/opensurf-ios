import Foundation

public enum SearchEngine: String, CaseIterable, Identifiable, Codable {
    case duckDuckGo
    case ecosia
    case qwant
    case startpage
    case google

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .duckDuckGo: return "DuckDuckGo"
        case .ecosia: return "Ecosia (EU)"
        case .qwant: return "Qwant (EU)"
        case .startpage: return "Startpage (EU)"
        case .google: return "Google"
        }
    }

    public func searchURL(for query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        let template: String
        switch self {
        case .duckDuckGo: template = "https://duckduckgo.com/?q=\(encoded)"
        case .ecosia: template = "https://www.ecosia.org/search?q=\(encoded)"
        case .qwant: template = "https://www.qwant.com/?q=\(encoded)"
        case .startpage: template = "https://www.startpage.com/do/search?q=\(encoded)"
        case .google: template = "https://www.google.com/search?q=\(encoded)"
        }
        return URL(string: template)
    }
}

public enum URLResolver {
    /// Resolves user input from the address/search bar into either a direct web URL
    /// or a search engine query URL.
    public static func resolve(
        input: String,
        searchEngine: SearchEngine,
        preferHTTPS: Bool = true
    ) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Direct explicit scheme (http, https, about)
        if let explicit = URL(string: trimmed),
           let scheme = explicit.scheme?.lowercased(),
           ["http", "https", "about"].contains(scheme),
           (scheme == "about" || explicit.host != nil) {
            return explicit
        }

        // Reject spaces or obvious search queries
        if trimmed.contains(" ") {
            return searchEngine.searchURL(for: trimmed)
        }

        // Localhost or IPv4 address (e.g. localhost:8080, 127.0.0.1)
        if trimmed.hasPrefix("localhost") || isIPv4Like(trimmed) {
            return URL(string: "http://\(trimmed)")
        }

        // Domain-like input containing a dot (e.g. wpt.fyi/results or example.eu)
        if looksLikeHost(trimmed) {
            let scheme = preferHTTPS ? "https" : "http"
            return URL(string: "\(scheme)://\(trimmed)")
        }

        return searchEngine.searchURL(for: trimmed)
    }

    /// Validates an external URL opened via iOS URL scheme handling (`http`/`https`).
    /// Per Apple's Default Browser rules, incoming http/https URLs must navigate directly
    /// to the exact destination without unexpected redirection.
    public static func validatedExternalWebURL(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              url.host != nil else {
            return nil
        }
        return url
    }

    /// Formats a URL for compact display in the address bar.
    public static func displayHost(for url: URL?) -> String {
        guard let url else { return "" }
        if url.scheme == "about" { return url.absoluteString }
        if let host = url.host, !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return url.absoluteString
    }

    private static func looksLikeHost(_ value: String) -> Bool {
        guard value.contains("."),
              !value.hasPrefix("."),
              !value.hasSuffix(".") else {
            return false
        }
        let hostPart = value.split(separator: "/", maxSplits: 1).first.map(String.init) ?? value
        let withoutPort = hostPart.split(separator: ":", maxSplits: 1).first.map(String.init) ?? hostPart
        let labels = withoutPort.split(separator: ".")
        guard labels.count >= 2, let tld = labels.last, tld.count >= 2 else {
            return false
        }
        return tld.allSatisfy { $0.isLetter }
    }

    private static func isIPv4Like(_ value: String) -> Bool {
        let hostPart = value.split(separator: "/", maxSplits: 1).first.map(String.init) ?? value
        let withoutPort = hostPart.split(separator: ":", maxSplits: 1).first.map(String.init) ?? hostPart
        let octets = withoutPort.split(separator: ".")
        guard octets.count == 4 else { return false }
        return octets.allSatisfy { part in
            guard let num = Int(part) else { return false }
            return (0...255).contains(num)
        }
    }
}
