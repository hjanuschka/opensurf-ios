import Foundation
import SwiftUI
import UIKit
import WebKit

/// Production WKWebView implementation of `BrowserEngineManaging` for Phase 1.
/// Keeps a dedicated WKWebView per tab, enforces nonPersistent stores for Private tabs,
/// applies third-party cookie/tracker blocking by default, and supports native downloads,
/// HTTPS upgrades, desktop user-agent switching, and JS dialogs.
@MainActor
public final class WebKitBrowserEngine: NSObject, BrowserEngineManaging {
    public let engineKind: EngineKind = .webkit

    public var onTabUpdated: ((UUID, (inout BrowserTab) -> Void) -> Void)?
    public var onOpenNewTab: ((URL, Bool) -> Void)?
    public var onHistoryVisit: ((URL, String, Bool) -> Void)?
    public var onDialogRequest: ((BrowserDialogRequest) -> Void)?
    public var onDownloadFinished: ((URL) -> Void)?

    private var webViews: [UUID: WKWebView] = [:]
    private var tabPrivacyFlags: [UUID: Bool] = [:]
    private var observations: [UUID: [NSKeyValueObservation]] = [:]
    private var activeDownloads: [ObjectIdentifier: URL] = [:]
    private var compiledRuleList: WKContentRuleList?
    private var privacyConfig = BrowserPrivacyConfig()

    private static let desktopUA =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    public override init() {
        super.init()
        Task {
            await compileDefaultContentRules()
        }
    }

