import Foundation
import UIKit
import WebKit

/// Drop-in `WKWebView`-compatible UIView supporting both system WebKit and Chromium/Blink
/// (`BrowserEngineKit`) behind an identical Swift API surface.
@MainActor
public final class CRWebView: UIView {
    public let configuration: CRWebViewConfiguration
    public weak var navigationDelegate: CRNavigationDelegate?

    public private(set) var activeBackend: CREngineBackend
    private var wkWebView: WKWebView?
    private var blinkAdapter: CRBlinkEngineAdapter?
    private var messageProxies: [String: WKMessageProxy] = [:]

    public var scrollView: UIScrollView? {
        blinkAdapter?.scrollView ?? wkWebView?.scrollView
    }

    public var findInteraction: UIFindInteraction? {
        blinkAdapter?.findInteraction ?? wkWebView?.findInteraction
    }

    public var underlyingEngineView: UIView? {
        blinkAdapter?.rootView ?? wkWebView
    }

    public var url: URL? {
        blinkAdapter?.url ?? wkWebView?.url
    }

    public var title: String? {
        blinkAdapter?.title ?? wkWebView?.title
    }

    public var isLoading: Bool {
        blinkAdapter?.isLoading ?? wkWebView?.isLoading ?? false
    }

    public var estimatedProgress: Double {
        blinkAdapter?.estimatedProgress ?? wkWebView?.estimatedProgress ?? 0
    }

    public var canGoBack: Bool {
        blinkAdapter?.canGoBack ?? wkWebView?.canGoBack ?? false
    }

    public var canGoForward: Bool {
        blinkAdapter?.canGoForward ?? wkWebView?.canGoForward ?? false
    }

    public var allowsBackForwardNavigationGestures: Bool {
        get { wkWebView?.allowsBackForwardNavigationGestures ?? true }
        set { wkWebView?.allowsBackForwardNavigationGestures = newValue }
    }

    public var customUserAgent: String? {
        get { wkWebView?.customUserAgent }
        set { wkWebView?.customUserAgent = newValue }
    }

    public init(frame: CGRect = .zero, configuration: CRWebViewConfiguration? = nil) {
        let resolvedConfig = configuration ?? CRWebViewConfiguration()
        self.configuration = resolvedConfig
        self.activeBackend = resolvedConfig.engineBackend
        super.init(frame: frame)
        backgroundColor = .systemBackground

        CRBlinkEngineRegistry.registerDefaultIfNeeded()
        if resolvedConfig.engineBackend == .chromiumBlinkBEK,
           let factory = CRBlinkEngineRegistry.adapterFactory {
            let adapter = factory(resolvedConfig, self)
            self.blinkAdapter = adapter
            mount(adapter.rootView)
        } else {
            // Fallback cleanly to WKWebView when Blink XCFramework isn't linked (e.g. simulator/WK baseline)
            self.activeBackend = .webkit
            let wv = makeWKWebView(from: resolvedConfig)
            self.wkWebView = wv
            mount(wv)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func mount(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: topAnchor),
            child.bottomAnchor.constraint(equalTo: bottomAnchor),
            child.leadingAnchor.constraint(equalTo: leadingAnchor),
            child.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func makeWKWebView(from cfg: CRWebViewConfiguration) -> WKWebView {
        let wkConfig = WKWebViewConfiguration()
        wkConfig.websiteDataStore = cfg.websiteDataStore.wkStore
        wkConfig.allowsInlineMediaPlayback = cfg.allowsInlineMediaPlayback

        for script in cfg.userContentController.userScripts {
            let wkTime: WKUserScriptInjectionTime = (script.injectionTime == .atDocumentStart) ? .atDocumentStart : .atDocumentEnd
            wkConfig.userContentController.addUserScript(
                WKUserScript(source: script.source, injectionTime: wkTime, forMainFrameOnly: script.forMainFrameOnly)
            )
        }

        for (name, handler) in cfg.userContentController.handlers {
            let proxy = WKMessageProxy(controller: cfg.userContentController, handler: handler)
            messageProxies[name] = proxy
            wkConfig.userContentController.add(proxy, name: name)
        }

        let wv = WKWebView(frame: .zero, configuration: wkConfig)
        wv.navigationDelegate = self
        wv.allowsBackForwardNavigationGestures = true
        wv.isFindInteractionEnabled = true
        wv.isInspectable = true

        if cfg.blockThirdPartyCookiesByDefault {
            Task {
                await installDefaultPrivacyRules(on: wv.configuration.userContentController, extra: cfg.userContentController.contentRuleListsJSON)
            }
        }
        return wv
    }

    private func installDefaultPrivacyRules(on ucc: WKUserContentController, extra: [(identifier: String, json: String)]) async {
        let defaultJSON = """
        [{"trigger":{"url-filter":".*","load-type":["third-party"]},"action":{"type":"block-cookies"}}]
        """
        if let list = try? await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "io.github.hjanuschka.crwebview.3pcookies.v1",
            encodedContentRuleList: defaultJSON
        ) {
            ucc.add(list)
        }
        for item in extra {
            if let list = try? await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: item.identifier,
                encodedContentRuleList: item.json
            ) {
                ucc.add(list)
            }
        }
    }

