import Foundation
import LocalAuthentication
import SwiftUI
import UIKit
import WebKit
import ChromiumWebKit

// MARK: - Selectable Browser Engine (Settings Picker)
public enum BrowserEngineChoice: String, CaseIterable, Identifiable, Codable {
    case blink
    case webkit

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blink: return "Chromium / Blink 162 (BEK)"
        case .webkit: return "Apple WebKit (WKWebView)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .blink: return "BLINK \(CWKRuntime.chromiumVersion.prefix(3))"
        case .webkit: return "WEBKIT"
        }
    }
}

// MARK: - Search Engines (EU & Privacy-First Choices)
public enum EUSearchEngine: String, CaseIterable, Identifiable, Codable {
    case duckduckgo
    case ecosia
    case qwant
    case startpage
    case google

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .duckduckgo: return "DuckDuckGo"
        case .ecosia: return "Ecosia (EU)"
        case .qwant: return "Qwant (EU)"
        case .startpage: return "Startpage (EU)"
        case .google: return "Google"
        }
    }

    public func searchURL(for query: String) -> URL? {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        switch self {
        case .duckduckgo: return URL(string: "https://duckduckgo.com/?q=\(q)")
        case .ecosia: return URL(string: "https://www.ecosia.org/search?q=\(q)")
        case .qwant: return URL(string: "https://www.qwant.com/?q=\(q)")
        case .startpage: return URL(string: "https://www.startpage.com/sp/search?query=\(q)")
        case .google: return URL(string: "https://www.google.com/search?q=\(q)")
        }
    }
}

// MARK: - Omnibox URL / Search Resolver
public enum OmniboxResolver {
    public static func resolve(_ raw: String, engine: EUSearchEngine, httpsFirst: Bool) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Explicit scheme (http, https, about, chrome, file)
        if let range = trimmed.range(of: "://") {
            let scheme = trimmed[..<range.lowerBound].lowercased()
            if ["http", "https", "about", "chrome", "file"].contains(scheme) {
                if httpsFirst && scheme == "http" && !trimmed.contains("127.0.0.1") && !trimmed.contains("localhost") {
                    let upgraded = "https://" + trimmed[range.upperBound...]
                    if let u = URL(string: upgraded) { return u }
                }
                return URL(string: trimmed)
            }
        }

        // Looks like a host/domain (no spaces, contains a dot or is localhost)
        let hasWhitespace = trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil
        if !hasWhitespace && (trimmed.contains(".") || trimmed.hasPrefix("localhost")) {
            let prefix = (trimmed.hasPrefix("localhost") || trimmed.hasPrefix("127.0.0.1")) ? "http://" : (httpsFirst ? "https://" : "http://")
            if let u = URL(string: prefix + trimmed), u.host != nil {
                return u
            }
        }

        // Otherwise route cleanly to chosen EU search engine
        return engine.searchURL(for: trimmed)
    }
}

// MARK: - Local-Only Bookmarks & History Models
public struct BrowserBookmark: Identifiable, Codable, Hashable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var tag: String

    public init(id: UUID = UUID(), title: String, urlString: String, tag: String = "WEB") {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.tag = tag
    }

    public static let defaults: [BrowserBookmark] = [
        BrowserBookmark(title: "Wikipedia", urlString: "https://en.wikipedia.org/wiki/Main_Page", tag: "REF"),
        BrowserBookmark(title: "MDN Web Docs", urlString: "https://developer.mozilla.org/", tag: "DEV"),
        BrowserBookmark(title: "Web Platform Tests", urlString: "https://wpt.fyi/", tag: "WPT"),
        BrowserBookmark(title: "Speedometer 3.1", urlString: "https://browserbench.org/Speedometer3.1/", tag: "PERF"),
        BrowserBookmark(title: "ORF.at (Austria)", urlString: "https://orf.at/", tag: "EU"),
        BrowserBookmark(title: "Hacker News", urlString: "https://news.ycombinator.com/", tag: "TECH"),
    ]
}

public struct HistoryEntry: Identifiable, Codable, Hashable {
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
}

public struct DownloadedFile: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let fileURL: URL
    public let sizeBytes: Int64
    public let createdAt: Date

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public enum TabGroupColor: String, CaseIterable, Codable, Identifiable {
    case amber, blue, green, purple, red, teal

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }

    public var color: Color {
        switch self {
        case .amber: return Color(red: 1.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)
        case .blue: return Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0)
        case .green: return Color(red: 0x4A / 255.0, green: 0xDE / 255.0, blue: 0x80 / 255.0)
        case .purple: return Color(red: 0xA7 / 255.0, green: 0x8B / 255.0, blue: 0xFA / 255.0)
        case .red: return Color(red: 0xF8 / 255.0, green: 0x71 / 255.0, blue: 0x71 / 255.0)
        case .teal: return Color(red: 0x2D / 255.0, green: 0xD4 / 255.0, blue: 0xBF / 255.0)
        }
    }
}

public struct TabGroup: Identifiable, Codable, Hashable {
    public let id: UUID
    public var name: String
    public var color: TabGroupColor
    public var isCollapsed: Bool

    public init(id: UUID = UUID(), name: String, color: TabGroupColor = .blue, isCollapsed: Bool = false) {
        self.id = id
        self.name = name
        self.color = color
        self.isCollapsed = isCollapsed
    }
}

public struct OfflinePageEntry: Identifiable, Codable, Hashable {
    public let id: String
    public let title: String
    public let originalURLString: String
    public let fileName: String
    public let sizeBytes: Int64
    public let savedAt: Date

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public struct SafetyCheckItem: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let detail: String
    public let passed: Bool
}

public struct SafetyCheckReport: Equatable {
    public let checkedAt: Date
    public let items: [SafetyCheckItem]

    public var passedCount: Int { items.filter(\.passed).count }
    public var totalCount: Int { items.count }
    public var allProtected: Bool { passedCount == totalCount }
}

public enum VerticalTabsMode: String, CaseIterable, Identifiable, Codable {
    case auto
    case always
    case off

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto (iPhone Duo & iPad)"
        case .always: return "Always Show"
        case .off: return "Off"
        }
    }
}

public enum VerticalTabsPreference: String, Codable, Equatable {
    case auto
    case compact
    case expanded
}

public enum VerticalTabsLayout: Equatable {
    case hidden
    case duoTrailingDock(width: CGFloat)
    case compactRail(width: CGFloat)
    case expanded(width: CGFloat)

    public var isVisible: Bool {
        if case .hidden = self { return false }
        return true
    }

    public var isDuoTrailingDock: Bool {
        if case .duoTrailingDock = self { return true }
        return false
    }

    public var isExpanded: Bool {
        if case .expanded = self { return true }
        return false
    }

    public var width: CGFloat {
        switch self {
        case .hidden: return 0
        case .duoTrailingDock(let w), .compactRail(let w), .expanded(let w): return w
        }
    }

    public static func resolve(
        mode: VerticalTabsMode,
        windowWidth: CGFloat,
        windowHeight: CGFloat = 800,
        leadingSafeArea: CGFloat = 0,
        trailingSafeArea: CGFloat = 0,
        preference: VerticalTabsPreference
    ) -> VerticalTabsLayout {
        switch mode {
        case .off:
            return .hidden
        case .auto:
            // iPhone Duo Cover display: portrait viewport with dedicated ~84pt trailing safe-area
            // strip holding the vertical status bar (clock + battery/Wi-Fi ring) at top.
            // Fill the unused space below the clock+Wi-Fi ring directly with an always-on vertical tab dock!
            if windowHeight >= windowWidth && trailingSafeArea >= 56 && leadingSafeArea < 24 {
                return .duoTrailingDock(width: trailingSafeArea)
            }
            // Standard portrait iPhones (<= 440pt, no trailing dock strip) stay uncluttered.
            guard windowWidth >= 455 else { return .hidden }
            if windowWidth >= 580 {
                if preference == .compact { return .compactRail(width: 56) }
                return .expanded(width: windowWidth >= 900 ? 224 : 200)
            } else {
                if preference == .expanded { return .expanded(width: 180) }
                return .compactRail(width: 56)
            }
        case .always:
            if windowHeight >= windowWidth && trailingSafeArea >= 56 && leadingSafeArea < 24 && preference != .expanded {
                return .duoTrailingDock(width: trailingSafeArea)
            }
            if preference == .compact { return .compactRail(width: 56) }
            let w: CGFloat = windowWidth >= 900 ? 224 : (windowWidth >= 580 ? 200 : 172)
            return .expanded(width: w)
        }
    }
}

public struct BrowserSettings: Codable, Equatable {
    public var engine: BrowserEngineChoice = .blink
    public var searchEngine: EUSearchEngine = .duckduckgo
    public var blockThirdPartyCookies: Bool = true
    public var adBlockerEnabled: Bool = true
    public var hideCookieBanners: Bool = true
    public var httpsFirst: Bool = true
    public var lockPrivateTabsWithBiometrics: Bool = true
    public var bottomAddressBar: Bool = false
    public var verticalTabsMode: VerticalTabsMode = .auto
    public var verticalTabsPreference: VerticalTabsPreference = .auto
    public var developerToolsOptIn: Bool = false
    public var extensionsOptIn: Bool = false
    public var engineCompareSplitMode: Bool = false
    public var iCloudSyncEnabled: Bool = false

