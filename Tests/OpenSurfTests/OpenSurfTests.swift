import XCTest
@testable import OpenSurf

@MainActor
final class OpenSurfTests: XCTestCase {

    // MARK: - URLResolver & Direct Default-Browser Routing

    func testResolveExplicitHTTPSAndHTTPURLs() {
        XCTAssertEqual(
            URLResolver.resolve(input: "https://developer.mozilla.org/en-US/docs/Web/API", searchEngine: .duckDuckGo)?.absoluteString,
            "https://developer.mozilla.org/en-US/docs/Web/API"
        )
        XCTAssertEqual(
            URLResolver.resolve(input: "http://example.eu/test", searchEngine: .duckDuckGo)?.absoluteString,
            "http://example.eu/test"
        )
    }

    func testResolveBareDomainUpgradesToHTTPSWhenPreferred() {
        XCTAssertEqual(
            URLResolver.resolve(input: "open-web-advocacy.org", searchEngine: .duckDuckGo, preferHTTPS: true)?.absoluteString,
            "https://open-web-advocacy.org"
        )
        XCTAssertEqual(
            URLResolver.resolve(input: "example.com/path", searchEngine: .duckDuckGo, preferHTTPS: false)?.absoluteString,
            "http://example.com/path"
        )
    }

    func testResolveSearchQueryUsesConfiguredEngine() {
        let resolved = URLResolver.resolve(input: "digital markets act browser engines", searchEngine: .ecosia)
        XCTAssertEqual(resolved?.host, "www.ecosia.org")
        XCTAssertTrue(resolved?.absoluteString.contains("digital%20markets%20act") == true)
    }

    func testExternalWebURLValidationAllowsOnlyDirectHTTPAndHTTPS() {
        let httpsURL = URL(string: "https://wpt.fyi/results/")!
        let httpURL = URL(string: "http://example.org/")!
        let jsURL = URL(string: "javascript:alert(1)")!
        let fileURL = URL(string: "file:///etc/passwd")!

        XCTAssertEqual(URLResolver.validatedExternalWebURL(httpsURL), httpsURL)
        XCTAssertEqual(URLResolver.validatedExternalWebURL(httpURL), httpURL)
        XCTAssertNil(URLResolver.validatedExternalWebURL(jsURL))
        XCTAssertNil(URLResolver.validatedExternalWebURL(fileURL))
    }

    // MARK: - Tab Lifecycle & Private Mode Isolation

    func testTabManagementAndExternalURLHandling() {
        let suiteName = "opensurf.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = BrowserStore(dataStore: LocalBrowserDataStore(defaults: defaults))
        XCTAssertEqual(store.tabs.count, 1)
        XCTAssertFalse(store.activeTab.isPrivate)

        // Incoming external URL into empty Start Page tab navigates directly in-place
        let incoming = URL(string: "https://developer.mozilla.org/")!
        store.handleExternalURL(incoming)
        XCTAssertEqual(store.tabs.count, 1)
        XCTAssertEqual(store.activeTab.url, incoming)

        // Second incoming external URL opens in a new normal tab
        let second = URL(string: "https://wpt.fyi/")!
        store.handleExternalURL(second)
        XCTAssertEqual(store.tabs.count, 2)
        XCTAssertEqual(store.activeTab.url, second)

        // Private tab uses an isolated non-persistent WKWebsiteDataStore
        let privateTab = store.openNewTab(isPrivate: true)
        XCTAssertTrue(privateTab.isPrivate)
        let privateWebView = store.engine.webView(for: privateTab.id, isPrivate: true)
        XCTAssertFalse(privateWebView.configuration.websiteDataStore.isPersistent)

        store.closeAllPrivateTabs()
        XCTAssertTrue(store.privateTabs.isEmpty)
        XCTAssertEqual(store.tabs.count, 2)
    }

    // MARK: - Local Bookmarks & History Store

    func testBookmarksAndHistoryPersistence() {
        let suiteName = "opensurf.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let dataStore = LocalBrowserDataStore(defaults: defaults)
        XCTAssertFalse(dataStore.bookmarks.isEmpty)

        let customURL = URL(string: "https://developer.apple.com/support/alternative-browser-engines/")!
        XCTAssertFalse(dataStore.isBookmarked(customURL))
        dataStore.toggleBookmark(title: "Apple BKE Docs", url: customURL)
        XCTAssertTrue(dataStore.isBookmarked(customURL))
        dataStore.toggleBookmark(title: "Apple BKE Docs", url: customURL)
        XCTAssertFalse(dataStore.isBookmarked(customURL))

        dataStore.recordVisit(url: customURL, title: "Apple BKE Docs")
        XCTAssertEqual(dataStore.history.first?.urlString, customURL.absoluteString)
        dataStore.clearHistory()
        XCTAssertTrue(dataStore.history.isEmpty)
    }

    // MARK: - Apple Default Browser & Privacy Manifest Compliance Checks

    func testInfoPlistRegistersHTTPAndHTTPSSchemesWithoutProhibitedKeys() {
        let info = Bundle.main.infoDictionary ?? [:]
        let urlTypes = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let allSchemes = Set(urlTypes.flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] })

        XCTAssertTrue(allSchemes.contains("http"), "Default browser must declare http URL scheme")
        XCTAssertTrue(allSchemes.contains("https"), "Default browser must declare https URL scheme")

        // Ensure prohibited broad permissions for default browsers are NOT present
        XCTAssertNil(info["NSPhotoLibraryUsageDescription"])
        XCTAssertNil(info["NSContactsUsageDescription"])
        XCTAssertNil(info["NSLocationAlwaysAndWhenInUseUsageDescription"])
    }

    func testPrivacyManifestIsBundledAndNonTracking() throws {
        let privacyURL = try XCTUnwrap(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "PrivacyInfo.xcprivacy must be bundled in OpenSurf.app"
        )
        let data = try Data(contentsOf: privacyURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
    }

    func testContentBlockerRulesJSONIsValidAndBlocksThirdPartyCookies() throws {
        let data = try XCTUnwrap(ContentBlockerRules.rulesJSON.data(using: .utf8))
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(parsed.count, 1)
        let hasCookieBlock = parsed.contains { rule in
            let action = rule["action"] as? [String: Any]
            let trigger = rule["trigger"] as? [String: Any]
            let loadTypes = trigger?["load-type"] as? [String] ?? []
            return (action?["type"] as? String) == "block-cookies" && loadTypes.contains("third-party")
        }
        XCTAssertTrue(hasCookieBlock, "Default content blocker must block third-party cookies")
    }
}
