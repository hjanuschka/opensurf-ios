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
