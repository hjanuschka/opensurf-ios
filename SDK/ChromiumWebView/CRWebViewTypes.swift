import Foundation
import UIKit
import WebKit

/// Selects the underlying rendering backend for `CRWebView`.
public enum CREngineBackend: String, Codable, CaseIterable {
    /// System WebKit (`WKWebView`) — used as baseline and compatibility oracle.
    case webkit
    /// Chromium / Blink via Apple `BrowserEngineKit` (`//ios/web/content/` + `//content/app/ios/appex/`).
    case chromiumBlinkBEK
}

public enum CRNavigationActionPolicy: Int {
    case cancel = 0
    case allow = 1
}

public struct CRNavigationAction {
    public let request: URLRequest
    public let isMainFrame: Bool
    public let isLinkActivated: Bool
}

public struct CRUserScript {
    public enum InjectionTime {
        case atDocumentStart
        case atDocumentEnd
    }

    public let source: String
    public let injectionTime: InjectionTime
    public let forMainFrameOnly: Bool

    public init(source: String, injectionTime: InjectionTime, forMainFrameOnly: Bool = true) {
        self.source = source
        self.injectionTime = injectionTime
        self.forMainFrameOnly = forMainFrameOnly
    }
}

public struct CRScriptMessage {
    public let name: String
    public let body: Any
    public let frameURL: URL?
}

@MainActor
public protocol CRScriptMessageHandler: AnyObject {
    func userContentController(_ controller: CRUserContentController, didReceive message: CRScriptMessage)
}

@MainActor
public protocol CRNavigationDelegate: AnyObject {
    func webView(_ webView: CRWebView, decidePolicyFor navigationAction: CRNavigationAction) -> CRNavigationActionPolicy
    func webView(_ webView: CRWebView, didStartProvisionalNavigation url: URL?)
    func webView(_ webView: CRWebView, didFinish url: URL?)
    func webView(_ webView: CRWebView, didFailWithError error: Error)
}

public extension CRNavigationDelegate {
    func webView(_ webView: CRWebView, decidePolicyFor navigationAction: CRNavigationAction) -> CRNavigationActionPolicy { .allow }
    func webView(_ webView: CRWebView, didStartProvisionalNavigation url: URL?) {}
    func webView(_ webView: CRWebView, didFinish url: URL?) {}
    func webView(_ webView: CRWebView, didFailWithError error: Error) {}
}

@MainActor
public final class CRWebsiteDataStore {
    public let isPersistent: Bool
    internal let wkStore: WKWebsiteDataStore

    private init(isPersistent: Bool, wkStore: WKWebsiteDataStore) {
        self.isPersistent = isPersistent
        self.wkStore = wkStore
    }

    public static func `default`() -> CRWebsiteDataStore {
        CRWebsiteDataStore(isPersistent: true, wkStore: .default())
    }

    public static func nonPersistent() -> CRWebsiteDataStore {
        CRWebsiteDataStore(isPersistent: false, wkStore: .nonPersistent())
    }

    public func removeAllData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await wkStore.removeData(ofTypes: types, modifiedSince: .distantPast)
    }
}

@MainActor
public final class CRUserContentController {
    internal private(set) var userScripts: [CRUserScript] = []
    internal private(set) var handlers: [String: CRScriptMessageHandler] = [:]
    internal var contentRuleListsJSON: [(identifier: String, json: String)] = []

    public init() {}

    public func addUserScript(_ script: CRUserScript) {
        userScripts.append(script)
    }

    public func add(_ handler: CRScriptMessageHandler, name: String) {
        handlers[name] = handler
    }

    public func removeScriptMessageHandler(forName name: String) {
        handlers.removeValue(forKey: name)
    }

    public func addContentRuleList(identifier: String, rulesJSON: String) {
        contentRuleListsJSON.append((identifier, rulesJSON))
    }
}

@MainActor
public final class CRWebViewConfiguration {
    public var engineBackend: CREngineBackend = .webkit
    public var websiteDataStore: CRWebsiteDataStore = .default()
    public var userContentController: CRUserContentController = CRUserContentController()
    public var allowsInlineMediaPlayback: Bool = true
    public var blockThirdPartyCookiesByDefault: Bool = true
    public var extensionDirectories: [URL] = []

    public init(engineBackend: CREngineBackend = .webkit) {
        self.engineBackend = engineBackend
    }
}

/// FFI / Objective-C++ adapter protocol implemented by the Chromium `//ios/web/content/`
/// (`ContentWebState` + `BrowserEngineKit` extensions) backend once compiled as an XCFramework.
@MainActor
public protocol CRBlinkEngineAdapter: AnyObject {
    var rootView: UIView { get }
    var scrollView: UIScrollView? { get }
    var findInteraction: UIFindInteraction? { get }
    var url: URL? { get }
    var title: String? { get }
    var isLoading: Bool { get }
    var estimatedProgress: Double { get }
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    func load(_ request: URLRequest)
    func loadHTMLString(_ string: String, baseURL: URL?)
    func goBack()
    func goForward()
    func reload()
    func stopLoading()
    func evaluateJavaScript(_ script: String) async throws -> Any?
}

public enum CREngineError: LocalizedError {
    case blinkFrameworkNotLinked

    public var errorDescription: String? {
        switch self {
        case .blinkFrameworkNotLinked:
            return "Chromium/Blink BrowserEngineKit framework is not linked in this build. Compile //ios/web/content with use_blink=true and register CRBlinkEngineRegistry.adapterFactory."
        }
    }
}

@MainActor
public enum CRBlinkEngineRegistry {
    /// Registered by the Chromium Objective-C++ wrapper when `use_blink = true` XCFramework is linked.
    public static var adapterFactory: ((CRWebViewConfiguration, CRWebView) -> CRBlinkEngineAdapter)? = nil
}