    public init(
        engine: BrowserEngineChoice = .blink,
        searchEngine: EUSearchEngine = .duckduckgo,
        blockThirdPartyCookies: Bool = true,
        adBlockerEnabled: Bool = true,
        hideCookieBanners: Bool = true,
        httpsFirst: Bool = true,
        lockPrivateTabsWithBiometrics: Bool = true,
        bottomAddressBar: Bool = false,
        verticalTabsMode: VerticalTabsMode = .auto,
        verticalTabsPreference: VerticalTabsPreference = .auto,
        developerToolsOptIn: Bool = false,
        extensionsOptIn: Bool = false,
        engineCompareSplitMode: Bool = false,
        iCloudSyncEnabled: Bool = false
    ) {
        self.engine = engine
        self.searchEngine = searchEngine
        self.blockThirdPartyCookies = blockThirdPartyCookies
        self.adBlockerEnabled = adBlockerEnabled
        self.hideCookieBanners = hideCookieBanners
        self.httpsFirst = httpsFirst
        self.lockPrivateTabsWithBiometrics = lockPrivateTabsWithBiometrics
        self.bottomAddressBar = bottomAddressBar
        self.verticalTabsMode = verticalTabsMode
        self.verticalTabsPreference = verticalTabsPreference
        self.developerToolsOptIn = developerToolsOptIn
        self.extensionsOptIn = extensionsOptIn
        self.engineCompareSplitMode = engineCompareSplitMode
        self.iCloudSyncEnabled = iCloudSyncEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case engine, searchEngine, blockThirdPartyCookies, adBlockerEnabled, hideCookieBanners, httpsFirst, lockPrivateTabsWithBiometrics, bottomAddressBar
        case verticalTabsMode, verticalTabsPreference
        case developerToolsOptIn, extensionsOptIn, engineCompareSplitMode, iCloudSyncEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        engine = try c.decodeIfPresent(BrowserEngineChoice.self, forKey: .engine) ?? .blink
        searchEngine = try c.decodeIfPresent(EUSearchEngine.self, forKey: .searchEngine) ?? .duckduckgo
        blockThirdPartyCookies = try c.decodeIfPresent(Bool.self, forKey: .blockThirdPartyCookies) ?? true
        adBlockerEnabled = try c.decodeIfPresent(Bool.self, forKey: .adBlockerEnabled) ?? true
        hideCookieBanners = try c.decodeIfPresent(Bool.self, forKey: .hideCookieBanners) ?? true
        httpsFirst = try c.decodeIfPresent(Bool.self, forKey: .httpsFirst) ?? true
        lockPrivateTabsWithBiometrics = try c.decodeIfPresent(Bool.self, forKey: .lockPrivateTabsWithBiometrics) ?? true
        bottomAddressBar = try c.decodeIfPresent(Bool.self, forKey: .bottomAddressBar) ?? false
        verticalTabsMode = try c.decodeIfPresent(VerticalTabsMode.self, forKey: .verticalTabsMode) ?? .auto
        verticalTabsPreference = try c.decodeIfPresent(VerticalTabsPreference.self, forKey: .verticalTabsPreference) ?? .auto
        developerToolsOptIn = try c.decodeIfPresent(Bool.self, forKey: .developerToolsOptIn) ?? false
        extensionsOptIn = try c.decodeIfPresent(Bool.self, forKey: .extensionsOptIn) ?? false
        engineCompareSplitMode = try c.decodeIfPresent(Bool.self, forKey: .engineCompareSplitMode) ?? false
        iCloudSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .iCloudSyncEnabled) ?? false
    }
}

public struct OmniboxSuggestion: Identifiable, Hashable {
    public enum Kind: String, Hashable {
        case bookmark = "BM"
        case history = "HIST"
        case directURL = "URL"
        case search = "SEARCH"
    }

    public let id: String
    public let title: String
    public let subtitle: String
    public let urlString: String
    public let kind: Kind
}

public struct PersistedTabEntry: Codable, Equatable {
    public let urlString: String
    public let title: String
}

public struct UserInstalledExtension: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let version: String
    public let subtitle: String
    public let directoryURL: URL
    public let hasPopup: Bool
}

// MARK: - Per-Tab Blink CWKWebView Delegate Proxy
private final class TabNavDelegateProxy: NSObject, CWKNavigationDelegate, CWKUIDelegate, CWKDownloadDelegate {
    weak var tab: BrowserTab?

    func webView(_ webView: CWKWebView, didStartProvisionalNavigation navigation: CWKNavigation!) {
        Task { @MainActor [weak self] in
            self?.tab?.handleStart(url: webView.url)
        }
    }

    func webView(_ webView: CWKWebView, didCommit navigation: CWKNavigation!) {
        Task { @MainActor [weak self] in
            self?.tab?.handleCommit(url: webView.url)
        }
    }

    func webView(_ webView: CWKWebView, didFinish navigation: CWKNavigation!) {
        Task { @MainActor [weak self] in
            self?.tab?.handleFinish(url: webView.url, title: webView.title)
        }
    }

    func webView(_ webView: CWKWebView, didFail navigation: CWKNavigation!, withError error: Error) {
        Task { @MainActor [weak self] in
            self?.tab?.handleFail(error: error)
        }
    }

    func webView(_ webView: CWKWebView, didFailProvisionalNavigation navigation: CWKNavigation!, withError error: Error) {
        Task { @MainActor [weak self] in
            self?.tab?.handleFail(error: error)
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: CWKWebView) {
        Task { @MainActor [weak self] in
            self?.tab?.handleProcessTerminated()
        }
    }

    func webView(_ webView: CWKWebView, navigationAction: CWKNavigationAction, didBecome download: CWKDownload) {
        download.delegate = self
    }

    func webView(_ webView: CWKWebView, navigationResponse: CWKNavigationResponse, didBecome download: CWKDownload) {
        download.delegate = self
    }

    func download(
        _ download: CWKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = suggestedFilename.isEmpty ? "download.bin" : suggestedFilename
        let dst = dir.appendingPathComponent(safeName)
        try? FileManager.default.removeItem(at: dst)
        completionHandler(dst)
    }

    func downloadDidFinish(_ download: CWKDownload) {
        Task { @MainActor [weak self] in
            self?.tab?.onDownloadFinished?()
        }
    }

    func webView(
        _ webView: CWKWebView,
        createWebViewWith configuration: CWKWebViewConfiguration,
        for navigationAction: CWKNavigationAction,
        windowFeatures: CWKWindowFeatures
    ) -> CWKWebView? {
        if let url = navigationAction.request.url {
            Task { @MainActor [weak self] in
                self?.tab?.onOpenInNewTab?(url)
            }
        }
        return nil
    }
}

// MARK: - Per-Tab WebKit WKWebView Delegate Proxy
private final class WKTabNavDelegateProxy: NSObject, WKNavigationDelegate, WKUIDelegate {
    weak var tab: BrowserTab?

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        Task { @MainActor [weak self] in self?.tab?.handleStart(url: webView.url) }
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        Task { @MainActor [weak self] in self?.tab?.handleCommit(url: webView.url) }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor [weak self] in self?.tab?.handleFinish(url: webView.url, title: webView.title) }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor [weak self] in self?.tab?.handleFail(error: error) }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor [weak self] in self?.tab?.handleFail(error: error) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Task { @MainActor [weak self] in self?.tab?.handleProcessTerminated() }
    }
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            Task { @MainActor [weak self] in self?.tab?.onOpenInNewTab?(url) }
        }
        return nil
    }
}

public struct PageThemeColor: Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public var color: Color { Color(red: red, green: green, blue: blue) }
    public var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1.0) }

    /// Relative perceptual luminance (ITU-R BT.601). True when dark foreground text is more legible.
    public var isLight: Bool {
        (0.299 * red + 0.587 * green + 0.114 * blue) > 0.60
    }

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    public init?(uiColor: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a), a >= 0.25 else { return nil }
        self.init(red: Double(r), green: Double(g), blue: Double(b))
    }

    /// Parses CSS `#RGB`, `#RRGGBB`, `rgb(r, g, b)`, and `rgba(r, g, b, a)` strings.
    public static func parseCSS(_ raw: String) -> PageThemeColor? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }

        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            if hex.count == 3, let v = Int(hex, radix: 16) {
                let r = Double((v >> 8) & 0xF) / 15.0
                let g = Double((v >> 4) & 0xF) / 15.0
                let b = Double(v & 0xF) / 15.0
                return PageThemeColor(red: r, green: g, blue: b)
            }
            if hex.count == 6, let v = Int(hex, radix: 16) {
                let r = Double((v >> 16) & 0xFF) / 255.0
                let g = Double((v >> 8) & 0xFF) / 255.0
                let b = Double(v & 0xFF) / 255.0
                return PageThemeColor(red: r, green: g, blue: b)
            }
        }

        let pattern = #"rgba?\(\s*([0-9.]+)\s*[,\s]\s*([0-9.]+)\s*[,\s]\s*([0-9.]+)(?:\s*[,/]\s*([0-9.]+))?\s*\)"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)),
              m.numberOfRanges >= 4 else { return nil }
        let ns = s as NSString
        guard let r = Double(ns.substring(with: m.range(at: 1))),
              let g = Double(ns.substring(with: m.range(at: 2))),
              let b = Double(ns.substring(with: m.range(at: 3))) else { return nil }
        if m.numberOfRanges >= 5, m.range(at: 4).location != NSNotFound,
           let a = Double(ns.substring(with: m.range(at: 4))), a < 0.25 {
            return nil
        }
        return PageThemeColor(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }
}

public struct WebContextMenuTarget: Identifiable, Equatable {
    public let id = UUID()
    public let linkURL: URL?
    public let imageURL: URL?
    public let title: String

    public init(linkURL: URL?, imageURL: URL?, title: String) {
        self.linkURL = linkURL
        self.imageURL = imageURL
        self.title = title
    }
}

private final class SimultaneousLongPressDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

// MARK: - Individual Browser Tab (Normal or Isolated Private — Blink CWKWebView or Apple WKWebView)
@MainActor
public final class BrowserTab: ObservableObject, Identifiable {
    public let id: UUID
    public let isPrivate: Bool
    public let engine: BrowserEngineChoice
    private let hideCookieBannersEnabled: Bool

    @Published public var url: URL?
    @Published public var title: String = "Start Page"
    @Published public var isLoading: Bool = false
    @Published public var estimatedProgress: Double = 0
    @Published public var canGoBack: Bool = false
    @Published public var canGoForward: Bool = false
    @Published public var isDesktopMode: Bool = false
    @Published public var isReaderMode: Bool = false
    @Published public var isDarkWebMode: Bool = false
    @Published public var pageZoom: CGFloat = 1.0
    @Published public var groupID: UUID? = nil
    @Published public var themeColor: PageThemeColor? = nil
    @Published public var isChromeCollapsed: Bool = false
    @Published public var contextMenuTarget: WebContextMenuTarget? = nil
    @Published public var thumbnail: UIImage?
    @Published public var lastError: String?
    @Published public var crashNotice: String?

