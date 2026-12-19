import XCTest
@testable import OpenSurfEmbed

/// Shared WKWebView-compatibility test suite designed to run identically against
/// both `.webkit` and `.chromiumBlinkBEK` backends (SOCBB RFP Deliverable #3).
@MainActor
final class ChromiumWebViewCompatTests: XCTestCase {

    private final class NavigationRecorder: CRNavigationDelegate {
        var didStart = false
        var didFinish = false
        var allowNavigation = true
        var finishExpectation: XCTestExpectation?

        func webView(_ webView: CRWebView, decidePolicyFor navigationAction: CRNavigationAction) -> CRNavigationActionPolicy {
            allowNavigation ? .allow : .cancel
        }

        func webView(_ webView: CRWebView, didStartProvisionalNavigation url: URL?) {
            didStart = true
        }

        func webView(_ webView: CRWebView, didFinish url: URL?) {
            didFinish = true
            finishExpectation?.fulfill()
        }
    }

    private final class MessageRecorder: CRScriptMessageHandler {
        var received: [CRScriptMessage] = []
        var expectation: XCTestExpectation?

        func userContentController(_ controller: CRUserContentController, didReceive message: CRScriptMessage) {
            received.append(message)
            expectation?.fulfill()
        }
    }

    func testLoadHTMLStringAndEvaluateJavaScript() async throws {
        let cfg = CRWebViewConfiguration(engineBackend: .webkit)
        cfg.websiteDataStore = .nonPersistent()
        let webView = CRWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        let hostWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first
        hostWindow?.rootViewController?.view.addSubview(webView)
        defer { webView.removeFromSuperview() }

        let nav = NavigationRecorder()
        let finished = expectation(description: "didFinish")
        nav.finishExpectation = finished
        webView.navigationDelegate = nav

        webView.loadHTMLString("<!doctype html><html><head><title>CompatTest</title></head><body><h1>Hello</h1></body></html>", baseURL: URL(string: "https://example.eu/"))
        await fulfillment(of: [finished], timeout: 5.0)

        XCTAssertTrue(nav.didStart)
        XCTAssertTrue(nav.didFinish)
        let docTitle = try await webView.evaluateJavaScript("document.title") as? String
        XCTAssertEqual(docTitle, "CompatTest")

        let sum = try await webView.evaluateJavaScript("21 + 21") as? Int
        XCTAssertEqual(sum, 42)
    }

    func testUserScriptInjectionAndScriptMessageHandlerBridge() async throws {
        let cfg = CRWebViewConfiguration(engineBackend: .webkit)
        cfg.websiteDataStore = .nonPersistent()

        let msgRecorder = MessageRecorder()
        let msgExp = expectation(description: "script message received")
        msgRecorder.expectation = msgExp
        cfg.userContentController.add(msgRecorder, name: "crBridge")
        cfg.userContentController.addUserScript(
            CRUserScript(
                source: "window.__injectedValue = 'ok-from-userscript'; window.webkit.messageHandlers.crBridge.postMessage({status: 'ready'});",
                injectionTime: .atDocumentEnd
            )
        )

        let webView = CRWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        webView.loadHTMLString("<!doctype html><html><body>Bridge</body></html>", baseURL: URL(string: "https://example.eu/"))
        await fulfillment(of: [msgExp], timeout: 5.0)

        let injected = try await webView.evaluateJavaScript("window.__injectedValue") as? String
        XCTAssertEqual(injected, "ok-from-userscript")
        XCTAssertEqual(msgRecorder.received.first?.name, "crBridge")
    }

    func testEmbeddedAppDoesNotDeclareDefaultBrowserURLSchemes() {
        let info = Bundle.main.infoDictionary ?? [:]
        let urlTypes = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let allSchemes = Set(urlTypes.flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] })

        // Apple's Embedded Browser Engine rules require NOT holding Default Browser capability
        XCTAssertFalse(allSchemes.contains("http"), "Embedded app must NOT claim default browser http scheme")
        XCTAssertFalse(allSchemes.contains("https"), "Embedded app must NOT claim default browser https scheme")
    }

    func testChromiumBlinkBEKBackendLoadAndEvaluateJavaScript() async throws {
        try XCTSkipUnless(CRBlinkEngineRegistry.isChromiumWebKitAvailable, "ChromiumWebKit.xcframework not linked")
        let cfg = CRWebViewConfiguration(engineBackend: .chromiumBlinkBEK)
        cfg.websiteDataStore = .nonPersistent()
        let webView = CRWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        XCTAssertEqual(webView.activeBackend, .chromiumBlinkBEK)

        // Attach to key window so Blink frame lifecycle ticks in XCTest host
        let hostWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first
        hostWindow?.rootViewController?.view.addSubview(webView)
        defer { webView.removeFromSuperview() }

        let nav = NavigationRecorder()
        let finished = expectation(description: "blink didFinish")
        nav.finishExpectation = finished
        webView.navigationDelegate = nav

        webView.loadHTMLString("<!doctype html><html><head><title>BlinkCompat</title></head><body><h1>Blink</h1></body></html>", baseURL: URL(string: "https://example.eu/"))
        await fulfillment(of: [finished], timeout: 10.0)

        XCTAssertTrue(nav.didStart)
        XCTAssertTrue(nav.didFinish)
        XCTAssertEqual(webView.title, "BlinkCompat")

        let sum = try await webView.evaluateJavaScript("21 + 21") as? Int
        XCTAssertEqual(sum, 42)
    }
}
