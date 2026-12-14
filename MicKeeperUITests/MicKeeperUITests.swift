import XCTest

/// Smoke tests for the built app: it launches, puts its item in the menu bar,
/// and the menu works. Launch arguments override the user's defaults for this
/// run only, so holding stays off and the system input is never changed.
@MainActor final class MicKeeperUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = [
            "-keeperEnabled", "NO",
            "-hasShownWelcome", "YES",
            "-automaticUpdateChecks", "NO",
            "-languageOverride", "en",
            "-AppleLanguages", "(en)"
        ]
        app.launch()
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testMenuShowsMainActions() {
        let menu = openMenu()
        XCTAssertTrue(menu.menuItems["Hold selected microphone"].exists)
        XCTAssertTrue(menu.menuItems["Launch at login"].exists)
        XCTAssertTrue(menu.menuItems["Quit MicKeeper"].exists)

        menu.menuItems["About…"].click()
        XCTAssertTrue(app.windows["About MicKeeper"].waitForExistence(timeout: 5))
    }

    func testQuitFromMenuTerminatesApp() {
        openMenu().menuItems["Quit MicKeeper"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private func openMenu() -> XCUIElement {
        let statusItem = app.statusItems["MicKeeper"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10), "Status item did not appear")
        XCTAssertEqual(statusItem.value as? String, "Holding disabled")
        statusItem.click()
        let menu = statusItem.menus.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "Status item menu did not open")
        return menu
    }
}
