import Foundation
import UIKit
import WebKit

#if canImport(ChromiumWebKit)
import ChromiumWebKit

/// Live Chromium/Blink (`BrowserEngineKit`) adapter bridging `CWKWebView` from
/// `ChromiumWebKit.xcframework` into `CRWebView`'s drop-in Swift surface.
@MainActor
public final class CWKBlinkEngineAdapter: NSObject, CRBlinkEngineAdapter {
    private weak var owner: CRWebView?
    private let webView: CWKWebView
    private var messageProxies: [String: CWKMessageProxy] = [:]

    public var rootView: UIView { webView }
    public var scrollView: UIScrollView? { webView.scrollView }
    public var findInteraction: UIFindInteraction? { webView.findInteraction }
    public var url: URL? { webView.url }
    public var title: String? { webView.title }
    public var isLoading: Bool { webView.isLoading }
    public var estimatedProgress: Double { webView.estimatedProgress }
    public var canGoBack: Bool { webView.canGoBack }
    public var canGoForward: Bool { webView.canGoForward }

    public init(configuration: CRWebViewConfiguration, owner: CRWebView) {
        self.owner = owner

        let cwkConfig = CWKWebViewConfiguration()
        cwkConfig.websiteDataStore = configuration.websiteDataStore.isPersistent
            ? CWKWebsiteDataStore.default()
            : CWKWebsiteDataStore.nonPersistent()
        cwkConfig.allowsInlineMediaPlayback = configuration.allowsInlineMediaPlayback

        for script in configuration.userContentController.userScripts {
            let inj: CWKUserScriptInjectionTime = (script.injectionTime == .atDocumentStart)
                ? .atDocumentStart
                : .atDocumentEnd
            let cwkScript = CWKUserScript(
                source: script.source,
                injectionTime: inj,
                forMainFrameOnly: script.forMainFrameOnly
            )
            cwkConfig.userContentController.addUserScript(cwkScript)
        }

        if !configuration.extensionDirectories.isEmpty {
            let extCtrl = CWKWebExtensionController()
            for dirURL in configuration.extensionDirectories {
                if let ext = try? CWKWebExtension(resourceBaseURL: dirURL) {
                    _ = try? extCtrl.loadExtension(ext)
                }
            }
            cwkConfig.webExtensionController = extCtrl
        }

        self.webView = CWKWebView(frame: .zero, configuration: cwkConfig)
        super.init()

        for (name, handler) in configuration.userContentController.handlers {
            let proxy = CWKMessageProxy(
                controller: configuration.userContentController,
                handler: handler
            )
            self.messageProxies[name] = proxy
            cwkConfig.userContentController.add(proxy, name: name)
        }

        self.webView.navigationDelegate = self
        self.webView.allowsBackForwardNavigationGestures = true
        self.webView.isFindInteractionEnabled = true

        if configuration.blockThirdPartyCookiesByDefault || !configuration.userContentController.contentRuleListsJSON.isEmpty {
            let ucc = cwkConfig.userContentController
            let extra = configuration.userContentController.contentRuleListsJSON
            let block3p = configuration.blockThirdPartyCookiesByDefault
            Task { @MainActor in
                let store = CWKContentRuleListStore.default()
                if block3p {
                    let defaultJSON = """
                    [{"trigger":{"url-filter":".*","load-type":["third-party"]},"action":{"type":"block-cookies"}}]
                    """
                    store.compileContentRuleList(
                        forIdentifier: "io.github.hjanuschka.crwebview.3pcookies.v1",
                        encodedContentRuleList: defaultJSON
                    ) { list, _ in
                        if let list { ucc.add(list) }
                    }
                }
                for item in extra {
                    store.compileContentRuleList(
                        forIdentifier: item.identifier,
                        encodedContentRuleList: item.json
                    ) { list, _ in
                        if let list { ucc.add(list) }
                    }
                }
            }
        }
    }

    public func load(_ request: URLRequest) {
        _ = webView.load(request)
    }

    public func loadHTMLString(_ string: String, baseURL: URL?) {
        _ = webView.loadHTMLString(string, baseURL: baseURL)
    }

    public func goBack() {
        _ = webView.goBack()
    }

    public func goForward() {
        _ = webView.goForward()
    }

    public func reload() {
        _ = webView.reload()
    }

    public func stopLoading() {
        webView.stopLoading()
    }

    public func evaluateJavaScript(_ script: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
    }

    public static var chromiumVersionString: String {
        CWKRuntime.chromiumVersion
    }

    public static var isJITEnabled: Bool {
        CWKRuntime.isJITEnabled
    }

    public static func register() {
        CRBlinkEngineRegistry.adapterFactory = { config, owner in
            CWKBlinkEngineAdapter(configuration: config, owner: owner)
        }
    }
}

