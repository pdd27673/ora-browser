import XCTest

/// A driveable manual walkthrough: presses the real keyboard chords against the real
/// app and saves a screenshot after each step to /tmp/ora-ui-shots for inspection.
///
/// This intentionally exercises the Arc-parity surface added in the fork:
/// ⌘T launcher, split view chords, and the sidebar layout.
final class SmokeWalkthroughUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Attached rather than written to disk: the UI-test runner is sandboxed, so
    /// screenshots travel out in the .xcresult bundle instead.
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = app.windows.firstMatch.exists
            ? app.windows.firstMatch.screenshot()
            : XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func settle(_ seconds: TimeInterval = 1.0) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    @MainActor
    func testWalkthroughLauncherSplitAndSidebar() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "Main window should appear")
        settle(2)
        snap(app, "01-launch")

        // ⌘T — the Arc-style launcher dialog must appear even with no active tab.
        app.typeKey("t", modifierFlags: .command)
        settle(1)
        snap(app, "02-cmdT-launcher")

        // Open a first page through the launcher.
        app.typeText("example.com")
        app.typeKey(.enter, modifierFlags: [])
        settle(3)
        snap(app, "03-first-tab")

        // ⌃⇧+ — add a split pane; a second pane with the launcher should appear.
        app.typeKey("=", modifierFlags: [.control, .shift])
        settle(1)
        snap(app, "04-split-added-launcher")

        // Fill the new pane.
        app.typeText("apple.com")
        app.typeKey(.enter, modifierFlags: [])
        settle(3)
        snap(app, "05-split-two-panes")

        // ⌃⇧1 / ⌃⇧2 — pane focus should move (visible via the focus ring).
        app.typeKey("1", modifierFlags: [.control, .shift])
        settle(1)
        snap(app, "06-focus-pane-1")

        // ⌘T while split — the new tab must open alone, leaving the split intact.
        app.typeKey("t", modifierFlags: .command)
        settle(1)
        app.typeText("wikipedia.org")
        app.typeKey(.enter, modifierFlags: [])
        settle(3)
        snap(app, "07-new-tab-outside-split")

        // Clean up what the walkthrough created: close this tab, then break up the
        // split and close its panes.
        app.typeKey("w", modifierFlags: .command)
        settle(1)
        app.typeKey("2", modifierFlags: [.control, .shift])
        settle(1)
        app.typeKey("-", modifierFlags: [.control, .shift])
        settle(1)
        snap(app, "08-split-closed")
        app.typeKey("w", modifierFlags: .command)
        settle(1)
        app.typeKey("w", modifierFlags: .command)
        settle(1)
        snap(app, "09-cleaned-up")

        XCTAssertTrue(app.windows.firstMatch.exists, "App should still be running after the walkthrough")
    }
}