    private func compileDefaultContentRules() async {
        do {
            let list = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: ContentBlockerRules.identifier,
                encodedContentRuleList: ContentBlockerRules.rulesJSON
            )
            self.compiledRuleList = list
            if privacyConfig.blockThirdPartyTrackers, let list {
                for webView in webViews.values {
                    webView.configuration.userContentController.add(list)
                }
            }
        } catch {
            // Non-fatal: continue with WKWebView default ITP protections.
        }
    }

    public func webView(for tabID: UUID, isPrivate: Bool) -> WKWebView {
        if let existing = webViews[tabID] {
            return existing
        }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = isPrivate ? .nonPersistent() : .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = [.all]
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences.preferredContentMode = privacyConfig.desktopUserAgent ? .desktop : .recommended

        if privacyConfig.blockThirdPartyTrackers, let list = compiledRuleList {
            config.userContentController.add(list)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isInspectable = true
        webView.customUserAgent = privacyConfig.desktopUserAgent ? Self.desktopUA : nil

        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(self, action: #selector(handlePullToRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        webViews[tabID] = webView
        tabPrivacyFlags[tabID] = isPrivate
        attachObservers(for: tabID, webView: webView)

        return webView
    }

    @objc private func handlePullToRefresh(_ sender: UIRefreshControl) {
        for webView in webViews.values where webView.scrollView.refreshControl === sender {
            webView.reload()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                sender.endRefreshing()
            }
            break
        }
    }

    private func attachObservers(for tabID: UUID, webView: WKWebView) {
        let obs: [NSKeyValueObservation] = [
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let title = (wv.title?.isEmpty == false) ? wv.title! : URLResolver.displayHost(for: wv.url)
                    self?.onTabUpdated?(tabID) { tab in
                        if !title.isEmpty { tab.title = title }
                    }
                }
            },
            webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let url = wv.url
                    self?.onTabUpdated?(tabID) { tab in
                        tab.url = url
                        tab.isSecureConnection = (url?.scheme?.lowercased() == "https") && wv.hasOnlySecureContent
                    }
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let progress = wv.estimatedProgress
                    self?.onTabUpdated?(tabID) { tab in
                        tab.estimatedProgress = progress
                    }
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let loading = wv.isLoading
                    self?.onTabUpdated?(tabID) { tab in
                        tab.isLoading = loading
                    }
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let canBack = wv.canGoBack
                    self?.onTabUpdated?(tabID) { tab in
                        tab.canGoBack = canBack
                    }
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let canFwd = wv.canGoForward
                    self?.onTabUpdated?(tabID) { tab in
                        tab.canGoForward = canFwd
                    }
                }
            },
            webView.observe(\.hasOnlySecureContent, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor in
                    let secure = (wv.url?.scheme?.lowercased() == "https") && wv.hasOnlySecureContent
                    self?.onTabUpdated?(tabID) { tab in
                        tab.isSecureConnection = secure
                    }
                }
            }
        ]
        observations[tabID] = obs
    }

    public func load(url: URL, in tabID: UUID, isPrivate: Bool) {
        let wv = webView(for: tabID, isPrivate: isPrivate)
        onTabUpdated?(tabID) { tab in
            tab.url = url
            tab.lastErrorDescription = nil
        }
        var request = URLRequest(url: url)
        request.attribution = .user
        wv.load(request)
    }

    public func goBack(in tabID: UUID) {
        webViews[tabID]?.goBack()
    }

    public func goForward(in tabID: UUID) {
        webViews[tabID]?.goForward()
    }

    public func reload(in tabID: UUID) {
        webViews[tabID]?.reload()
    }

    public func stopLoading(in tabID: UUID) {
        webViews[tabID]?.stopLoading()
    }

    public func removeTab(_ tabID: UUID) {
        observations.removeValue(forKey: tabID)
        if let wv = webViews.removeValue(forKey: tabID) {
            wv.stopLoading()
            wv.navigationDelegate = nil
            wv.uiDelegate = nil
        }
        tabPrivacyFlags.removeValue(forKey: tabID)
    }

    public func applyPrivacyConfig(_ config: BrowserPrivacyConfig) {
        let desktopChanged = (config.desktopUserAgent != privacyConfig.desktopUserAgent)
        privacyConfig = config

        for webView in webViews.values {
            webView.configuration.userContentController.removeAllContentRuleLists()
            if config.blockThirdPartyTrackers, let list = compiledRuleList {
                webView.configuration.userContentController.add(list)
            }
            webView.configuration.defaultWebpagePreferences.preferredContentMode =
                config.desktopUserAgent ? .desktop : .recommended
            webView.customUserAgent = config.desktopUserAgent ? Self.desktopUA : nil
            if desktopChanged && webView.url != nil {
                webView.reload()
            }
        }
    }

    public func clearAllWebsiteData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
    }

    public func evaluateJavaScript(_ script: String, in tabID: UUID) async throws -> Any? {
        guard let wv = webViews[tabID] else { return nil }
        return try await wv.evaluateJavaScript(script)
    }

    public func findInPage(query: String, in tabID: UUID) async -> Int {
        guard let wv = webViews[tabID] else { return 0 }
        let escaped = query
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        let js = """
        (function(q) {
          document.querySelectorAll('mark.__opensurf_find').forEach(function(m) {
            var p = m.parentNode;
            if (p) { p.replaceChild(document.createTextNode(m.textContent), m); p.normalize(); }
          });
          if (!q) return 0;
          var lower = q.toLowerCase();
          var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
          var nodes = [];
          while (walker.nextNode()) {
            var n = walker.currentNode;
            if (n.parentElement && ['SCRIPT','STYLE','NOSCRIPT'].indexOf(n.parentElement.tagName) === -1) {
              if (n.nodeValue.toLowerCase().indexOf(lower) !== -1) nodes.push(n);
            }
          }
          var count = 0;
          var first = null;
          nodes.forEach(function(n) {
            var text = n.nodeValue;
            var idx = text.toLowerCase().indexOf(lower);
            if (idx === -1) return;
            var frag = document.createDocumentFragment();
            var cur = 0;
            while (idx !== -1) {
              if (idx > cur) frag.appendChild(document.createTextNode(text.slice(cur, idx)));
              var mark = document.createElement('mark');
              mark.className = '__opensurf_find';
              mark.style.background = '#FFD028';
              mark.style.color = '#000';
              mark.textContent = text.slice(idx, idx + q.length);
              if (!first) first = mark;
              frag.appendChild(mark);
              count++;
              cur = idx + q.length;
              idx = text.toLowerCase().indexOf(lower, cur);
            }
            if (cur < text.length) frag.appendChild(document.createTextNode(text.slice(cur)));
            if (n.parentNode) n.parentNode.replaceChild(frag, n);
          });
          if (first) first.scrollIntoView({behavior: 'smooth', block: 'center'});
          return count;
        })('\(escaped)');
        """
        let result = try? await wv.evaluateJavaScript(js)
        return (result as? Int) ?? (result as? NSNumber)?.intValue ?? 0
    }

    public func clearFindInPage(in tabID: UUID) async {
        _ = await findInPage(query: "", in: tabID)
    }

    private func tabID(for webView: WKWebView) -> UUID? {
        webViews.first(where: { $0.value === webView })?.key
    }
}