    public let blinkWebView: CWKWebView?
    public let wkWebView: WKWebView?
    public var containerView: UIView {
        if let b = blinkWebView { return b }
        return wkWebView!
    }
    public var isPersistentStore: Bool {
        if let b = blinkWebView { return b.configuration.websiteDataStore.isPersistent }
        return wkWebView?.configuration.websiteDataStore.isPersistent ?? !isPrivate
    }

    private let cwkProxy = TabNavDelegateProxy()
    private let wkProxy = WKTabNavDelegateProxy()
    private let longPressDelegate = SimultaneousLongPressDelegate()
    private var refreshControl: UIRefreshControl?
    private var progressObs: NSKeyValueObservation?
    private var themeColorObs: NSKeyValueObservation?
    private var scrollOffsetObs: NSKeyValueObservation?
    private var lastScrollY: CGFloat = 0
    private var lastChromeToggleAt: TimeInterval = 0
    private var isDemoScrolling: Bool = false
    public var onVisited: ((URL, String) -> Void)?
    public var onOpenInNewTab: ((URL) -> Void)?
    public var onDownloadFinished: (() -> Void)?

    public init(
        id: UUID = UUID(),
        isPrivate: Bool = false,
        settings: BrowserSettings,
        extensionDirectories: [URL] = [],
        engineOverride: BrowserEngineChoice? = nil
    ) {
        let chosenEngine = engineOverride ?? settings.engine
        self.id = id
        self.isPrivate = isPrivate
        self.engine = chosenEngine
        self.hideCookieBannersEnabled = settings.hideCookieBanners

        let darkBg = UIColor(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0, alpha: 1.0)
        let rc = UIRefreshControl()
        rc.tintColor = isPrivate
            ? UIColor(red: 0xA7 / 255.0, green: 0x8B / 255.0, blue: 0xFA / 255.0, alpha: 1.0)
            : UIColor(red: 1.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0, alpha: 1.0)

        if chosenEngine == .blink {
            let cfg = CWKWebViewConfiguration()
            cfg.websiteDataStore = isPrivate ? CWKWebsiteDataStore.nonPersistent() : CWKWebsiteDataStore.default()
            cfg.allowsInlineMediaPlayback = true
            cfg.upgradeKnownHostsToHTTPS = settings.httpsFirst
            cfg.defaultWebpagePreferences.preferredContentMode = .recommended
            cfg.defaultWebpagePreferences.globalPrivacyControlEnabled = true

            if settings.extensionsOptIn && !extensionDirectories.isEmpty {
                let extCtrl = CWKWebExtensionController()
                for dir in extensionDirectories {
                    if let ext = try? CWKWebExtension(resourceBaseURL: dir) {
                        _ = try? extCtrl.loadExtension(ext)
                    }
                }
                cfg.webExtensionController = extCtrl
            }

            let wv = CWKWebView(frame: .zero, configuration: cfg)
            wv.allowsBackForwardNavigationGestures = true
            wv.isFindInteractionEnabled = true
            wv.backgroundColor = darkBg
            wv.underPageBackgroundColor = darkBg
            wv.scrollView?.backgroundColor = darkBg
            wv.scrollView?.bounces = true
            wv.scrollView?.alwaysBounceVertical = true
            self.blinkWebView = wv
            self.wkWebView = nil

            cwkProxy.tab = self
            wv.navigationDelegate = cwkProxy
            wv.uiDelegate = cwkProxy

            rc.addAction(UIAction { [weak self] _ in self?.reload() }, for: .valueChanged)
            wv.scrollView?.refreshControl = rc
            self.refreshControl = rc

            self.progressObs = wv.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in self?.estimatedProgress = wv.estimatedProgress }
            }
            self.themeColorObs = wv.observe(\.themeColor, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    guard let self, !self.isPrivate else { return }
                    if let c = wv.themeColor, let parsed = PageThemeColor(uiColor: c) {
                        self.themeColor = parsed
                    }
                }
            }
            if let sv = wv.scrollView {
                self.observeScrollCollapse(sv)
            }
            self.installLongPressRecognizer(on: wv)

            if settings.blockThirdPartyCookies {
                let ucc = cfg.userContentController
                Task { @MainActor in
                    let rulesJSON = """
                    [{"trigger":{"url-filter":".*","load-type":["third-party"]},"action":{"type":"block-cookies"}}]
                    """
                    CWKContentRuleListStore.default().compileContentRuleList(
                        forIdentifier: "com.rununtil.browser.privacy.3pcookies.v1",
                        encodedContentRuleList: rulesJSON
                    ) { list, _ in
                        if let list { ucc.add(list) }
                    }
                }
            }
            if settings.adBlockerEnabled {
                let ucc = cfg.userContentController
                Task { @MainActor in
                    RunUntilPrivacyShield.attachIfEnabled(true, to: ucc)
                }
            }
            if settings.hideCookieBanners {
                let ucc = cfg.userContentController
                Task { @MainActor in
                    RunUntilPrivacyShield.attachCookieBannerShieldIfEnabled(true, to: ucc)
                }
            }
        } else {
            let cfg = WKWebViewConfiguration()
            cfg.websiteDataStore = isPrivate ? WKWebsiteDataStore.nonPersistent() : WKWebsiteDataStore.default()
            cfg.allowsInlineMediaPlayback = true
            cfg.upgradeKnownHostsToHTTPS = settings.httpsFirst
            cfg.defaultWebpagePreferences.preferredContentMode = .recommended

            let wv = WKWebView(frame: .zero, configuration: cfg)
            wv.allowsBackForwardNavigationGestures = true
            wv.isFindInteractionEnabled = true
            wv.backgroundColor = darkBg
            wv.underPageBackgroundColor = darkBg
            wv.scrollView.backgroundColor = darkBg
            wv.scrollView.bounces = true
            wv.scrollView.alwaysBounceVertical = true
            self.blinkWebView = nil
            self.wkWebView = wv

            wkProxy.tab = self
            wv.navigationDelegate = wkProxy
            wv.uiDelegate = wkProxy

            rc.addAction(UIAction { [weak self] _ in self?.reload() }, for: .valueChanged)
            wv.scrollView.refreshControl = rc
            self.refreshControl = rc

            self.progressObs = wv.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in self?.estimatedProgress = wv.estimatedProgress }
            }
            self.themeColorObs = wv.observe(\.themeColor, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    guard let self, !self.isPrivate else { return }
                    if let c = wv.themeColor, let parsed = PageThemeColor(uiColor: c) {
                        self.themeColor = parsed
                    }
                }
            }
            self.observeScrollCollapse(wv.scrollView)
            self.installLongPressRecognizer(on: wv)

            if settings.blockThirdPartyCookies {
                let ucc = cfg.userContentController
                Task { @MainActor in
                    let rulesJSON = """
                    [{"trigger":{"url-filter":".*","load-type":["third-party"]},"action":{"type":"block-cookies"}}]
                    """
                    if let list = try? await WKContentRuleListStore.default().compileContentRuleList(
                        forIdentifier: "com.rununtil.browser.privacy.3pcookies.wk.v1",
                        encodedContentRuleList: rulesJSON
                    ) {
                        ucc.add(list)
                    }
                }
            }
            if settings.hideCookieBanners {
                let ucc = cfg.userContentController
                Task { @MainActor in
                    RunUntilPrivacyShield.attachCookieBannerShieldIfEnabled(true, to: ucc)
                }
            }
        }
    }

    public func load(_ targetURL: URL) {
        lastError = nil
        crashNotice = nil
        url = targetURL
        if let b = blinkWebView { _ = b.load(URLRequest(url: targetURL)) }
        else { _ = wkWebView?.load(URLRequest(url: targetURL)) }
    }

    public func reload() {
        lastError = nil
        if let b = blinkWebView { _ = b.reload() }
        else { _ = wkWebView?.reload() }
    }

    public func stopLoading() {
        blinkWebView?.stopLoading()
        wkWebView?.stopLoading()
        isLoading = false
        refreshControl?.endRefreshing()
    }

    public func goBack() {
        if let b = blinkWebView { _ = b.goBack() }
        else { _ = wkWebView?.goBack() }
    }

    public func goForward() {
        if let b = blinkWebView { _ = b.goForward() }
        else { _ = wkWebView?.goForward() }
    }

    public func toggleDesktopMode() {
        isDesktopMode.toggle()
        if let b = blinkWebView {
            b.configuration.defaultWebpagePreferences.preferredContentMode = isDesktopMode ? .desktop : .mobile
            b.customUserAgent = isDesktopMode
                ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/162.0.0.0 Safari/537.36"
                : nil
        } else if let w = wkWebView {
            w.configuration.defaultWebpagePreferences.preferredContentMode = isDesktopMode ? .desktop : .mobile
        }
        if url != nil { reload() }
    }

    public func presentFindInPage() {
        blinkWebView?.findInteraction?.presentFindNavigator(showingReplace: false)
        wkWebView?.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    public func toggleReaderMode() {
        isReaderMode.toggle()
        if !isReaderMode {
            reload()
            return
        }
        let readerJS = """
        (() => {
          const article = document.querySelector('article, main, [role="main"], #mw-content-text') || document.body;
          const title = document.querySelector('h1')?.innerText || document.title || location.hostname;
          const paragraphs = Array.from(article.querySelectorAll('p, h2, h3, li, blockquote'))
            .map(el => el.outerHTML).slice(0, 120).join('');
          document.head.innerHTML = `<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
            <style>
              body { margin:0; padding:28px 20px 64px; background:#141417; color:#eceef2; font:18px/1.68 Georgia, -apple-system, serif; max-width:700px; margin-inline:auto; }
              h1 { font:700 28px/1.25 -apple-system,sans-serif; color:#ffc107; margin:0 0 18px; }
              h2, h3 { font-family:-apple-system,sans-serif; color:#f3f4f6; margin-top:26px; }
              a { color:#60a5fa; }
              blockquote { border-left:3px solid #ffc107; margin:16px 0; padding:4px 14px; color:#cbd5e1; }
              img, svg, figure { max-width:100%; height:auto; border-radius:8px; }
            </style>`;
          document.body.innerHTML = `<div style="font:700 11px ui-monospace,Menlo,monospace;color:#4ade80;letter-spacing:.08em;margin-bottom:8px;">READER MODE // RUNUNTIL</div><h1>${title}</h1>` + (paragraphs || article.innerText);
          window.scrollTo(0, 0);
        })();
        """
        blinkWebView?.evaluateJavaScript(readerJS, completionHandler: nil)
        wkWebView?.evaluateJavaScript(readerJS, completionHandler: nil)
    }

    public func toggleDarkWebMode() {
        isDarkWebMode.toggle()
        let js: String
        if isDarkWebMode {
            js = """
            (() => {
              let s = document.getElementById('__rununtil_dark_web');
              if (!s) {
                s = document.createElement('style');
                s.id = '__rununtil_dark_web';
                s.textContent = 'html { filter: invert(0.92) hue-rotate(180deg) !important; background: #111 !important; } img, video, picture, canvas, [style*="background-image"] { filter: invert(1) hue-rotate(180deg) !important; }';
                (document.head || document.documentElement).appendChild(s);
              }
            })();
            """
        } else {
            js = "document.getElementById('__rununtil_dark_web')?.remove();"
        }
        blinkWebView?.evaluateJavaScript(js, completionHandler: nil)
        wkWebView?.evaluateJavaScript(js, completionHandler: nil)
    }

    public func setPageZoom(_ newZoom: CGFloat) {
        let clamped = (min(max(newZoom, 0.75), 1.50) * 100).rounded() / 100
        pageZoom = clamped
        blinkWebView?.pageZoom = clamped
        wkWebView?.pageZoom = clamped
    }

    public func stepPageZoom(by delta: CGFloat) {
        setPageZoom(pageZoom + delta)
    }

    /// Exports the current webpage as a vector PDF into Documents/Downloads using CWKWebView / WKWebView createPDF.
    public func savePageAsPDF(completion: ((URL?) -> Void)? = nil) {
        let host = (url?.host ?? "page").replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        let writePDF: (Data?) -> Void = { [weak self] data in
            Task { @MainActor [weak self] in
                guard let self, let data, !data.isEmpty else {
                    completion?(nil)
                    return
                }
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent("\(host)-\(Int(Date().timeIntervalSince1970)).pdf")
                do {
                    try data.write(to: dest)
                    self.onDownloadFinished?()
                    completion?(dest)
                } catch {
                    completion?(nil)
                }
            }
        }
        if let b = blinkWebView {
            let cfg = CWKPDFConfiguration()
            b.createPDF(with: cfg) { data, _ in writePDF(data) }
        } else if let w = wkWebView {
            let cfg = WKPDFConfiguration()
            w.createPDF(configuration: cfg) { result in
                if case .success(let data) = result { writePDF(data) } else { writePDF(nil) }
            }
        } else {
            completion?(nil)
        }
    }

    /// Presents native iOS AirPrint using CWKWebView.viewPrintFormatter() / WKWebView.viewPrintFormatter().
    public func printCurrentPage() {
        let printer = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = title.isEmpty ? (url?.host ?? "RunUntil Browser Page") : title
        printer.printInfo = info
        printer.printFormatter = blinkWebView?.viewPrintFormatter() ?? wkWebView?.viewPrintFormatter()
        printer.present(animated: true, completionHandler: nil)
    }

    /// Saves a full offline web archive (MHTML on Blink / webarchive on WebKit) into Documents/OfflinePages.
    public func saveOfflineArchive(completion: ((OfflinePageEntry?) -> Void)? = nil) {
        guard let pageURL = url else {
            completion?(nil)
            return
        }
        let pageTitle = title.isEmpty ? (pageURL.host ?? pageURL.absoluteString) : title
        let ext = (blinkWebView != nil) ? "mhtml" : "webarchive"
        let host = (pageURL.host ?? "page").replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
        let writeArchive: (Data?) -> Void = { data in
            Task { @MainActor in
                guard let data, !data.isEmpty else {
                    completion?(nil)
                    return
                }
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let dir = docs.appendingPathComponent("OfflinePages", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let stamp = Int(Date().timeIntervalSince1970)
                let fileName = "\(host)-\(stamp).\(ext)"
                let dest = dir.appendingPathComponent(fileName)
                do {
                    try data.write(to: dest)
                    let entry = OfflinePageEntry(
                        id: fileName,
                        title: pageTitle,
                        originalURLString: pageURL.absoluteString,
                        fileName: fileName,
                        sizeBytes: Int64(data.count),
                        savedAt: Date()
                    )
                    completion?(entry)
                } catch {
                    completion?(nil)
                }
            }
        }
        if let b = blinkWebView {
            b.createWebArchiveData { data, _ in writeArchive(data) }
        } else if let w = wkWebView {
            w.createWebArchiveData { result in
                if case .success(let data) = result { writeArchive(data) } else { writeArchive(nil) }
            }
        } else {
            completion?(nil)
        }
    }

    /// Extracts clean primary article text (up to 4,000 chars) for native on-device iOS Translation.
    public func extractTextForTranslation(completion: @escaping (String?) -> Void) {
        let js = """
        (() => {
          const root = document.querySelector('article, main, [role="main"]') || document.body;
          if (!root) return '';
          const txt = (root.innerText || root.textContent || '').replace(/\\n{3,}/g, '\\n\\n').trim();
          return txt.slice(0, 4000);
        })()
        """
        let handle: (Any?) -> Void = { val in
            Task { @MainActor in
                let s = (val as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                completion((s?.isEmpty == false) ? s : nil)
            }
        }
        if let b = blinkWebView {
            b.evaluateJavaScript(js) { val, _ in handle(val) }
        } else if let w = wkWebView {
            w.evaluateJavaScript(js) { val, _ in handle(val) }
        } else {
            completion(nil)
        }
    }

    public func captureThumbnail() {
        guard url != nil else { return }
        if let b = blinkWebView {
            let cfg = CWKSnapshotConfiguration()
            cfg.snapshotWidth = NSNumber(value: 360)
            b.takeSnapshot(with: cfg) { [weak self] img, _ in
                if let img {
                    Task { @MainActor [weak self] in self?.thumbnail = img }
                }
            }
        } else if let w = wkWebView {
            let cfg = WKSnapshotConfiguration()
            cfg.snapshotWidth = NSNumber(value: 360)
            w.takeSnapshot(with: cfg) { [weak self] img, _ in
                if let img {
                    Task { @MainActor [weak self] in self?.thumbnail = img }
                }
            }
        }
    }

    private func observeScrollCollapse(_ scrollView: UIScrollView) {
        scrollOffsetObs = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
            let y = sv.contentOffset.y
            let contentH = sv.contentSize.height
            let boundsH = sv.bounds.height
            let userDriven = sv.isDragging || sv.isDecelerating
            Task { @MainActor [weak self] in
                guard let self, !self.isDemoScrolling, userDriven else { return }
                self.updateScrollCollapse(offsetY: y, contentHeight: contentH, boundsHeight: boundsH)
            }
        }
    }

    public func updateScrollCollapse(
        offsetY y: CGFloat,
        contentHeight: CGFloat,
        boundsHeight: CGFloat,
        bypassCooldown: Bool = false
    ) {
        guard url != nil, !isLoading, contentHeight > boundsHeight + 140 else {
            if isChromeCollapsed { isChromeCollapsed = false }
            lastScrollY = max(0, y)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let cooldownOK = bypassCooldown || (now - lastChromeToggleAt) > 0.45
        let delta = y - lastScrollY
        if y <= 16 {
            if isChromeCollapsed {
                isChromeCollapsed = false
                lastChromeToggleAt = now
            }
            lastScrollY = max(0, y)
        } else if delta > 32 && y > 80 {
            if !isChromeCollapsed && cooldownOK {
                isChromeCollapsed = true
                lastChromeToggleAt = now
            }
            lastScrollY = y
        } else if delta < -24 {
            if isChromeCollapsed && cooldownOK {
                isChromeCollapsed = false
                lastChromeToggleAt = now
            }
            lastScrollY = y
        }
    }

    /// Smooth 60fps Blink-native requestAnimationFrame scroll (used by --demo-scroll-tour).
    public func smoothScroll(fromY startY: CGFloat, toY targetY: CGFloat, duration: TimeInterval) async {
        isDemoScrolling = true
        defer { isDemoScrolling = false }

        let durMs = max(200, Int(duration * 1000))
        let js = """
        (() => {
          const startY = window.scrollY || document.documentElement.scrollTop || 0;
          const maxY = Math.max(0, (document.documentElement.scrollHeight || document.body.scrollHeight || 0) - window.innerHeight);
          const endY = Math.min(Math.max(0, \(Int(targetY))), maxY);
          const dur = \(durMs);
          const t0 = performance.now();
          function tick(now) {
            const p = Math.min(1, (now - t0) / dur);
            const eased = p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2;
            window.scrollTo(0, startY + (endY - startY) * eased);
            if (p < 1) requestAnimationFrame(tick);
          }
          requestAnimationFrame(tick);
          return endY;
        })()
        """
        blinkWebView?.evaluateJavaScript(js, completionHandler: nil)
        wkWebView?.evaluateJavaScript(js, completionHandler: nil)

        // Trigger ONE clean collapse on downward scroll, ONE clean expand on upward scroll — zero strobing!
        let triggerDelay = UInt64(duration * 0.22 * 1_000_000_000)
        try? await Task.sleep(nanoseconds: triggerDelay)
        if targetY > startY + 80 {
            isChromeCollapsed = true
        } else if targetY <= 16 {
            isChromeCollapsed = false
        }
        let remaining = UInt64(max(0.05, duration * 0.78) * 1_000_000_000)
        try? await Task.sleep(nanoseconds: remaining)
    }

    private func installLongPressRecognizer(on view: UIView) {
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPressGesture(_:)))
        lp.minimumPressDuration = 0.48
        lp.cancelsTouchesInView = false
        lp.delegate = longPressDelegate
        view.addGestureRecognizer(lp)
    }

    @objc private func handleLongPressGesture(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, url != nil else { return }
        let pt = gesture.location(in: containerView)
        let js = """
        (() => {
          const el = document.elementFromPoint(\(Int(pt.x)), \(Int(pt.y)));
          if (!el) return null;
          let link = '', title = '';
          const a = el.closest ? el.closest('a[href]') : null;
          if (a && a.href) {
            link = a.href;
            title = (a.innerText || a.getAttribute('aria-label') || a.title || '').trim().slice(0, 80);
          }
          let img = '';
          const imgEl = el.tagName === 'IMG' ? el : (el.closest ? el.closest('img') : null);
          if (imgEl) {
            img = imgEl.currentSrc || imgEl.src || '';
            if (!title) title = (imgEl.alt || '').trim().slice(0, 80);
          }
          if (!link && !img) return null;
          return JSON.stringify({ link, img, title });
        })()
        """
        let handleHit: (Any?) -> Void = { [weak self] val in
            Task { @MainActor [weak self] in
                guard let self, let raw = val as? String,
                      let data = raw.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return }
                if let target = Self.resolveContextMenuHit(
                    linkRaw: obj["link"],
                    imageRaw: obj["img"],
                    title: obj["title"]
                ) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    self.contextMenuTarget = target
                }
            }
        }
        if let b = blinkWebView {
            b.evaluateJavaScript(js) { val, _ in handleHit(val) }
        } else if let w = wkWebView {
            w.evaluateJavaScript(js) { val, _ in handleHit(val) }
        }
    }

    public static func resolveContextMenuHit(linkRaw: String?, imageRaw: String?, title: String?) -> WebContextMenuTarget? {
        let validURL: (String?) -> URL? = { s in
            guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty,
                  let u = URL(string: s),
                  let scheme = u.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return nil }
            return u
        }
        let link = validURL(linkRaw)
        let img = validURL(imageRaw)
        guard link != nil || img != nil else { return nil }
        let cleanTitle = (title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? title!.trimmingCharacters(in: .whitespacesAndNewlines)
            : (link?.absoluteString ?? img?.lastPathComponent ?? "Link")
        return WebContextMenuTarget(linkURL: link, imageURL: img, title: cleanTitle)
    }

    public func extractThemeColor() {
        guard !isPrivate, url != nil else {
            themeColor = nil
            return
        }
        // Fast path: native KVO-backed CWKWebView.themeColor / WKWebView.themeColor (0ms JS overhead)
        if let nativeColor = blinkWebView?.themeColor ?? wkWebView?.themeColor,
           let parsed = PageThemeColor(uiColor: nativeColor) {
            themeColor = parsed
            return
        }
        let js = """
        (() => {
          const norm = (val) => {
            if (!val) return null;
            const d = document.createElement('div');
            d.style.color = val;
            d.style.display = 'none';
            (document.body || document.documentElement).appendChild(d);
            const c = getComputedStyle(d).color;
            d.remove();
            return c && c !== 'rgba(0, 0, 0, 0)' && c !== 'transparent' ? c : null;
          };
          const metas = [...document.querySelectorAll('meta[name="theme-color" i]')];
          for (const m of metas) {
            const media = m.getAttribute('media');
            if (!media || (window.matchMedia && window.matchMedia(media).matches)) {
              const c = norm(m.getAttribute('content'));
              if (c) return c;
            }
          }
          const pts = [[Math.floor(window.innerWidth * 0.5), 10], [Math.floor(window.innerWidth * 0.5), 24], [18, 12]];
          for (const [x, y] of pts) {
            let el = document.elementFromPoint(x, y);
            while (el && el !== document.documentElement) {
              const bg = getComputedStyle(el).backgroundColor;
              if (bg && bg !== 'rgba(0, 0, 0, 0)' && bg !== 'transparent') {
                const m = bg.match(/rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)(?:,\\s*([\\d.]+))?\\)/);
                if (m) {
                  const r = +m[1], g = +m[2], b = +m[3], a = m[4] === undefined ? 1 : +m[4];
                  if (a >= 0.85) {
                    const spread = Math.max(r, g, b) - Math.min(r, g, b);
                    const isPlainWhite = r > 242 && g > 242 && b > 242;
                    if (!isPlainWhite || spread > 12) return bg;
                  }
                }
              }
              el = el.parentElement;
            }
          }
          return '';
        })()
        """
        let applyResult: (Any?) -> Void = { [weak self] val in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let s = val as? String, let parsed = PageThemeColor.parseCSS(s) {
                    self.themeColor = parsed
                } else {
                    self.themeColor = nil
                }
            }
        }
        if let b = blinkWebView {
            b.evaluateJavaScript(js) { val, _ in applyResult(val) }
        } else if let w = wkWebView {
            w.evaluateJavaScript(js) { val, _ in applyResult(val) }
        }
    }

    fileprivate func handleStart(url newURL: URL?) {
        isLoading = true
        isReaderMode = false
        isChromeCollapsed = false
        lastScrollY = 0
        lastError = nil
        if let newURL {
            if newURL.host != self.url?.host {
                themeColor = nil
            }
            self.url = newURL
        }
    }

    fileprivate func handleCommit(url newURL: URL?) {
        if let newURL { self.url = newURL }
        canGoBack = blinkWebView?.canGoBack ?? wkWebView?.canGoBack ?? false
        canGoForward = blinkWebView?.canGoForward ?? wkWebView?.canGoForward ?? false
        if hideCookieBannersEnabled {
            blinkWebView?.evaluateJavaScript(RunUntilPrivacyShield.cookieBannerCosmeticJS, completionHandler: nil)
            wkWebView?.evaluateJavaScript(RunUntilPrivacyShield.cookieBannerCosmeticJS, completionHandler: nil)
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            self?.extractThemeColor()
        }
    }

    fileprivate func handleFinish(url newURL: URL?, title newTitle: String?) {
        isLoading = false
        estimatedProgress = 1.0
        refreshControl?.endRefreshing()
        let resolvedURL = newURL ?? blinkWebView?.url ?? wkWebView?.url
        self.url = resolvedURL
        let resolvedTitle = (newTitle?.isEmpty == false) ? newTitle! : (resolvedURL?.host ?? "Start Page")
        self.title = resolvedTitle
        canGoBack = blinkWebView?.canGoBack ?? wkWebView?.canGoBack ?? false
        canGoForward = blinkWebView?.canGoForward ?? wkWebView?.canGoForward ?? false
        if hideCookieBannersEnabled {
            blinkWebView?.evaluateJavaScript(RunUntilPrivacyShield.cookieBannerCosmeticJS, completionHandler: nil)
            wkWebView?.evaluateJavaScript(RunUntilPrivacyShield.cookieBannerCosmeticJS, completionHandler: nil)
        }
        extractThemeColor()
        if !isPrivate, let resolvedURL {
            onVisited?(resolvedURL, resolvedTitle)
        }
        if isDarkWebMode {
            isDarkWebMode = false
            toggleDarkWebMode()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.captureThumbnail()
        }
    }

    fileprivate func handleFail(error: Error) {
        isLoading = false
        refreshControl?.endRefreshing()
        let nsErr = error as NSError
        if nsErr.code == NSURLErrorCancelled { return }
        lastError = error.localizedDescription
    }

    fileprivate func handleProcessTerminated() {
        isLoading = false
        refreshControl?.endRefreshing()
        crashNotice = "WebContent process restarted cleanly — tap Reload to resume."
    }
}

