import XCTest
import ChromiumWebKit
@testable import RunUntilBrowser

@MainActor
final class RunUntilBrowserTests: XCTestCase {
    func testInfoPlistDeclaresHTTPAndHTTPSAndZeroForbiddenKeys() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let urlTypes = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = Set(urlTypes.flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] })
        XCTAssertTrue(schemes.contains("http"), "Default browser must declare http scheme")
        XCTAssertTrue(schemes.contains("https"), "Default browser must declare https scheme")

        let forbidden = [
            "NSPhotoLibraryUsageDescription",
            "NSLocationAlwaysUsageDescription",
            "NSLocationAlwaysAndWhenInUseUsageDescription",
            "NSHomeKitUsageDescription",
            "NSBluetoothAlwaysUsageDescription",
            "NSHealthShareUsageDescription",
            "NSHealthUpdateUsageDescription",
        ]
        for key in forbidden {
            XCTAssertNil(info[key], "Default browser must NOT declare restricted key \(key)")
        }
    }

    func testOmniboxResolvesDomainsHTTPSAndEUSearchQueries() {
        let u1 = OmniboxResolver.resolve("example.com", engine: .duckduckgo, httpsFirst: true)
        XCTAssertEqual(u1?.absoluteString, "https://example.com")

        let u2 = OmniboxResolver.resolve("http://example.org/test", engine: .duckduckgo, httpsFirst: true)
        XCTAssertEqual(u2?.absoluteString, "https://example.org/test")

        let u3 = OmniboxResolver.resolve("chromium blink ios", engine: .ecosia, httpsFirst: true)
        XCTAssertEqual(u3?.host, "www.ecosia.org")

        let u4 = OmniboxResolver.resolve("browser engine", engine: .qwant, httpsFirst: true)
        XCTAssertEqual(u4?.host, "www.qwant.com")
    }

    func testNormalAndPrivateTabIsolationAndOptInDefaults() {
        let manager = BrowserManager()
        XCTAssertFalse(manager.settings.developerToolsOptIn, "CDP must default OFF")
        XCTAssertFalse(manager.settings.extensionsOptIn, "MV3 extensions must default OFF")
        XCTAssertTrue(manager.settings.blockThirdPartyCookies, "3P cookies must be blocked by default")
        XCTAssertTrue(manager.activeTab.isPersistentStore)

        let priv = manager.newTab(isPrivate: true)
        XCTAssertTrue(priv.isPrivate)
        XCTAssertFalse(priv.isPersistentStore)
        XCTAssertEqual(manager.tabs.count, 2)

        // Verify Settings Engine Picker switches cleanly to WebKit and back to Blink
        XCTAssertEqual(manager.settings.engine, .blink)
        manager.switchEngine(to: .webkit)
        XCTAssertEqual(manager.settings.engine, .webkit)
        XCTAssertNotNil(manager.activeTab.wkWebView)
        manager.switchEngine(to: .blink)
        XCTAssertEqual(manager.settings.engine, .blink)
        XCTAssertNotNil(manager.activeTab.blinkWebView)

        manager.closeTab(priv)
        XCTAssertEqual(manager.tabs.count, 1)
    }

    func testLiveBlinkHTMLRenderAndJavaScriptEvaluation() async throws {
        let manager = BrowserManager()
        let wv = try XCTUnwrap(manager.activeTab.blinkWebView)
        let loaded = expectation(description: "HTML loaded in Blink")
        _ = wv.loadHTMLString("<!doctype html><html><body><h1 id='h'>RunUntil Blink OK</h1></body></html>", baseURL: URL(string: "https://rununtil.com/"))

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            loaded.fulfill()
        }
        await fulfillment(of: [loaded], timeout: 5.0)

        let result: Any? = try await withCheckedThrowingContinuation { cont in
            wv.evaluateJavaScript("document.getElementById('h')?.textContent + '|' + (navigator.userAgent.includes('Chrome/') ? 'BLINK' : 'OTHER')") { val, err in
                if let err { cont.resume(throwing: err) }
                else { cont.resume(returning: val) }
            }
        }
        XCTAssertEqual(result as? String, "RunUntil Blink OK|BLINK")
    }

    func testIPadSplitViewAndOptInEngineCompareSingleURL() throws {
        let manager = BrowserManager()
        XCTAssertFalse(manager.settings.engineCompareSplitMode, "Engine Compare Split View must default OFF")
        XCTAssertFalse(manager.isSplitViewActive)

        // 1. iPad 2-tab Split View opens a secondary tab cleanly
        manager.toggleIPadSplitView()
        XCTAssertTrue(manager.isSplitViewActive)
        XCTAssertNotNil(manager.splitSecondaryTab)
        XCTAssertEqual(manager.tabs.count, 2)
        manager.toggleIPadSplitView()
        XCTAssertFalse(manager.isSplitViewActive)

        // 2. Opt-in Settings flag: Single-URL CWKWebView (Blink) vs WKWebView (Apple WebKit)
        manager.setEngineCompareSplitMode(true)
        XCTAssertTrue(manager.settings.engineCompareSplitMode)
        XCTAssertNotNil(manager.compareBlinkTab.blinkWebView)
        XCTAssertNotNil(manager.compareWebKitTab.wkWebView)

        manager.navigate(input: "https://example.com")
        XCTAssertEqual(manager.compareBlinkTab.url?.absoluteString, "https://example.com")
        XCTAssertEqual(manager.compareWebKitTab.url?.absoluteString, "https://example.com")

        manager.setEngineCompareSplitMode(false)
        XCTAssertFalse(manager.settings.engineCompareSplitMode)
        XCTAssertNil(manager.compareCompanionTab)
    }
}