extension CWKBlinkEngineAdapter: CWKNavigationDelegate {
    public func webView(
        _ webView: CWKWebView,
        decidePolicyFor navigationAction: CWKNavigationAction,
        decisionHandler: @escaping (CWKNavigationActionPolicy) -> Void
    ) {
        guard let owner else {
            decisionHandler(.allow)
            return
        }
        let action = CRNavigationAction(
            request: navigationAction.request,
            isMainFrame: navigationAction.targetFrame?.isMainFrame ?? true,
            isLinkActivated: navigationAction.navigationType == .linkActivated
        )
        let decision = owner.navigationDelegate?.webView(owner, decidePolicyFor: action) ?? .allow
        decisionHandler(decision == .allow ? .allow : .cancel)
    }

    public func webView(
        _ webView: CWKWebView,
        didStartProvisionalNavigation navigation: CWKNavigation!
    ) {
        guard let owner else { return }
        owner.navigationDelegate?.webView(owner, didStartProvisionalNavigation: webView.url)
    }

    public func webView(
        _ webView: CWKWebView,
        didCommit navigation: CWKNavigation!
    ) {
        guard let owner else { return }
        owner.navigationDelegate?.webView(owner, didStartProvisionalNavigation: webView.url)
    }

    public func webView(
        _ webView: CWKWebView,
        didFinish navigation: CWKNavigation!
    ) {
        guard let owner else { return }
        owner.navigationDelegate?.webView(owner, didFinish: webView.url)
    }

    public func webView(
        _ webView: CWKWebView,
        didFail navigation: CWKNavigation!,
        withError error: Error
    ) {
        guard let owner else { return }
        owner.navigationDelegate?.webView(owner, didFailWithError: error)
    }

    public func webView(
        _ webView: CWKWebView,
        didFailProvisionalNavigation navigation: CWKNavigation!,
        withError error: Error
    ) {
        guard let owner else { return }
        owner.navigationDelegate?.webView(owner, didFailWithError: error)
    }
}

private final class CWKMessageProxy: NSObject, CWKScriptMessageHandler {
    private weak var controller: CRUserContentController?
    private weak var handler: CRScriptMessageHandler?

    init(controller: CRUserContentController, handler: CRScriptMessageHandler) {
        self.controller = controller
        self.handler = handler
    }

    func userContentController(
        _ userContentController: CWKUserContentController,
        didReceive message: CWKScriptMessage
    ) {
        guard let controller, let handler else { return }
        let wrapped = CRScriptMessage(
            name: message.name,
            body: message.body,
            frameURL: message.frameURL
        )
        Task { @MainActor in
            handler.userContentController(controller, didReceive: wrapped)
        }
    }
}
#endif

@MainActor
public extension CRBlinkEngineRegistry {
    /// True when `ChromiumWebKit.xcframework` is linked into this build.
    static var isChromiumWebKitAvailable: Bool {
        #if canImport(ChromiumWebKit)
        return true
        #else
        return false
        #endif
    }

    /// Returns the embedded Chromium version when linked, or nil on WebKit-only builds.
    static var chromiumVersion: String? {
        #if canImport(ChromiumWebKit)
        return CWKBlinkEngineAdapter.chromiumVersionString
        #else
        return nil
        #endif
    }

    /// Returns whether V8 JIT is active in the Blink content process.
    static var isBlinkJITEnabled: Bool {
        #if canImport(ChromiumWebKit)
        return CWKBlinkEngineAdapter.isJITEnabled
        #else
        return false
        #endif
    }

    /// Registers `CWKBlinkEngineAdapter` automatically when `ChromiumWebKit` is linked.
    static func registerDefaultIfNeeded() {
        #if canImport(ChromiumWebKit)
        if adapterFactory == nil {
            CWKBlinkEngineAdapter.register()
        }
        #endif
    }

    /// Mode 2 Bidirectional Cookie Handoff between `WKHTTPCookieStore` and
    /// `CWKHTTPCookieStore` during zero-restart engine switching.
    @discardableResult
    static func syncCookies(from source: CREngineBackend, to target: CREngineBackend) async -> Int {
        guard source != target else { return 0 }
        #if canImport(ChromiumWebKit)
        let wkStore = WKWebsiteDataStore.default().httpCookieStore
        let cwkStore = CWKWebsiteDataStore.default().httpCookieStore
        switch (source, target) {
        case (.chromiumBlinkBEK, .webkit):
            let cookies: [HTTPCookie] = await withCheckedContinuation { cont in
                cwkStore.getAllCookies { cont.resume(returning: $0) }
            }
            for c in cookies {
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    wkStore.setCookie(c) { cont.resume() }
                }
            }
            return cookies.count
        case (.webkit, .chromiumBlinkBEK):
            let cookies: [HTTPCookie] = await withCheckedContinuation { cont in
                wkStore.getAllCookies { cont.resume(returning: $0) }
            }
            for c in cookies {
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    cwkStore.setCookie(c) { cont.resume() }
                }
            }
            return cookies.count
        default:
            return 0
        }
        #else
        return 0
        #endif
    }
}