// MARK: - WKNavigationDelegate
extension WebKitBrowserEngine: WKNavigationDelegate {
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }

        // Open non-http/https schemes (e.g., mailto:, tel:) via system only when user-initiated.
        if let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           !["http", "https", "about", "data", "blob"].contains(scheme) {
            if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            decisionHandler(.download)
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let id = tabID(for: webView) else { return }
        let isPrivate = tabPrivacyFlags[id] ?? false
        let url = webView.url
        let title = (webView.title?.isEmpty == false) ? webView.title! : URLResolver.displayHost(for: url)

        onTabUpdated?(id) { tab in
            tab.url = url
            tab.title = title.isEmpty ? "Untitled" : title
            tab.isSecureConnection = (url?.scheme?.lowercased() == "https") && webView.hasOnlySecureContent
            tab.lastErrorDescription = nil
        }

        if let url, !isPrivate {
            onHistoryVisit?(url, title, false)
        }
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error, in: webView)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error, in: webView)
    }

    private func handleNavigationError(_ error: Error, in webView: WKWebView) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        guard let id = tabID(for: webView) else { return }
        onTabUpdated?(id) { tab in
            tab.lastErrorDescription = error.localizedDescription
            tab.isLoading = false
        }
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
}

// MARK: - WKUIDelegate
extension WebKitBrowserEngine: WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            let isPrivate = tabID(for: webView).flatMap { tabPrivacyFlags[$0] } ?? false
            onOpenNewTab?(url, isPrivate)
        }
        return nil
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let host = frame.request.url?.host ?? "This page"
        onDialogRequest?(BrowserDialogRequest(originHost: host, kind: .alert(message: message, completion: completionHandler)))
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let host = frame.request.url?.host ?? "This page"
        onDialogRequest?(BrowserDialogRequest(originHost: host, kind: .confirm(message: message, completion: completionHandler)))
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let host = frame.request.url?.host ?? "This page"
        onDialogRequest?(BrowserDialogRequest(
            originHost: host,
            kind: .prompt(message: prompt, defaultText: defaultText ?? "", completion: completionHandler)
        ))
    }
}

// MARK: - WKDownloadDelegate
extension WebKitBrowserEngine: WKDownloadDelegate {
    public func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let sanitized = suggestedFilename.replacingOccurrences(of: "/", with: "_")
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenSurfDownloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let targetURL = dest.appendingPathComponent(sanitized)
        try? FileManager.default.removeItem(at: targetURL)
        activeDownloads[ObjectIdentifier(download)] = targetURL
        completionHandler(targetURL)
    }

    public func downloadDidFinish(_ download: WKDownload) {
        if let url = activeDownloads.removeValue(forKey: ObjectIdentifier(download)) {
            onDownloadFinished?(url)
        }
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        activeDownloads.removeValue(forKey: ObjectIdentifier(download))
    }
}

// MARK: - SwiftUI Representable
public struct WebViewContainer: UIViewRepresentable {
    public let engine: WebKitBrowserEngine
    public let tabID: UUID
    public let isPrivate: Bool

    public func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .systemBackground
        mountWebView(in: container)
        return container
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        mountWebView(in: uiView)
    }

    private func mountWebView(in container: UIView) {
        let target = engine.webView(for: tabID, isPrivate: isPrivate)
        if container.subviews.first === target { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        target.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(target)
        NSLayoutConstraint.activate([
            target.topAnchor.constraint(equalTo: container.topAnchor),
            target.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            target.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            target.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
    }
}
