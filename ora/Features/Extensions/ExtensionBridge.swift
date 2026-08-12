import AppKit
import WebKit

// The adapters that let WebKit's extension machinery see Ora's tabs and windows —
// what makes `tabs.query`, `activeTab` and action popups resolve against real state.

@available(macOS 15.4, *)
final class ExtensionTabAdapter: NSObject, WKWebExtensionTab {
    private(set) weak var tab: Tab?

    init(tab: Tab) {
        self.tab = tab
        super.init()
    }

    func url(for _: WKWebExtensionContext) -> URL? {
        MainActor.assumeIsolated { tab?.url }
    }

    func title(for _: WKWebExtensionContext) -> String? {
        MainActor.assumeIsolated { tab?.title }
    }

    func webView(for _: WKWebExtensionContext) -> WKWebView? {
        MainActor.assumeIsolated { tab?.browserPage?.wkWebView }
    }

    func isSelected(for _: WKWebExtensionContext) -> Bool {
        MainActor.assumeIsolated {
            guard let tab else { return false }
            return tab.tabManager?.isActive(tab) ?? false
        }
    }

    func isPinned(for _: WKWebExtensionContext) -> Bool {
        MainActor.assumeIsolated { tab?.type == .pinned }
    }

    func isPlayingAudio(for _: WKWebExtensionContext) -> Bool {
        MainActor.assumeIsolated { tab?.isPlayingMedia ?? false }
    }

    func isLoadingComplete(for _: WKWebExtensionContext) -> Bool {
        MainActor.assumeIsolated { !(tab?.isLoading ?? false) }
    }

    func window(for _: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        MainActor.assumeIsolated { ExtensionManager.shared.windowAdapterIfAny }
    }

    func activate(for _: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        Task { @MainActor in
            if let tab {
                tab.tabManager?.activateTab(id: tab.id)
            }
            completionHandler(nil)
        }
    }

    func loadURL(_ url: URL, for _: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        Task { @MainActor in
            tab?.loadURL(url.absoluteString)
            completionHandler(nil)
        }
    }
}

@available(macOS 15.4, *)
final class ExtensionWindowAdapter: NSObject, WKWebExtensionWindow {
    private weak var tabManager: TabManager?

    init(tabManager: TabManager) {
        self.tabManager = tabManager
        super.init()
    }

    func tabs(for _: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        MainActor.assumeIsolated {
            guard let container = tabManager?.activeContainer else { return [] }
            return container.tabs.map { ExtensionManager.shared.tabAdapter(for: $0) }
        }
    }

    func activeTab(for _: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        MainActor.assumeIsolated {
            guard let tab = tabManager?.activeTab else { return nil }
            return ExtensionManager.shared.tabAdapter(for: tab)
        }
    }

    func windowType(for _: WKWebExtensionContext) -> WKWebExtension.WindowType {
        .normal
    }

    func windowState(for _: WKWebExtensionContext) -> WKWebExtension.WindowState {
        .normal
    }

    func isPrivate(for _: WKWebExtensionContext) -> Bool {
        false
    }
}
