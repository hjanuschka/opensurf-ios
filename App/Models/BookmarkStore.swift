import Foundation

public struct BookmarkItem: Identifiable, Codable, Equatable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public let createdAt: Date

    public init(id: UUID = UUID(), title: String, urlString: String, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.createdAt = createdAt
    }

    public var url: URL? { URL(string: urlString) }
}

public struct HistoryEntry: Identifiable, Codable, Equatable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var visitedAt: Date

    public init(id: UUID = UUID(), title: String, urlString: String, visitedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.visitedAt = visitedAt
    }

    public var url: URL? { URL(string: urlString) }
}

/// Strictly on-device, sandboxed persistence for bookmarks, history, and preferences.
/// Zero cloud or cross-app state syncing (aligned with Apple Addendum LYL232 §3.2).
@MainActor
public final class LocalBrowserDataStore: ObservableObject {
    @Published public private(set) var bookmarks: [BookmarkItem] = []
    @Published public private(set) var history: [HistoryEntry] = []
    @Published public var searchEngine: SearchEngine {
        didSet { defaults.set(searchEngine.rawValue, forKey: Keys.searchEngine) }
    }
    @Published public var privacyConfig: BrowserPrivacyConfig {
        didSet {
            if let data = try? JSONEncoder().encode(privacyConfig) {
                defaults.set(data, forKey: Keys.privacyConfig)
            }
        }
    }

    private let defaults: UserDefaults
    private let maxHistoryCount = 300

    private enum Keys {
        static let bookmarks = "opensurf.bookmarks.v2"
        static let history = "opensurf.history.v1"
        static let searchEngine = "opensurf.searchEngine.v1"
        static let privacyConfig = "opensurf.privacyConfig.v1"
    }

    public static let starterBookmarks: [BookmarkItem] = [
        BookmarkItem(title: "WPT Web Samplers", urlString: "https://www.januschka.com/ios-samplers/"),
        BookmarkItem(title: "MDN Web Docs", urlString: "https://developer.mozilla.org/"),
        BookmarkItem(title: "Web Platform Tests", urlString: "https://wpt.fyi/"),
        BookmarkItem(title: "Open Web Advocacy", urlString: "https://open-web-advocacy.org/"),
        BookmarkItem(title: "Wikipedia", urlString: "https://www.wikipedia.org/"),
        BookmarkItem(title: "DuckDuckGo", urlString: "https://duckduckgo.com/")
    ]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawEngine = defaults.string(forKey: Keys.searchEngine),
           let parsed = SearchEngine(rawValue: rawEngine) {
            self.searchEngine = parsed
        } else {
            self.searchEngine = .duckDuckGo
        }

        if let privacyData = defaults.data(forKey: Keys.privacyConfig),
           let decoded = try? JSONDecoder().decode(BrowserPrivacyConfig.self, from: privacyData) {
            self.privacyConfig = decoded
        } else {
            self.privacyConfig = BrowserPrivacyConfig()
        }

        if let data = defaults.data(forKey: Keys.bookmarks),
           let decoded = try? JSONDecoder().decode([BookmarkItem].self, from: data) {
            self.bookmarks = decoded
        } else {
            self.bookmarks = Self.starterBookmarks
            persistBookmarks()
        }

        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            self.history = decoded
        }
    }

    public func isBookmarked(_ url: URL?) -> Bool {
        guard let urlString = url?.absoluteString else { return false }
        return bookmarks.contains(where: { $0.urlString == urlString })
    }

    public func toggleBookmark(title: String, url: URL) {
        let urlString = url.absoluteString
        if let idx = bookmarks.firstIndex(where: { $0.urlString == urlString }) {
            bookmarks.remove(at: idx)
        } else {
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            bookmarks.insert(
                BookmarkItem(title: cleanTitle.isEmpty ? URLResolver.displayHost(for: url) : cleanTitle, urlString: urlString),
                at: 0
            )
        }
        persistBookmarks()
    }

    public func removeBookmark(id: UUID) {
        bookmarks.removeAll(where: { $0.id == id })
        persistBookmarks()
    }

    public func recordVisit(url: URL, title: String) {
        let urlString = url.absoluteString
        history.removeAll(where: { $0.urlString == urlString })
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        history.insert(
            HistoryEntry(
                title: cleanTitle.isEmpty ? URLResolver.displayHost(for: url) : cleanTitle,
                urlString: urlString
            ),
            at: 0
        )
        if history.count > maxHistoryCount {
            history = Array(history.prefix(maxHistoryCount))
        }
        persistHistory()
    }

    public func clearHistory() {
        history = []
        persistHistory()
    }

    public func resetAllData() {
        bookmarks = Self.starterBookmarks
        history = []
        persistBookmarks()
        persistHistory()
    }

    private func persistBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            defaults.set(data, forKey: Keys.bookmarks)
        }
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Keys.history)
        }
    }
}
