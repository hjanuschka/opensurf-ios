import XCTest

final class OpenSurfUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchDisplaysAddressBarAndBookmarks() throws {
        let app = XCUIApplication()
        app.launch()

        let addressBar = app.textFields["addressBarTextField"]
        XCTAssertTrue(addressBar.waitForExistence(timeout: 5), "Browser must display URL entry field on launch")
        XCTAssertTrue(app.staticTexts["Bookmarks"].exists, "Browser must display bookmarks on launch")
    }

    @MainActor
    func testCaptureAppStoreScreenshots() throws {
        let outDir = ProcessInfo.processInfo.environment["OPENSURF_SCREENSHOT_DIR"]
        let prefix = ProcessInfo.processInfo.environment["OPENSURF_SCREENSHOT_PREFIX"] ?? "device"

        let app = XCUIApplication()
        app.launch()

        let addressBar = app.textFields["addressBarTextField"]
        XCTAssertTrue(addressBar.waitForExistence(timeout: 8))
        sleep(1)
        saveScreenshot(name: "\(prefix)-01-start-page.png", outDir: outDir)

        // 2. Open Engine & Web Platform Diagnostics
        let diagBtn = app.buttons["Open Engine & Web Platform Diagnostics"]
        if diagBtn.waitForExistence(timeout: 4) {
            diagBtn.tap()
            sleep(2)
            saveScreenshot(name: "\(prefix)-02-diagnostics.png", outDir: outDir)
            if app.buttons["Done"].waitForExistence(timeout: 3) {
                app.buttons["Done"].tap()
                sleep(1)
            }
        }

        // 3. Navigate directly to the live WPT Web Platform Samplers scorecard
        addressBar.tap()
        addressBar.typeText("https://www.januschka.com/ios-samplers/\n")
        sleep(4)
        saveScreenshot(name: "\(prefix)-03-browsing.png", outDir: outDir)

        // 4. Open Tab Switcher
        let tabsButton = app.buttons["Tabs"]
        if tabsButton.waitForExistence(timeout: 3) {
            tabsButton.tap()
            sleep(1)
            saveScreenshot(name: "\(prefix)-04-tabs.png", outDir: outDir)
            if app.buttons["Done"].waitForExistence(timeout: 3) {
                app.buttons["Done"].tap()
                sleep(1)
            }
        }
    }

    @MainActor
    func testInteractiveSwipeBackForwardDemo() throws {
        let demoURL = ProcessInfo.processInfo.environment["SWIPE_DEMO_URL"]
            ?? "http://127.0.0.1:8766/page1"
        let embedApp = XCUIApplication(bundleIdentifier: "io.github.hjanuschka.opensurf.embed")
        embedApp.launchArguments = ["--auto-url=\(demoURL)"]
        embedApp.launch()

        // 1. Let Page 1 load & capture its GPU preview snapshot, then tap the big
        //    real <a href="/page2"> button so Chromium creates a true back-history entry!
        sleep(3)
        let tapCenter = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.62))
        tapCenter.tap()
        sleep(3)

        // 2. Half-way peek from left edge (shows Page 1 sliding out with -30% parallax & shadow, then springs back)
        let leftEdge = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.50))
        let peekPoint = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.50))
        leftEdge.press(forDuration: 0.04, thenDragTo: peekPoint, withVelocity: .slow, thenHoldForDuration: 0.6)
        sleep(1)

        // 3. Full interactive left-edge swipe back to Page 1 (pauses mid-slide at 68% so visual slide is unmistakable!)
        let commitBack = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.50))
        leftEdge.press(forDuration: 0.04, thenDragTo: commitBack, withVelocity: .slow, thenHoldForDuration: 0.8)
        sleep(2)

        // 4. Full interactive right-edge swipe forward back to Page 2!
        let rightEdge = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.50))
        let commitFwd = embedApp.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.50))
        rightEdge.press(forDuration: 0.04, thenDragTo: commitFwd, withVelocity: .slow, thenHoldForDuration: 0.8)
        sleep(2)
    }

    private func saveScreenshot(name: String, outDir: String?) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        if let outDir, !outDir.isEmpty {
            let dirURL = URL(fileURLWithPath: outDir, isDirectory: true)
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: dirURL.appendingPathComponent(name))
        }
    }
}