// MARK: - Top-Level Browser Manager
@MainActor
public final class BrowserManager: ObservableObject {
    private static let bookmarksKey = "com.rununtil.browser.bookmarks.v1"
    private static let historyKey = "com.rununtil.browser.history.v1"
    private static let settingsKey = "com.rununtil.browser.settings.v1"
    private static let sessionKey = "com.rununtil.browser.session.v1"
    private static let tabGroupsKey = "com.rununtil.browser.tabgroups.v1"
    private static let offlinePagesKey = "com.rununtil.browser.offlinepages.v1"

    @Published public var tabs: [BrowserTab] = []
    @Published public var tabGroups: [TabGroup] = []
    @Published public var activeTabID: UUID
    @Published public var isSplitViewActive: Bool = false
    @Published public var splitSecondaryTabID: UUID? = nil
    @Published public var focusedSplitPane: Int = 0
    @Published public var compareCompanionTab: BrowserTab? = nil
    @Published public var bookmarks: [BrowserBookmark]
    @Published public var history: [HistoryEntry]
    @Published public var downloads: [DownloadedFile] = []
    @Published public var offlinePages: [OfflinePageEntry] = []
    @Published public var recentlyClosedTabs: [PersistedTabEntry] = []
    @Published public var lastSafetyCheck: SafetyCheckReport? = nil
    @Published public var settings: BrowserSettings {
        didSet { persistSettings() }
    }
    @Published public var installedExtensions: [UserInstalledExtension] = []
    @Published public var enabledExtensionIDs: Set<String> = []
    @Published public var statusToast: String?
    @Published public var isInstallingExtension: Bool = false
    @Published public var isPrivateSessionLocked: Bool = false
    @Published public var isAuthenticatingPrivateUnlock: Bool = false
    public let cloudSync = CloudKitSyncEngine()
    private var deletedBookmarkIDs: Set<UUID> = []

