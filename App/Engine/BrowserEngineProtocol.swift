import Foundation

/// Active rendering engine backend.
/// Phase 1 uses `.webkit` (WKWebView) to achieve App Store + Default Browser Entitlement approval.
/// Phase 2 swaps in `.blinkBEK` (Chromium/Blink via BrowserEngineKit extensions) once Apple
/// grants the Web Browser Engine Entitlement (Addendum LYL232).
public enum EngineKind: String, Codable {
    case webkit = "WebKit (WKWebView)"
    case blinkBEK = "Chromium / Blink (BrowserEngineKit)"

    public var shortBadge: String {
        switch self {
        case .webkit: return "WebKit"
        case .blinkBEK: return "Blink · BEK"
        }
    }
}

public struct BrowserPrivacyConfig: Equatable, Codable {
    public var blockThirdPartyTrackers: Bool = true
    public var upgradeToHTTPS: Bool = true
    public var desktopUserAgent: Bool = false

    public init(
        blockThirdPartyTrackers: Bool = true,
        upgradeToHTTPS: Bool = true,
        desktopUserAgent: Bool = false
    ) {
        self.blockThirdPartyTrackers = blockThirdPartyTrackers
        self.upgradeToHTTPS = upgradeToHTTPS
        self.desktopUserAgent = desktopUserAgent
    }
}

public struct BrowserTab: Identifiable, Equatable {
    public let id: UUID
    public var isPrivate: Bool
    public var title: String
    public var url: URL?
    public var isLoading: Bool
    public var estimatedProgress: Double
    public var canGoBack: Bool
    public var canGoForward: Bool
    public var isSecureConnection: Bool
    public var lastErrorDescription: String?

    public init(
        id: UUID = UUID(),
        isPrivate: Bool = false,
        title: String = "Start Page",
        url: URL? = nil,
        isLoading: Bool = false,
        estimatedProgress: Double = 0,
        canGoBack: Bool = false,
        canGoForward: Bool = false,
        isSecureConnection: Bool = false,
        lastErrorDescription: String? = nil
    ) {
        self.id = id
        self.isPrivate = isPrivate
        self.title = title
        self.url = url
        self.isLoading = isLoading
        self.estimatedProgress = estimatedProgress
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.isSecureConnection = isSecureConnection
        self.lastErrorDescription = lastErrorDescription
    }
}

public struct BrowserDialogRequest: Identifiable {
    public enum Kind {
        case alert(message: String, completion: () -> Void)
        case confirm(message: String, completion: (Bool) -> Void)
        case prompt(message: String, defaultText: String, completion: (String?) -> Void)
    }

    public let id = UUID()
    public let originHost: String
    public let kind: Kind
}

/// Engine abstraction boundary between OpenSurf UI/state and the underlying rendering engine.
@MainActor
public protocol BrowserEngineManaging: AnyObject {
    var engineKind: EngineKind { get }
    func load(url: URL, in tabID: UUID, isPrivate: Bool)
    func goBack(in tabID: UUID)
    func goForward(in tabID: UUID)
    func reload(in tabID: UUID)
    func stopLoading(in tabID: UUID)
    func removeTab(_ tabID: UUID)
    func applyPrivacyConfig(_ config: BrowserPrivacyConfig)
    func clearAllWebsiteData() async
    func evaluateJavaScript(_ script: String, in tabID: UUID) async throws -> Any?
    func findInPage(query: String, in tabID: UUID) async -> Int
    func clearFindInPage(in tabID: UUID) async
}
