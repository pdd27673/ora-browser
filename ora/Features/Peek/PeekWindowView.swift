import SwiftUI
@preconcurrency import WebKit

/// Little Arc: a throwaway single-page window (⌥⌘N). Browse, then either close it —
/// leaving no tab behind — or promote the page into the main window's current space.
struct PeekWindowView: View {
    @StateObject private var model = PeekPageModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            chrome
            Divider()
            PeekWebViewRepresentable(webView: model.webView)
        }
        .frame(minWidth: 480, minHeight: 320)
        .background(.background)
    }

    private var chrome: some View {
        HStack(spacing: 8) {
            Button {
                model.webView.goBack()
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(!model.canGoBack)

            Button {
                model.webView.goForward()
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!model.canGoForward)

            TextField("Search or enter URL", text: $model.addressText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13))
                .onSubmit { model.navigate() }

            Button {
                model.promoteToTab()
                dismiss()
            } label: {
                Label("Open in Ora", systemImage: "arrow.up.forward.app")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(model.currentURL == nil)
            .help("Move this page into your current space")
        }
        .buttonStyle(.borderless)
        .padding(10)
    }
}

@MainActor
final class PeekPageModel: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var addressText = ""
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published private(set) var currentURL: URL?

    let webView: WKWebView

    override init() {
        let configuration = WKWebViewConfiguration()
        // Ephemeral by design: a peek window leaves no history or cookies behind.
        configuration.websiteDataStore = .nonPersistent()
        if #available(macOS 15.4, *), ExtensionManager.isSupported {
            configuration.webExtensionController = ExtensionManager.shared.controller
        }
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.customUserAgent = BrowserPageConfiguration.safariUserAgent
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
    }

    func navigate() {
        let input = addressText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }

        let url: URL? = if input.contains("://") {
            URL(string: input)
        } else if input.contains("."), !input.contains(" ") {
            URL(string: "https://\(input)")
        } else {
            URL(
                string: "https://www.google.com/search?q="
                    + (input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? input)
            )
        }
        if let url {
            webView.load(URLRequest(url: url))
        }
    }

    /// Hands the page to the main browser window as a real tab.
    func promoteToTab() {
        guard let url = currentURL else { return }
        NotificationCenter.default.post(
            name: .openURLFromPeek,
            object: nil,
            userInfo: ["url": url]
        )
        NSApp.activate(ignoringOtherApps: true)
    }

    func webView(_ webView: WKWebView, didCommit _: WKNavigation!) {
        currentURL = webView.url
        addressText = webView.url?.absoluteString ?? addressText
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        currentURL = webView.url
        addressText = webView.url?.absoluteString ?? addressText
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }
}

private struct PeekWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> WKWebView {
        webView
    }

    func updateNSView(_: WKWebView, context _: Context) {}
}
