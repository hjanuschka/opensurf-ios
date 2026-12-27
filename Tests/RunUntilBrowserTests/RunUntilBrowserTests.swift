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

    func testThirdPartyImagesWithBlockCookiesAndProprietaryCodecs() async throws {
        let manager = BrowserManager()
        XCTAssertTrue(manager.settings.blockThirdPartyCookies)
        let wv = try XCTUnwrap(manager.activeTab.blinkWebView)

        // 1. Verify third-party subresources (e.g. thumb.wikimedia.org) load cleanly when block-cookies is active
        manager.activeTab.load(URL(string: "https://en.wikipedia.org/wiki/Web_browser")!)
        try await Task.sleep(nanoseconds: 4_500_000_000)

        let imgCheck: Any? = try await withCheckedThrowingContinuation { cont in
            wv.evaluateJavaScript("""
            (() => {
              const t = [...document.querySelectorAll('img')].find(i => (i.currentSrc || i.src).includes('Safari_15'));
              return t ? t.naturalWidth : -1;
            })()
            """) { val, err in
                if let err { cont.resume(throwing: err) } else { cont.resume(returning: val) }
            }
        }
        let nw = (imgCheck as? NSNumber)?.intValue ?? 0
        XCTAssertGreaterThan(nw, 0, "Third-party Wikipedia image must load cleanly when 3P block-cookies is enabled")

        // 2. Verify Chrome-branded codecs (H.264, AAC, HEVC, VP9, AV1) + MSE
        let codecCheck: Any? = try await withCheckedThrowingContinuation { cont in
            wv.evaluateJavaScript("""
            (() => {
              const v = document.createElement('video');
              const a = document.createElement('audio');
              return [
                v.canPlayType('video/mp4; codecs="avc1.640028, mp4a.40.2"'),
                v.canPlayType('video/mp4; codecs="hvc1.1.6.L93.B0"'),
                v.canPlayType('video/webm; codecs="vp09.00.10.08"'),
                v.canPlayType('video/mp4; codecs="av01.0.04M.08"'),
                a.canPlayType('audio/mp4; codecs="mp4a.40.2"'),
                MediaSource.isTypeSupported('video/mp4; codecs="avc1.640028, mp4a.40.2"')
              ].join('|');
            })()
            """) { val, err in
                if let err { cont.resume(throwing: err) } else { cont.resume(returning: val) }
            }
        }
        XCTAssertEqual(codecCheck as? String, "probably|probably|probably|probably|probably|true")
    }

    func testCloudKitSyncSchemaMergeAndBookmarkHTMLImportExport() async {
        let manager = BrowserManager()
        XCTAssertFalse(manager.settings.iCloudSyncEnabled, "iCloud Sync must default OFF until user opts in")

        // 1. Private tabs must NEVER enter the CloudKit sync payload
        let pub = manager.activeTab
        pub.url = URL(string: "https://developer.mozilla.org/")
        let priv = manager.newTab(isPrivate: true)
        priv.url = URL(string: "https://secret.example.com/")
        let payload = manager.makeCloudSyncPayload()
        XCTAssertEqual(payload.openTabs.count, 1)
        XCTAssertEqual(payload.openTabs.first?.urlString, "https://developer.mozilla.org/")

        // 2. CKRecord serialization round-trip (Bookmark, History, OpenTab)
        let bm = BrowserBookmark(title: "Chromium", urlString: "https://www.chromium.org/", tag: "DEV")
        let bmRec = CloudKitRecordSchema.record(from: bm)
        let bmOut = CloudKitRecordSchema.bookmark(from: bmRec)
        XCTAssertEqual(bmOut?.urlString, bm.urlString)
        XCTAssertEqual(bmOut?.title, bm.title)

        let h = HistoryEntry(title: "WPT", urlString: "https://wpt.fyi/", visitedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let hRec = CloudKitRecordSchema.record(from: h)
        let hOut = CloudKitRecordSchema.historyEntry(from: hRec)
        XCTAssertEqual(hOut?.urlString, h.urlString)

        let tabSnap = SyncedTabSnapshot(id: "t1", title: "MDN", urlString: "https://developer.mozilla.org/", deviceName: "iPad Pro")
        let tabOut = CloudKitRecordSchema.openTab(from: CloudKitRecordSchema.record(from: tabSnap))
        XCTAssertEqual(tabOut?.deviceName, "iPad Pro")

        // 3. Deterministic merge + tombstone deletion
        let deleted = BrowserBookmark(title: "Old", urlString: "https://old.example/", tag: "OLD")
        let merged = CloudKitMergeEngine.mergeBookmarks(
            local: [deleted, bm],
            remote: [BrowserBookmark(title: "Remote", urlString: "https://remote.example/", tag: "ICLOUD")],
            deletedIDs: [deleted.id]
        )
        XCTAssertEqual(merged.map(\.urlString), ["https://www.chromium.org/", "https://remote.example/"])

        // 4. Chrome/Safari Netscape Bookmarks.html round-trip
        let html = ChromeBookmarkHTMLCodec.export(merged)
        let reimported = ChromeBookmarkHTMLCodec.parse(html)
        XCTAssertEqual(reimported.map(\.urlString), ["https://www.chromium.org/", "https://remote.example/"])

        // 5. Unentitled simulator build never crashes CKContainer — reports awaitingEntitlement cleanly
        await manager.cloudSync.syncNow(enabled: true, localPayload: payload) { _, _, _, _, _, _ in }
        XCTAssertEqual(manager.cloudSync.state, .awaitingEntitlement)
    }

    func testPrivacyShieldRulesOmniboxAutocompleteAndSessionPrivacy() throws {
        // 1. Built-in Ad & Tracker Privacy Shield JSON parses cleanly with 32 rules
        let rulesJSON = RunUntilPrivacyShield.encodedRulesJSON()
        let parsed = try JSONSerialization.jsonObject(with: Data(rulesJSON.utf8)) as? [[String: Any]]
        XCTAssertEqual(parsed?.count, RunUntilPrivacyShield.ruleCount)
        XCTAssertGreaterThanOrEqual(RunUntilPrivacyShield.ruleCount, 30)

        // 2. Per-host cookie matching is strict (subdomains match, suffix-collision domains do not)
        XCTAssertTrue(RunUntilPrivacyShield.cookieMatches(".wikipedia.org", host: "en.wikipedia.org"))
        XCTAssertTrue(RunUntilPrivacyShield.cookieMatches("example.com", host: "example.com"))
        XCTAssertFalse(RunUntilPrivacyShield.cookieMatches("example.com", host: "notexample.com"))

        // 3. Instant Omnibox Autocomplete surfaces bookmarks + direct URL + EU search
        let manager = BrowserManager()
        let bmMatches = manager.suggestions(for: "wiki")
        XCTAssertTrue(bmMatches.contains(where: { $0.kind == .bookmark && $0.urlString.contains("wikipedia.org") }))
        let urlMatches = manager.suggestions(for: "chromium.org")
        XCTAssertTrue(urlMatches.contains(where: { $0.kind == .directURL && $0.urlString == "https://chromium.org" }))
        let searchMatches = manager.suggestions(for: "blink engine ios")
        XCTAssertTrue(searchMatches.contains(where: { $0.kind == .search }))

        // 4. Tab Session persistence strictly excludes Private tabs
        manager.activeTab.url = URL(string: "https://wpt.fyi/")
        let priv = manager.newTab(isPrivate: true)
        priv.url = URL(string: "https://private-only.example/")
        manager.persistTabSession()
        let savedData = try XCTUnwrap(UserDefaults.standard.data(forKey: "com.rununtil.browser.session.v1"))
        let savedTabs = try JSONDecoder().decode([PersistedTabEntry].self, from: savedData)
        XCTAssertEqual(savedTabs.map(\.urlString), ["https://wpt.fyi/"])
    }

    func testDynamicThemeColorParsingAndMetaTagExtraction() async throws {
        // 1. CSS parser handles hex, shorthand hex, rgb(), rgba() & luminance contrast
        let hnOrange = try XCTUnwrap(PageThemeColor.parseCSS("#ff6600"))
        XCTAssertEqual(hnOrange.red, 1.0, accuracy: 0.01)
        XCTAssertEqual(hnOrange.green, 0.4, accuracy: 0.01)
        XCTAssertFalse(hnOrange.isLight)

        let kroneRed = try XCTUnwrap(PageThemeColor.parseCSS("rgb(200, 16, 46)"))
        XCTAssertFalse(kroneRed.isLight)

        let brightWhite = try XCTUnwrap(PageThemeColor.parseCSS("#fff"))
        XCTAssertTrue(brightWhite.isLight)

        XCTAssertNil(PageThemeColor.parseCSS("rgba(0, 0, 0, 0)"))

        // 2. Live Blink extraction of <meta name="theme-color">
        let manager = BrowserManager()
        let tab = manager.activeTab
        let wv = try XCTUnwrap(tab.blinkWebView)
        tab.url = URL(string: "https://example.com/")
        _ = wv.loadHTMLString(
            "<!doctype html><html><head><meta name=\"theme-color\" content=\"#c8102e\"></head><body>Hi</body></html>",
            baseURL: URL(string: "https://example.com/")
        )
        try await Task.sleep(nanoseconds: 1_800_000_000)
        tab.extractThemeColor()
        try await Task.sleep(nanoseconds: 400_000_000)
        let extracted = try XCTUnwrap(tab.themeColor)
        XCTAssertEqual(extracted.red, 200.0 / 255.0, accuracy: 0.02)
        XCTAssertEqual(extracted.green, 16.0 / 255.0, accuracy: 0.02)
        XCTAssertEqual(extracted.blue, 46.0 / 255.0, accuracy: 0.02)

        // 3. Native CWKWebView.underPageBackgroundColor & native themeColor parity
        XCTAssertNotNil(wv.underPageBackgroundColor)
        let nativeColor = try XCTUnwrap(wv.themeColor)
        let fromNative = try XCTUnwrap(PageThemeColor(uiColor: nativeColor))
        XCTAssertEqual(fromNative.red, 200.0 / 255.0, accuracy: 0.02)
    }

    func testDailyDriverUXAndCookieBannerShield() throws {
        // 1. EU Cookie Banner Shield compiles valid JSON covering Didomi + Sourcepoint + OneTrust
        XCTAssertGreaterThanOrEqual(RunUntilPrivacyShield.cookieBannerRuleCount, 12)
        let cmpJSON = RunUntilPrivacyShield.encodedCookieBannerRulesJSON()
        XCTAssertTrue(cmpJSON.contains("privacy-center"))
        XCTAssertTrue(cmpJSON.contains("privacy-mgmt"))
        let parsed = try JSONSerialization.jsonObject(with: Data(cmpJSON.utf8)) as? [[String: Any]]
        XCTAssertEqual(parsed?.count, RunUntilPrivacyShield.cookieBannerRuleCount)

        // 2. Long-press link/image context menu resolver
        let hit = try XCTUnwrap(BrowserTab.resolveContextMenuHit(
            linkRaw: "https://news.ycombinator.com/item?id=1",
            imageRaw: "https://example.com/hero.png",
            title: "  Show HN  "
        ))
        XCTAssertEqual(hit.linkURL?.absoluteString, "https://news.ycombinator.com/item?id=1")
        XCTAssertEqual(hit.imageURL?.absoluteString, "https://example.com/hero.png")
        XCTAssertEqual(hit.title, "Show HN")
        XCTAssertNil(BrowserTab.resolveContextMenuHit(linkRaw: "javascript:void(0)", imageRaw: nil, title: "bad"))

        // 3. Scroll-to-collapse top chrome state machine
        let manager = BrowserManager()
        let tab = manager.activeTab
        tab.url = URL(string: "https://en.wikipedia.org/wiki/Chromium")
        tab.isLoading = false
        tab.updateScrollCollapse(offsetY: 0, contentHeight: 2400, boundsHeight: 700, bypassCooldown: true)
        XCTAssertFalse(tab.isChromeCollapsed)
        tab.updateScrollCollapse(offsetY: 120, contentHeight: 2400, boundsHeight: 700, bypassCooldown: true)
        XCTAssertTrue(tab.isChromeCollapsed)
        tab.updateScrollCollapse(offsetY: 80, contentHeight: 2400, boundsHeight: 700, bypassCooldown: true)
        XCTAssertFalse(tab.isChromeCollapsed)

        // 4. Bottom-bar swipe tab switching
        let tab1 = manager.activeTab
        let tab2 = manager.newTab(isPrivate: false)
        XCTAssertEqual(manager.activeTabID, tab2.id)
        XCTAssertTrue(manager.switchTab(offset: -1))
        XCTAssertEqual(manager.activeTabID, tab1.id)
        XCTAssertFalse(manager.switchTab(offset: -1))
        XCTAssertTrue(manager.switchTab(offset: 1))
        XCTAssertEqual(manager.activeTabID, tab2.id)
    }

    func testPowerUserZoomPDFAndRecentlyClosedTabs() async throws {
        let manager = BrowserManager()
        let tab = manager.activeTab
        let wv = try XCTUnwrap(tab.blinkWebView)

        // 1. Per-tab zoom clamping & CWKWebView.pageZoom parity
        tab.setPageZoom(1.35)
        XCTAssertEqual(tab.pageZoom, 1.35, accuracy: 0.001)
        XCTAssertEqual(wv.pageZoom, 1.35, accuracy: 0.001)
        tab.setPageZoom(3.0)
        XCTAssertEqual(tab.pageZoom, 1.50, accuracy: 0.001)
        tab.setPageZoom(0.2)
        XCTAssertEqual(tab.pageZoom, 0.75, accuracy: 0.001)
        tab.setPageZoom(1.0)

        // 2. Vector PDF export via CWKWebView.createPDF -> Documents/Downloads
        tab.url = URL(string: "https://example.com/pdf-test")
        _ = wv.loadHTMLString("<!doctype html><html><body><h1>RunUntil PDF Test</h1></body></html>", baseURL: tab.url)
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let pdfURL: URL? = await withCheckedContinuation { cont in
            tab.savePageAsPDF { cont.resume(returning: $0) }
        }
        let savedPDF = try XCTUnwrap(pdfURL)
        let pdfData = try Data(contentsOf: savedPDF)
        XCTAssertTrue(String(data: pdfData.prefix(5), encoding: .ascii) == "%PDF-", "Expected valid %PDF- header")
        try? FileManager.default.removeItem(at: savedPDF)

        // 3. Recently Closed Tabs records Normal tabs and strictly excludes Private tabs
        let normal = manager.newTab(isPrivate: false)
        normal.url = URL(string: "https://orf.at/")
        normal.title = "ORF.at"
        let priv = manager.newTab(isPrivate: true)
        priv.url = URL(string: "https://secret.example/")
        priv.title = "Secret"

        manager.closeTab(priv)
        XCTAssertFalse(manager.recentlyClosedTabs.contains(where: { $0.urlString.contains("secret.example") }))

        manager.closeTab(normal)
        XCTAssertEqual(manager.recentlyClosedTabs.first?.urlString, "https://orf.at/")
        let reopened = try XCTUnwrap(manager.reopenLastClosedTab())
        XCTAssertEqual(reopened.url?.absoluteString, "https://orf.at/")
        XCTAssertFalse(reopened.isPrivate)
    }

    func testChromeBigBrotherTabGroupsOfflineArchiveAndSafetyCheck() async throws {
        let manager = BrowserManager()

        // 1. Color-coded Tab Groups CRUD + collapse + ungroup
        let tab = manager.activeTab
        let group = manager.createTabGroup(name: "Research", color: .teal, assigning: tab)
        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertFalse(group.isCollapsed)
        manager.toggleTabGroupCollapse(group.id)
        XCTAssertTrue(manager.tabGroups.first(where: { $0.id == group.id })?.isCollapsed == true)
        manager.deleteTabGroup(group.id)
        XCTAssertNil(tab.groupID)
        XCTAssertFalse(manager.tabGroups.contains(where: { $0.id == group.id }))

        // 2. Offline Reading List MHTML archive via CWKWebView.createWebArchiveData
        let wv = try XCTUnwrap(tab.blinkWebView)
        tab.url = URL(string: "https://example.com/offline-article")
        tab.title = "Offline Test Article"
        _ = wv.loadHTMLString("<!doctype html><html><body><article><h1>Vienna Offline</h1><p>Saved via MHTML.</p></article></body></html>", baseURL: tab.url)
        try await Task.sleep(nanoseconds: 1_200_000_000)

        let extracted: String? = await withCheckedContinuation { cont in
            tab.extractTextForTranslation { cont.resume(returning: $0) }
        }
        XCTAssertTrue(extracted?.contains("Vienna Offline") == true)

        let saved: OfflinePageEntry? = await withCheckedContinuation { cont in
            manager.saveCurrentPageOffline { cont.resume(returning: $0) }
        }
        let offlineEntry = try XCTUnwrap(saved)
        XCTAssertTrue(offlineEntry.fileName.hasSuffix(".mhtml"))
        XCTAssertGreaterThan(offlineEntry.sizeBytes, 50)
        XCTAssertTrue(manager.offlinePages.contains(where: { $0.id == offlineEntry.id }))
        manager.removeOfflinePage(offlineEntry)
        XCTAssertFalse(manager.offlinePages.contains(where: { $0.id == offlineEntry.id }))

        // 3. Proactive Safety Check detects disabled shield & restores 5/5 protections
        manager.settings.adBlockerEnabled = false
        let degraded = manager.runSafetyCheck()
        XCTAssertEqual(degraded.passedCount, 4)
        XCTAssertFalse(degraded.allProtected)

        manager.enableAllSafetyProtections()
        let full = manager.runSafetyCheck()
        XCTAssertEqual(full.passedCount, 5)
        XCTAssertTrue(full.allProtected)
    }

    func testVerticalTabsAutoLayoutForIPhoneDuoAndIPad() throws {
        // Standard portrait iPhone (iPhone 18 Pro = 402pt, iPhone 16 Pro Max = 440pt): hidden in .auto
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .auto, windowWidth: 402, windowHeight: 874, trailingSafeArea: 0, preference: .auto), .hidden)
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .auto, windowWidth: 440, windowHeight: 956, trailingSafeArea: 0, preference: .auto), .hidden)

        // iPhone Duo Cover display (1398x2034 @3x = 466x678pt, 84pt trailing status-bar strip):
        // Auto-fills the unused right-side strip below clock+Wi-Fi ring directly with Vertical Tabs!
        XCTAssertEqual(
            VerticalTabsLayout.resolve(mode: .auto, windowWidth: 466, windowHeight: 678, leadingSafeArea: 0, trailingSafeArea: 84, preference: .auto),
            .duoTrailingDock(width: 84)
        )

        // iPhone Duo Unfolded (2007x2853 @3x = 669x951pt) & iPad Pro (1024pt+): auto-shows expanded desktop sidebar
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .auto, windowWidth: 669, windowHeight: 951, trailingSafeArea: 0, preference: .auto), .expanded(width: 200))
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .auto, windowWidth: 1024, windowHeight: 1366, trailingSafeArea: 0, preference: .auto), .expanded(width: 224))
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .auto, windowWidth: 1024, windowHeight: 1366, trailingSafeArea: 0, preference: .compact), .compactRail(width: 56))

        // Explicit user overrides: .always works even on portrait iPhone, .off hides everywhere
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .always, windowWidth: 402, windowHeight: 874, trailingSafeArea: 0, preference: .auto), .expanded(width: 172))
        XCTAssertEqual(VerticalTabsLayout.resolve(mode: .off, windowWidth: 466, windowHeight: 678, trailingSafeArea: 84, preference: .auto), .hidden)

        // Codable migration: legacy settings JSON without verticalTabsMode defaults cleanly to .auto
        let legacyJSON = #"{"engine":"blink","searchEngine":"duckduckgo"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: legacyJSON)
        XCTAssertEqual(decoded.verticalTabsMode, .auto)
        XCTAssertEqual(decoded.verticalTabsPreference, .auto)
    }

    func testAll24OfficialEULanguagesLocalizedInAppBundle() throws {
        let bundle = Bundle.main
        let expectedLocales = [
            "bg", "cs", "da", "de", "el", "en", "es", "et", "fi", "fr", "ga", "hr",
            "hu", "it", "lt", "lv", "mt", "nl", "pl", "pt", "ro", "sk", "sl", "sv"
        ]
        for lang in expectedLocales {
            let lprojPath = bundle.path(forResource: lang, ofType: "lproj")
            XCTAssertNotNil(lprojPath, "Missing compiled .lproj bundle for EU official language: \(lang)")
            if let lprojPath, let langBundle = Bundle(path: lprojPath) {
                let localized = langBundle.localizedString(forKey: "Settings & Privacy", value: nil, table: nil)
                XCTAssertFalse(localized.isEmpty, "Empty localization for \(lang)")
                if lang == "de" { XCTAssertEqual(localized, "Einstellungen & Datenschutz") }
                if lang == "fr" { XCTAssertEqual(localized, "Réglages et confidentialité") }
                if lang == "pl" { XCTAssertEqual(localized, "Ustawienia i prywatność") }
            }
        }
    }

    func testPrivateTabBiometricLockAndAppSwitcherPrivacyVeil() throws {
        // 1. NSFaceIDUsageDescription is declared and allowed (zero forbidden keys)
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertNotNil(info["NSFaceIDUsageDescription"] as? String)

        // 2. Normal tab never shows the private veil; Private tab immediately blanks on .inactive & .background
        let manager = BrowserManager()
        XCTAssertTrue(manager.settings.lockPrivateTabsWithBiometrics)
        XCTAssertFalse(manager.shouldShowPrivacyVeil(scenePhase: .active))
        XCTAssertFalse(manager.shouldShowPrivacyVeil(scenePhase: .inactive))
        XCTAssertFalse(manager.shouldShowPrivacyVeil(scenePhase: .background))

        let priv = manager.newTab(isPrivate: true)
        priv.url = URL(string: "https://private.example/")
        XCTAssertFalse(manager.shouldShowPrivacyVeil(scenePhase: .active))
        XCTAssertTrue(manager.shouldShowPrivacyVeil(scenePhase: .inactive), "Must blank App Switcher snapshot on .inactive")
        XCTAssertTrue(manager.shouldShowPrivacyVeil(scenePhase: .background), "Must blank on .background")

        // 3. Backgrounding locks private session and keeps veil up on return to .active until unlocked
        manager.handleScenePhaseChange(.background)
        XCTAssertTrue(manager.isPrivateSessionLocked)
        XCTAssertNil(priv.thumbnail)
        XCTAssertTrue(manager.shouldShowPrivacyVeil(scenePhase: .active))

        // 4. Switching to a Normal tab exits the lock veil cleanly without exposing the Private tab
        let normal = manager.switchToNormalTabOrCreate()
        XCTAssertFalse(normal.isPrivate)
        XCTAssertFalse(manager.shouldShowPrivacyVeil(scenePhase: .active))
    }
}