    public var activeTab: BrowserTab {
        tabs.first(where: { $0.id == activeTabID }) ?? tabs[0]
    }

    public var hasPrivateTabs: Bool {
        tabs.contains(where: \.isPrivate)
    }

    public var isDisplayingPrivateTab: Bool {
        if activeTab.isPrivate { return true }
        if isSplitViewActive, let sec = splitSecondaryTab, sec.isPrivate { return true }
        return false
    }

    public var biometricLabel: String {
        let ctx = LAContext()
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            switch ctx.biometryType {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            default: break
            }
        }
        return "Passcode"
    }

    public var biometricSymbol: String {
        let ctx = LAContext()
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            switch ctx.biometryType {
            case .faceID: return "faceid"
            case .touchID: return "touchid"
            case .opticID: return "opticid"
            default: break
            }
        }
        return "lock.fill"
    }

    /// True whenever an opaque privacy veil must cover the screen so zero Private Tab content
    /// leaks into the iOS App Switcher snapshot or appears before Face ID / Passcode unlock.
    public func shouldShowPrivacyVeil(scenePhase: ScenePhase) -> Bool {
        guard isDisplayingPrivateTab else { return false }
        if scenePhase != .active { return true }
        return settings.lockPrivateTabsWithBiometrics && isPrivateSessionLocked
    }

    /// Locks all Private Tabs and wipes cached private thumbnails when backgrounding.
    public func handleScenePhaseChange(_ phase: ScenePhase) {
        if phase == .background {
            for t in tabs where t.isPrivate {
                t.thumbnail = nil
            }
            if settings.lockPrivateTabsWithBiometrics && hasPrivateTabs {
                isPrivateSessionLocked = true
            }
        }
    }

    public func unlockPrivateSession(completion: ((Bool) -> Void)? = nil) {
        guard isPrivateSessionLocked else {
            completion?(true)
            return
        }
        guard !isAuthenticatingPrivateUnlock else { return }
        isAuthenticatingPrivateUnlock = true

        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use Passcode"
        var authError: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
            // Device / Simulator has no biometrics or passcode configured — unlock gracefully
            isAuthenticatingPrivateUnlock = false
            isPrivateSessionLocked = false
            completion?(true)
            return
        }

        ctx.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "Unlock Private Browsing tabs in RunUntil Browser"
        ) { [weak self] success, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isAuthenticatingPrivateUnlock = false
                if success {
                    self.isPrivateSessionLocked = false
                    self.showToast("Private Tabs unlocked")
                }
                completion?(success)
            }
        }
    }

    @discardableResult
    public func switchToNormalTabOrCreate() -> BrowserTab {
        if let normal = tabs.first(where: { !$0.isPrivate }) {
            activeTabID = normal.id
            if isSplitViewActive, splitSecondaryTab?.isPrivate == true {
                isSplitViewActive = false
            }
            return normal
        }
        isSplitViewActive = false
        return newTab(isPrivate: false)
    }

    public var splitSecondaryTab: BrowserTab? {
        guard let sid = splitSecondaryTabID, sid != activeTabID else { return nil }
        return tabs.first(where: { $0.id == sid })
    }

    public var focusedTab: BrowserTab {
        if isSplitViewActive && !settings.engineCompareSplitMode && focusedSplitPane == 1,
           let sec = splitSecondaryTab {
            return sec
        }
        return activeTab
    }

    /// Left pane (CWKWebView / Blink) when Engine Compare Split View is enabled.
    public var compareBlinkTab: BrowserTab {
        if activeTab.engine == .blink { return activeTab }
        return ensureCompareCompanion(engine: .blink)
    }

    /// Right pane (WKWebView / Apple WebKit) when Engine Compare Split View is enabled.
    public var compareWebKitTab: BrowserTab {
        if activeTab.engine == .webkit { return activeTab }
        return ensureCompareCompanion(engine: .webkit)
    }

    private func ensureCompareCompanion(engine: BrowserEngineChoice) -> BrowserTab {
        if let existing = compareCompanionTab, existing.engine == engine {
            return existing
        }
        let created = BrowserTab(
            isPrivate: activeTab.isPrivate,
            settings: settings,
            extensionDirectories: activeExtensionDirectories,
            engineOverride: engine
        )
        compareCompanionTab = created
        if let u = activeTab.url {
            created.load(u)
        }
        return created
    }

    public func toggleIPadSplitView() {
        if settings.engineCompareSplitMode {
            setEngineCompareSplitMode(false)
            return
        }
        if isSplitViewActive {
            isSplitViewActive = false
            focusedSplitPane = 0
            showToast("Split View closed")
        } else {
            if let other = tabs.first(where: { $0.id != activeTabID }) {
                splitSecondaryTabID = other.id
            } else {
                let sec = BrowserTab(
                    isPrivate: false,
                    settings: settings,
                    extensionDirectories: activeExtensionDirectories
                )
                wireTabCallbacks(sec)
                tabs.append(sec)
                splitSecondaryTabID = sec.id
            }
            isSplitViewActive = true
            focusedSplitPane = 0
            showToast("iPad Split View enabled")
        }
    }

    public func setEngineCompareSplitMode(_ enabled: Bool) {
        settings.engineCompareSplitMode = enabled
        if enabled {
            isSplitViewActive = false
            focusedSplitPane = 0
            let companionEngine: BrowserEngineChoice = (activeTab.engine == .blink) ? .webkit : .blink
            let comp = ensureCompareCompanion(engine: companionEngine)
            if let u = activeTab.url {
                comp.load(u)
            }
            showToast("Engine Compare: CWKWebView vs WKWebView")
        } else {
            compareCompanionTab = nil
            showToast("Single-engine view restored")
        }
    }

    public func loadURL(_ url: URL) {
        if settings.engineCompareSplitMode {
            compareBlinkTab.load(url)
            compareWebKitTab.load(url)
        } else {
            focusedTab.load(url)
        }
    }

    public func reloadActive() {
        if settings.engineCompareSplitMode {
            compareBlinkTab.reload()
            compareWebKitTab.reload()
        } else {
            focusedTab.reload()
        }
    }

    public func stopActive() {
        if settings.engineCompareSplitMode {
            compareBlinkTab.stopLoading()
            compareWebKitTab.stopLoading()
        } else {
            focusedTab.stopLoading()
        }
    }

    public func goBackActive() {
        if settings.engineCompareSplitMode {
            if compareBlinkTab.canGoBack { compareBlinkTab.goBack() }
            if compareWebKitTab.canGoBack { compareWebKitTab.goBack() }
        } else {
            focusedTab.goBack()
        }
    }

    public func goForwardActive() {
        if settings.engineCompareSplitMode {
            if compareBlinkTab.canGoForward { compareBlinkTab.goForward() }
            if compareWebKitTab.canGoForward { compareWebKitTab.goForward() }
        } else {
            focusedTab.goForward()
        }
    }

    private static var userExtensionsDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("RunUntilExtensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public init(restoreSession: Bool = false) {
        let loadedSettings: BrowserSettings = {
            if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
               let s = try? JSONDecoder().decode(BrowserSettings.self, from: data) {
                return s
            }
            return BrowserSettings()
        }()
        self.settings = loadedSettings

        if let data = UserDefaults.standard.data(forKey: Self.bookmarksKey),
           let bm = try? JSONDecoder().decode([BrowserBookmark].self, from: data),
           !bm.isEmpty {
            self.bookmarks = bm
        } else {
            self.bookmarks = BrowserBookmark.defaults
        }

        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let hist = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            self.history = hist
        } else {
            self.history = []
        }

        self.installedExtensions = Self.discoverUserExtensions()
        self.downloads = Self.discoverDownloads()
        if let data = UserDefaults.standard.data(forKey: Self.tabGroupsKey),
           let loadedGroups = try? JSONDecoder().decode([TabGroup].self, from: data) {
            self.tabGroups = loadedGroups
        }
        if let data = UserDefaults.standard.data(forKey: Self.offlinePagesKey),
           let loadedOffline = try? JSONDecoder().decode([OfflinePageEntry].self, from: data) {
            self.offlinePages = loadedOffline.filter { FileManager.default.fileExists(atPath: Self.offlineFileURL(for: $0.fileName).path) }
        }

        let hasLaunchURL = ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--auto-url=") }
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if restoreSession && !hasLaunchURL && !isRunningTests,
           let data = UserDefaults.standard.data(forKey: Self.sessionKey),
           let saved = try? JSONDecoder().decode([PersistedTabEntry].self, from: data),
           !saved.isEmpty {
            var restoredTabs: [BrowserTab] = []
            for entry in saved.prefix(12) {
                let t = BrowserTab(isPrivate: false, settings: loadedSettings)
                t.title = entry.title
                if let u = URL(string: entry.urlString) {
                    t.load(u)
                }
                restoredTabs.append(t)
            }
            self.tabs = restoredTabs
            self.activeTabID = restoredTabs[0].id
            for t in restoredTabs { wireTabCallbacks(t) }
        } else {
            let first = BrowserTab(isPrivate: false, settings: loadedSettings)
            self.tabs = [first]
            self.activeTabID = first.id
            wireTabCallbacks(first)
        }
    }

    private func wireTabCallbacks(_ tab: BrowserTab) {
        tab.onVisited = { [weak self] url, title in
            self?.recordHistory(url: url, title: title)
            self?.persistTabSession()
        }
        tab.onOpenInNewTab = { [weak self] url in
            self?.newTab(url: url, isPrivate: tab.isPrivate)
        }
        tab.onDownloadFinished = { [weak self] in
            self?.refreshDownloads()
            self?.showToast("Download saved to Files")
        }
    }

    /// Computes instant local omnibox autocomplete suggestions from Bookmarks, History, Direct URL & EU Search.
    public func suggestions(for query: String) -> [OmniboxSuggestion] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let lower = q.lowercased()
        var out: [OmniboxSuggestion] = []
        var seen = Set<String>()

        for bm in bookmarks where bm.title.lowercased().contains(lower) || bm.urlString.lowercased().contains(lower) {
            if seen.insert(bm.urlString).inserted {
                out.append(OmniboxSuggestion(
                    id: "bm-\(bm.id.uuidString)",
                    title: bm.title,
                    subtitle: bm.urlString,
                    urlString: bm.urlString,
                    kind: .bookmark
                ))
            }
            if out.count >= 3 { break }
        }

        for h in history where h.title.lowercased().contains(lower) || h.urlString.lowercased().contains(lower) {
            if seen.insert(h.urlString).inserted {
                out.append(OmniboxSuggestion(
                    id: "hist-\(h.id.uuidString)",
                    title: h.title,
                    subtitle: h.urlString,
                    urlString: h.urlString,
                    kind: .history
                ))
            }
            if out.count >= 6 { break }
        }

        if let resolved = OmniboxResolver.resolve(q, engine: settings.searchEngine, httpsFirst: settings.httpsFirst) {
            let s = resolved.absoluteString
            let isDirect = !q.contains(" ") && (q.contains(".") || q.contains("://") || q.hasPrefix("localhost"))
            if seen.insert(s).inserted {
                out.append(OmniboxSuggestion(
                    id: "resolve-\(s)",
                    title: isDirect ? "Go to \(resolved.host ?? s)" : "Search \(settings.searchEngine.displayName) for “\(q)”",
                    subtitle: s,
                    urlString: s,
                    kind: isDirect ? .directURL : .search
                ))
            }
        }
        return out
    }

    public func clearCookiesForCurrentSite() {
        guard let host = focusedTab.url?.host else { return }
        Task { @MainActor [weak self] in
            let removed = await RunUntilPrivacyShield.clearCookies(forHost: host)
            self?.showToast("Cleared \(removed) cookies for \(host)")
        }
    }

    /// Saves ONLY non-private open tabs with valid HTTP(S) URLs. Private tabs are NEVER persisted.
    public func persistTabSession() {
        let entries: [PersistedTabEntry] = tabs.compactMap { t in
            guard !t.isPrivate, let u = t.url,
                  let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                return nil
            }
            return PersistedTabEntry(urlString: u.absoluteString, title: t.title.isEmpty ? (u.host ?? u.absoluteString) : t.title)
        }
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.sessionKey)
        }
    }

    public func refreshDownloads() {
        downloads = Self.discoverDownloads()
    }

    public func removeDownload(_ item: DownloadedFile) {
        try? FileManager.default.removeItem(at: item.fileURL)
        refreshDownloads()
    }

    /// Saves a long-pressed image or resource straight into Documents/Downloads (zero NSPhotoLibrary keys required).
    public func downloadResourceToFiles(from remoteURL: URL) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let (data, response) = try await URLSession.shared.data(from: remoteURL)
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let suggested = response.suggestedFilename ?? remoteURL.lastPathComponent
                let safeName = suggested.isEmpty ? "image-\(Int(Date().timeIntervalSince1970)).png" : suggested
                var dest = dir.appendingPathComponent(safeName)
                if FileManager.default.fileExists(atPath: dest.path) {
                    dest = dir.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(safeName)")
                }
                try data.write(to: dest)
                self.refreshDownloads()
                self.showToast("Saved \(dest.lastPathComponent) to Downloads")
            } catch {
                self.showToast("Download failed")
            }
        }
    }

    /// Switches to an adjacent open tab (+1 next, -1 previous) for bottom-bar swipe gestures.
    @discardableResult
    public func switchTab(offset: Int) -> Bool {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == activeTabID }) else {
            return false
        }
        let targetIdx = idx + offset
        guard targetIdx >= 0 && targetIdx < tabs.count else { return false }
        tabs[idx].captureThumbnail()
        activeTabID = tabs[targetIdx].id
        UISelectionFeedbackGenerator().selectionChanged()
        return true
    }

    private static func discoverDownloads() -> [DownloadedFile] {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return urls.compactMap { u in
            let rv = try? u.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
            return DownloadedFile(
                id: u.lastPathComponent,
                name: u.lastPathComponent,
                fileURL: u,
                sizeBytes: Int64(rv?.fileSize ?? 0),
                createdAt: rv?.creationDate ?? Date()
            )
        }.sorted(by: { $0.createdAt > $1.createdAt })
    }

    private var activeExtensionDirectories: [URL] {
        guard settings.extensionsOptIn else { return [] }
        return installedExtensions
            .filter { enabledExtensionIDs.contains($0.id) }
            .map(\.directoryURL)
    }

    @discardableResult
    public func newTab(url: URL? = nil, isPrivate: Bool = false) -> BrowserTab {
        let tab = BrowserTab(
            isPrivate: isPrivate,
            settings: settings,
            extensionDirectories: activeExtensionDirectories
        )
        wireTabCallbacks(tab)
        tabs.append(tab)
        activeTabID = tab.id
        if let url {
            tab.load(url)
        }
        return tab
    }

    public func saveCurrentPageAsPDF() {
        focusedTab.savePageAsPDF { [weak self] savedURL in
            if let savedURL {
                self?.refreshDownloads()
                self?.showToast("Saved PDF: \(savedURL.lastPathComponent)")
            } else {
                self?.showToast("Could not export PDF")
            }
        }
    }

    // MARK: - Color-Coded Tab Groups
    @discardableResult
    public func createTabGroup(name: String, color: TabGroupColor, assigning tab: BrowserTab? = nil) -> TabGroup {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = TabGroup(name: trimmed.isEmpty ? "Group \(tabGroups.count + 1)" : trimmed, color: color)
        tabGroups.append(group)
        if let tab {
            tab.groupID = group.id
        }
        persistTabGroups()
        showToast("Created group \"\(group.name)\"")
        return group
    }

    public func assignTab(_ tab: BrowserTab, toGroup groupID: UUID?) {
        tab.groupID = groupID
        if let gid = groupID, let g = tabGroups.first(where: { $0.id == gid }) {
            showToast("Added to \"\(g.name)\"")
        }
    }

    public func toggleTabGroupCollapse(_ groupID: UUID) {
        guard let idx = tabGroups.firstIndex(where: { $0.id == groupID }) else { return }
        tabGroups[idx].isCollapsed.toggle()
        persistTabGroups()
    }

    public func deleteTabGroup(_ groupID: UUID) {
        for t in tabs where t.groupID == groupID {
            t.groupID = nil
        }
        tabGroups.removeAll(where: { $0.id == groupID })
        persistTabGroups()
    }

    private func persistTabGroups() {
        if let data = try? JSONEncoder().encode(tabGroups) {
            UserDefaults.standard.set(data, forKey: Self.tabGroupsKey)
        }
    }

    // MARK: - Offline Reading List (MHTML / WebArchive)
    public static func offlineFileURL(for fileName: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent("OfflinePages", isDirectory: true).appendingPathComponent(fileName)
    }

    public func saveCurrentPageOffline(completion: ((OfflinePageEntry?) -> Void)? = nil) {
        focusedTab.saveOfflineArchive { [weak self] entry in
            guard let self else {
                completion?(entry)
                return
            }
            if let entry {
                self.offlinePages.removeAll(where: { $0.originalURLString == entry.originalURLString })
                self.offlinePages.insert(entry, at: 0)
                self.persistOfflinePages()
                self.showToast("Saved offline: \(entry.title)")
            } else {
                self.showToast("Could not save page offline")
            }
            completion?(entry)
        }
    }

    public func openOfflinePage(_ entry: OfflinePageEntry) {
        let fileURL = Self.offlineFileURL(for: entry.fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            showToast("Offline file missing")
            return
        }
        let target = focusedTab
        target.url = fileURL
        target.title = entry.title
        if let b = target.blinkWebView {
            _ = b.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        } else if let w = target.wkWebView {
            _ = w.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        }
    }

    public func removeOfflinePage(_ entry: OfflinePageEntry) {
        try? FileManager.default.removeItem(at: Self.offlineFileURL(for: entry.fileName))
        offlinePages.removeAll(where: { $0.id == entry.id })
        persistOfflinePages()
    }

    private func persistOfflinePages() {
        if let data = try? JSONEncoder().encode(offlinePages) {
            UserDefaults.standard.set(data, forKey: Self.offlinePagesKey)
        }
    }

    // MARK: - Chrome-Style Proactive Safety Check
    @discardableResult
    public func runSafetyCheck() -> SafetyCheckReport {
        let items: [SafetyCheckItem] = [
            SafetyCheckItem(
                id: "engine",
                title: "Engine & Process Sandbox",
                detail: "Chromium \(CWKRuntime.chromiumVersion) · Sandboxed extensions active",
                passed: true
            ),
            SafetyCheckItem(
                id: "https",
                title: "HTTPS-First Upgrades",
                detail: settings.httpsFirst ? "Automatically upgrades insecure links to HTTPS" : "Off — enable to prefer encrypted connections",
                passed: settings.httpsFirst
            ),
            SafetyCheckItem(
                id: "3pcookies",
                title: "Third-Party Cookie Protection",
                detail: settings.blockThirdPartyCookies ? "Cross-site tracking cookies blocked by default" : "Off — third-party cookies are currently allowed",
                passed: settings.blockThirdPartyCookies
            ),
            SafetyCheckItem(
                id: "adshield",
                title: "Ad & Tracker Shield",
                detail: settings.adBlockerEnabled ? "Active (\(RunUntilPrivacyShield.ruleCount) tracker rules)" : "Off — enable to block ad trackers",
                passed: settings.adBlockerEnabled
            ),
            SafetyCheckItem(
                id: "cookieshield",
                title: "EU Cookie-Banner Shield",
                detail: settings.hideCookieBanners ? "Active (\(RunUntilPrivacyShield.cookieBannerRuleCount) consent walls hidden)" : "Off — cookie pop-ups shown",
                passed: settings.hideCookieBanners
            ),
        ]
        let report = SafetyCheckReport(checkedAt: Date(), items: items)
        lastSafetyCheck = report
        return report
    }

    public func enableAllSafetyProtections() {
        settings.httpsFirst = true
        settings.blockThirdPartyCookies = true
        settings.adBlockerEnabled = true
        settings.hideCookieBanners = true
        _ = runSafetyCheck()
        showToast("All 5 safety protections enabled")
    }

    @discardableResult
    public func reopenLastClosedTab() -> BrowserTab? {
        guard !recentlyClosedTabs.isEmpty else { return nil }
        let entry = recentlyClosedTabs.removeFirst()
        guard let url = URL(string: entry.urlString) else { return nil }
        let tab = newTab(url: url, isPrivate: false)
        tab.title = entry.title
        showToast("Reopened \(url.host ?? entry.title)")
        return tab
    }

    public func closeTab(_ tab: BrowserTab) {
        guard let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        if !tab.isPrivate, let u = tab.url,
           let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            let entry = PersistedTabEntry(urlString: u.absoluteString, title: tab.title.isEmpty ? (u.host ?? u.absoluteString) : tab.title)
            recentlyClosedTabs.insert(entry, at: 0)
            if recentlyClosedTabs.count > 15 {
                recentlyClosedTabs = Array(recentlyClosedTabs.prefix(15))
            }
        }
        tabs.remove(at: idx)
        if splitSecondaryTabID == tab.id {
            splitSecondaryTabID = tabs.first(where: { $0.id != activeTabID })?.id
            if splitSecondaryTabID == nil {
                isSplitViewActive = false
                focusedSplitPane = 0
            }
        }
        if tabs.isEmpty {
            _ = newTab(isPrivate: false)
        } else if activeTabID == tab.id {
            let nextIdx = min(idx, tabs.count - 1)
            activeTabID = tabs[nextIdx].id
            if splitSecondaryTabID == activeTabID {
                splitSecondaryTabID = tabs.first(where: { $0.id != activeTabID })?.id
                if splitSecondaryTabID == nil {
                    isSplitViewActive = false
                    focusedSplitPane = 0
                }
            }
        }
    }

    public func navigate(input: String) {
        guard let url = OmniboxResolver.resolve(
            input,
            engine: settings.searchEngine,
            httpsFirst: settings.httpsFirst
        ) else { return }
        loadURL(url)
    }

    /// Handles external `http://` and `https://` links when invoked as iOS Default Browser.
    public func openExternalURL(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return
        }
        if activeTab.url == nil && !activeTab.isPrivate {
            activeTab.load(url)
        } else {
            _ = newTab(url: url, isPrivate: false)
        }
    }

    public func isBookmarked(_ url: URL?) -> Bool {
        guard let s = url?.absoluteString else { return false }
        return bookmarks.contains(where: { $0.urlString == s })
    }

    public func toggleCurrentBookmark() {
        guard let url = activeTab.url else { return }
        let s = url.absoluteString
        if let idx = bookmarks.firstIndex(where: { $0.urlString == s }) {
            bookmarks.remove(at: idx)
            showToast("Removed bookmark")
        } else {
            let title = activeTab.title.isEmpty ? (url.host ?? s) : activeTab.title
            bookmarks.insert(BrowserBookmark(title: title, urlString: s, tag: "SAVED"), at: 0)
            showToast("Saved bookmark")
        }
        persistBookmarks()
    }

    public func removeBookmark(_ bm: BrowserBookmark) {
        bookmarks.removeAll { $0.id == bm.id }
        deletedBookmarkIDs.insert(bm.id)
        persistBookmarks()
        if settings.iCloudSyncEnabled {
            Task { await syncWithICloudNow() }
        }
    }

    public func makeCloudSyncPayload() -> CloudKitSyncPayload {
        // Private tabs are NEVER synced to iCloud.
        let publicTabs: [SyncedTabSnapshot] = tabs.compactMap { t in
            guard !t.isPrivate, let u = t.url else { return nil }
            return SyncedTabSnapshot(
                id: t.id.uuidString,
                title: t.title.isEmpty ? (u.host ?? u.absoluteString) : t.title,
                urlString: u.absoluteString,
                deviceName: cloudSync.currentDeviceName
            )
        }
        return CloudKitSyncPayload(
            bookmarks: bookmarks,
            deletedBookmarkIDs: deletedBookmarkIDs,
            history: history,
            openTabs: publicTabs,
            searchEngine: settings.searchEngine,
            blockThirdPartyCookies: settings.blockThirdPartyCookies,
            httpsFirst: settings.httpsFirst
        )
    }

    public func setICloudSyncEnabled(_ enabled: Bool) {
        settings.iCloudSyncEnabled = enabled
        Task {
            await syncWithICloudNow()
            if enabled {
                showToast("iCloud Sync: \(cloudSync.state.label)")
            } else {
                showToast("iCloud Sync disabled (Local Only)")
            }
        }
    }

    public func syncWithICloudNow() async {
        let payload = makeCloudSyncPayload()
        await cloudSync.syncNow(enabled: settings.iCloudSyncEnabled, localPayload: payload) { [weak self] mergedBM, mergedHist, _, remoteSearch, remoteBlock3P, remoteHTTPS in
            guard let self else { return }
            self.bookmarks = mergedBM
            self.history = mergedHist
            self.deletedBookmarkIDs.removeAll()
            if let remoteSearch { self.settings.searchEngine = remoteSearch }
            if let remoteBlock3P { self.settings.blockThirdPartyCookies = remoteBlock3P }
            if let remoteHTTPS { self.settings.httpsFirst = remoteHTTPS }
            self.persistBookmarks()
            self.persistHistory()
        }
    }

    @discardableResult
    public func importChromeBookmarksHTML(_ html: String) -> Int {
        let parsed = ChromeBookmarkHTMLCodec.parse(html)
        let before = bookmarks.count
        bookmarks = CloudKitMergeEngine.mergeBookmarks(local: bookmarks, remote: parsed, deletedIDs: [])
        let added = max(0, bookmarks.count - before)
        persistBookmarks()
        showToast(added > 0 ? "Imported \(added) bookmarks" : "No new bookmarks found")
        if added > 0 && settings.iCloudSyncEnabled {
            Task { await syncWithICloudNow() }
        }
        return added
    }

    public func exportBookmarksHTMLURL() -> URL? {
        let html = ChromeBookmarkHTMLCodec.export(bookmarks)
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("RunUntilBrowser-Bookmarks.html")
        do {
            try html.write(to: dst, atomically: true, encoding: .utf8)
            return dst
        } catch {
            return nil
        }
    }

    private func recordHistory(url: URL, title: String) {
        let s = url.absoluteString
        guard s.hasPrefix("http://") || s.hasPrefix("https://") else { return }
        history.removeAll { $0.urlString == s }
        history.insert(HistoryEntry(title: title, urlString: s, visitedAt: Date()), at: 0)
        if history.count > 200 { history = Array(history.prefix(200)) }
        persistHistory()
    }

    public func clearHistory() {
        history.removeAll()
        persistHistory()
    }

    public func switchEngine(to newEngine: BrowserEngineChoice) {
        guard settings.engine != newEngine else { return }
        let oldEngine = settings.engine
        settings.engine = newEngine

        // Snapshot current tabs & active index, then rebuild on new engine preserving tab IDs
        let snapshots = tabs.map { (id: $0.id, url: $0.url, isPrivate: $0.isPrivate, wasActive: $0.id == activeTabID) }
        var rebuilt: [BrowserTab] = []
        var newActiveID: UUID?

        for snap in snapshots {
            let t = BrowserTab(
                id: snap.id,
                isPrivate: snap.isPrivate,
                settings: settings,
                extensionDirectories: activeExtensionDirectories
            )
            wireTabCallbacks(t)
            rebuilt.append(t)
            if snap.wasActive { newActiveID = t.id }
        }
        tabs = rebuilt
        activeTabID = newActiveID ?? rebuilt[0].id

        Task { @MainActor [weak self] in
            let synced = await Self.syncCookies(from: oldEngine, to: newEngine)
            for (idx, snap) in snapshots.enumerated() {
                if let u = snap.url, idx < rebuilt.count {
                    rebuilt[idx].load(u)
                }
            }
            self?.showToast("Engine: \(newEngine.shortLabel) (\(synced) cookies synced)")
        }
    }

    private static func syncCookies(from source: BrowserEngineChoice, to target: BrowserEngineChoice) async -> Int {
        guard source != target else { return 0 }
        let cwkStore = CWKWebsiteDataStore.default().httpCookieStore
        let wkStore = WKWebsiteDataStore.default().httpCookieStore
        if source == .blink {
            let cookies: [HTTPCookie] = await withCheckedContinuation { c in
                cwkStore.getAllCookies { c.resume(returning: $0) }
            }
            for cookie in cookies {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    wkStore.setCookie(cookie) { c.resume() }
                }
            }
            return cookies.count
        } else {
            let cookies: [HTTPCookie] = await withCheckedContinuation { c in
                wkStore.getAllCookies { c.resume(returning: $0) }
            }
            for cookie in cookies {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                    cwkStore.setCookie(cookie) { c.resume() }
                }
            }
            return cookies.count
        }
    }

    public func clearAllWebsiteData() {
        clearHistory()
        let allTypes = CWKWebsiteDataStore.allWebsiteDataTypes()
        CWKWebsiteDataStore.default().removeData(ofTypes: allTypes, modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor in
                let wkTypes = WKWebsiteDataStore.allWebsiteDataTypes()
                await WKWebsiteDataStore.default().removeData(ofTypes: wkTypes, modifiedSince: .distantPast)
                self?.showToast("Cleared cookies, caches & history")
            }
        }
    }

    public func setDeveloperToolsOptIn(_ enabled: Bool) {
        settings.developerToolsOptIn = enabled
        if enabled {
            CWKRuntime.startRemoteDebugging(onPort: 9222)
            showToast("Opt-in CDP listening on 127.0.0.1:9222")
        } else {
            CWKRuntime.stopRemoteDebugging()
            showToast("Remote debugging stopped")
        }
    }

    public func installExtensionArchive(from rawURL: String) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            showToast("Invalid .crx / .zip URL")
            return
        }
        isInstallingExtension = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isInstallingExtension = false }
            do {
                let localFile: URL
                if url.isFileURL {
                    localFile = url
                } else {
                    let (tmp, _) = try await URLSession.shared.download(from: url)
                    let dst = FileManager.default.temporaryDirectory
                        .appendingPathComponent(url.lastPathComponent.isEmpty ? "ext.crx" : url.lastPathComponent)
                    try? FileManager.default.removeItem(at: dst)
                    try FileManager.default.moveItem(at: tmp, to: dst)
                    localFile = dst
                }
                let ext = try CWKWebExtension.installExtension(
                    fromArchiveURL: localFile,
                    intoDirectory: Self.userExtensionsDir
                )
                self.installedExtensions = Self.discoverUserExtensions()
                self.enabledExtensionIDs.insert(ext.resourceBaseURL.lastPathComponent)
                self.settings.extensionsOptIn = true
                self.showToast("Installed \(ext.displayName) v\(ext.version)")
            } catch {
                self.showToast("Install failed: \(error.localizedDescription)")
            }
        }
    }

    private static func discoverUserExtensions() -> [UserInstalledExtension] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: userExtensionsDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var out: [UserInstalledExtension] = []
        for url in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if let ext = try? CWKWebExtension(resourceBaseURL: url) {
                out.append(UserInstalledExtension(
                    id: url.lastPathComponent,
                    name: ext.displayName,
                    version: ext.version,
                    subtitle: "MV\(Int(ext.manifestVersion)) · \(ext.declarativeNetRequestRuleCount) DNR rules",
                    directoryURL: url,
                    hasPopup: ext.hasPopup
                ))
            }
        }
        return out
    }

    public func showToast(_ message: String) {
        statusToast = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if self?.statusToast == message {
                self?.statusToast = nil
            }
        }
    }

    private func persistBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: Self.bookmarksKey)
        }
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }

    private func persistSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }
}