    // MARK: - WKWebView-Compatible Navigation & JS Surface

    public func load(_ request: URLRequest) {
        var req = request
        req.attribution = .user
        if let blinkAdapter {
            blinkAdapter.load(req)
        } else {
            wkWebView?.load(req)
        }
    }

    public func loadHTMLString(_ string: String, baseURL: URL?) {
        if let blinkAdapter {
            blinkAdapter.loadHTMLString(string, baseURL: baseURL)
        } else {
            wkWebView?.loadHTMLString(string, baseURL: baseURL)
        }
    }

    public func goBack() {
        if let blinkAdapter { blinkAdapter.goBack() } else { _ = wkWebView?.goBack() }
    }

    public func goForward() {
        if let blinkAdapter { blinkAdapter.goForward() } else { _ = wkWebView?.goForward() }
    }

    public func reload() {
        if let blinkAdapter { blinkAdapter.reload() } else { _ = wkWebView?.reload() }
    }

    public func stopLoading() {
        if let blinkAdapter { blinkAdapter.stopLoading() } else { wkWebView?.stopLoading() }
    }

    @discardableResult
    public func evaluateJavaScript(_ javaScriptString: String) async throws -> Any? {
        if let blinkAdapter {
            return try await blinkAdapter.evaluateJavaScript(javaScriptString)
        }
        return try await wkWebView?.evaluateJavaScript(javaScriptString)
    }
}

// MARK: - WKNavigationDelegate Bridge
extension CRWebView: WKNavigationDelegate {
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let action = CRNavigationAction(
            request: navigationAction.request,
            isMainFrame: navigationAction.targetFrame?.isMainFrame ?? true,
            isLinkActivated: navigationAction.navigationType == .linkActivated
        )
        let decision = navigationDelegate?.webView(self, decidePolicyFor: action) ?? .allow
        decisionHandler(decision == .allow ? .allow : .cancel)
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        navigationDelegate?.webView(self, didStartProvisionalNavigation: webView.url)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        navigationDelegate?.webView(self, didFinish: webView.url)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationDelegate?.webView(self, didFailWithError: error)
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationDelegate?.webView(self, didFailWithError: error)
    }
}

private final class WKMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var controller: CRUserContentController?
    private weak var handler: CRScriptMessageHandler?

    init(controller: CRUserContentController, handler: CRScriptMessageHandler) {
        self.controller = controller
        self.handler = handler
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let controller, let handler else { return }
        let wrapped = CRScriptMessage(
            name: message.name,
            body: message.body,
            frameURL: message.frameInfo.request.url
        )
        Task { @MainActor in
            handler.userContentController(controller, didReceive: wrapped)
        }
    }
}
