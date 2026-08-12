import Foundation
@testable import Ora
import Testing
import WebKit

/// Pins the user agent actually applied to the web view.
///
/// The original bug assigned a complete UA string to
/// `WKWebViewConfiguration.applicationNameForUserAgent`, which supplies only the trailing
/// application-name fragment — WebKit keeps its own prefix in front of it. The doubled
/// result looks plausible in source and is what Google rejects as an insecure browser.
///
/// This is checked here rather than by loading a page that echoes the header back: that
/// version of the test depended on a third-party service, and duly failed on a day the
/// service returned 503 for reasons having nothing to do with this code.
@MainActor
struct UserAgentTests {
    private func makePage() -> BrowserPage {
        let profile = BrowserEngine.shared.makeProfile(identifier: UUID(), isPrivate: true)
        let configuration = BrowserPageConfiguration.oraDefault(
            userScripts: [],
            privacySettings: SpacePrivacySettings()
        )
        return BrowserEngine.shared.makePage(
            profile: profile,
            configuration: configuration,
            delegate: nil
        )
    }

    @Test func webViewReportsTheConfiguredUserAgent() {
        let webView = makePage().contentView as? WKWebView
        #expect(webView?.customUserAgent == BrowserPageConfiguration.safariUserAgent)
    }

    @Test func userAgentIsNotDoubled() {
        let webView = makePage().contentView as? WKWebView
        let agent = webView?.customUserAgent ?? ""
        // Two "Mozilla" tokens would mean WebKit's prefix survived alongside ours.
        #expect(agent.components(separatedBy: "Mozilla").count - 1 == 1)
    }

    @Test func userAgentClaimsSafari() {
        // Sites gate sign-in on this suffix; losing it is the whole failure mode.
        #expect(BrowserPageConfiguration.safariUserAgent.hasSuffix("Safari/605.1.15"))
        #expect(BrowserPageConfiguration.safariUserAgent.hasPrefix("Mozilla/5.0 (Macintosh;"))
    }

    @Test func spacesInTheAssembledStringAreIntact() {
        // The constant is built by concatenating two literals; a missing space at the join
        // would produce a subtly malformed UA that is easy to miss by eye.
        #expect(!BrowserPageConfiguration.safariUserAgent.contains("Gecko)Version"))
        #expect(BrowserPageConfiguration.safariUserAgent.contains("(KHTML, like Gecko) Version/"))
    }
}
