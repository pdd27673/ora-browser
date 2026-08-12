import AppKit
import Foundation
import os.log
@preconcurrency import WebKit

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ExtensionManager")

/// Loads WebExtensions (unpacked, manifest.json-style — the Chrome/Firefox format)
/// through WebKit's native `WKWebExtension` support, available from macOS 15.4.
///
/// Content scripts, blocking, storage and messaging work inside pages; action buttons
/// appear in the sidebar and open their popups anchored to the button. Tab and window
/// state is bridged through the adapters in ExtensionBridge.swift.
@MainActor
final class ExtensionManager: NSObject, ObservableObject {
    static let shared = ExtensionManager()

    override private init() {
        super.init()
    }

    struct InstalledExtension: Identifiable, Equatable {
        let id: String
        let name: String
        let version: String
        let url: URL
    }

    @Published private(set) var installed: [InstalledExtension] = []
    @Published var lastError: String?

    /// True on macOS 15.4+, where WKWebExtension exists.
    nonisolated static var isSupported: Bool {
        if #available(macOS 15.4, *) {
            true
        } else {
            false
        }
    }

    /// Grants are stored as security-scoped bookmarks, not paths, so extensions keep
    /// loading once the app is signed and therefore sandboxed.
    private let bookmarks = ExtensionBookmarkStore()
    private var controllerStorage: Any?
    private var contextsByID: [String: Any] = [:]

    // Tab/window bridging so extensions can resolve tabs.query, activeTab and
    // per-tab actions against Ora's real state.
    private var windowAdapterStorage: Any?
    private var tabAdapters: [UUID: Any] = [:]
    /// Anchor for the next action popup, captured when its toolbar button is clicked.
    private weak var pendingPopupAnchor: NSView?

    @available(macOS 15.4, *)
    var controller: WKWebExtensionController {
        if let existing = controllerStorage as? WKWebExtensionController {
            return existing
        }
        let controller = WKWebExtensionController(configuration: .default())
        controllerStorage = controller
        return controller
    }

    /// Reloads every previously installed extension. Called once at startup.
    func loadPersisted() async {
        guard #available(macOS 15.4, *) else { return }
        for url in bookmarks.restore() {
            await install(from: url, persist: false)
        }
    }

    func install(from url: URL, persist: Bool = true) async {
        guard #available(macOS 15.4, *) else {
            lastError = "Extensions require macOS 15.4 or later."
            return
        }
        do {
            let webExtension = try await WKWebExtension(resourceBaseURL: url)
            let context = WKWebExtensionContext(for: webExtension)

            // Personal-fork policy: everything the manifest asks for is granted up
            // front. A permission prompt UI can replace this later.
            for permission in webExtension.requestedPermissions {
                context.setPermissionStatus(.grantedExplicitly, for: permission)
            }
            for pattern in webExtension.requestedPermissionMatchPatterns {
                context.setPermissionStatus(.grantedExplicitly, for: pattern)
            }

            try controller.load(context)

            let identifier = context.uniqueIdentifier
            contextsByID[identifier] = context
            let item = InstalledExtension(
                id: identifier,
                name: webExtension.displayName ?? url.lastPathComponent,
                version: webExtension.version ?? "—",
                url: url
            )
            installed.removeAll { $0.url == url }
            installed.append(item)
            if persist {
                persistGrants()
            }
            lastError = nil
            logger.info("Loaded extension \(item.name, privacy: .public) \(item.version, privacy: .public)")
        } catch {
            lastError = "Couldn't load \(url.lastPathComponent): \(error.localizedDescription)"
            logger.error("Extension load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func uninstall(_ item: InstalledExtension) {
        guard #available(macOS 15.4, *) else { return }
        if let context = contextsByID[item.id] as? WKWebExtensionContext {
            try? controller.unload(context)
        }
        contextsByID[item.id] = nil
        installed.removeAll { $0.id == item.id }
        persistGrants()
    }

    private func persistGrants() {
        bookmarks.save(installed.map(\.url))
    }

    // MARK: - Tab and window bridging

    /// Hooks the main window's tab manager up as the extension world's window.
    /// Called once from the main (non-private) browser root.
    func attach(tabManager: TabManager) {
        guard #available(macOS 15.4, *) else { return }
        controller.delegate = self
        if windowAdapterStorage == nil {
            let adapter = ExtensionWindowAdapter(tabManager: tabManager)
            windowAdapterStorage = adapter
            controller.didOpenWindow(adapter)
            controller.didFocusWindow(adapter)
        }
    }

    @available(macOS 15.4, *)
    var windowAdapterIfAny: ExtensionWindowAdapter? {
        windowAdapterStorage as? ExtensionWindowAdapter
    }

    @available(macOS 15.4, *)
    func tabAdapter(for tab: Tab) -> ExtensionTabAdapter {
        if let existing = tabAdapters[tab.id] as? ExtensionTabAdapter, existing.tab != nil {
            return existing
        }
        let adapter = ExtensionTabAdapter(tab: tab)
        tabAdapters[tab.id] = adapter
        return adapter
    }

    /// Keeps extensions' idea of the active tab current; drives `activeTab` grants.
    func notifyTabActivated(_ tab: Tab?, previous: Tab?) {
        guard #available(macOS 15.4, *), windowAdapterStorage != nil else { return }
        guard let tab else { return }
        let previousAdapter = previous.map { tabAdapter(for: $0) }
        controller.didActivateTab(tabAdapter(for: tab), previousActiveTab: previousAdapter)
    }

    // MARK: - Action popups

    /// Toolbar-button click: runs the extension's action for the active tab. WebKit
    /// calls back through the delegate when the action wants its popup shown.
    func performAction(for item: InstalledExtension, anchor: NSView, activeTab: Tab?) {
        guard #available(macOS 15.4, *) else { return }
        guard let context = contextsByID[item.id] as? WKWebExtensionContext else { return }
        pendingPopupAnchor = anchor
        context.performAction(for: activeTab.map { tabAdapter(for: $0) })
    }

    func actionIcon(for item: InstalledExtension, size: CGFloat) -> NSImage? {
        guard #available(macOS 15.4, *) else { return nil }
        guard let context = contextsByID[item.id] as? WKWebExtensionContext else { return nil }
        let squareSize = CGSize(width: size, height: size)
        return context.action(for: nil)?.icon(for: squareSize)
            ?? context.webExtension.icon(for: squareSize)
    }
}

@available(macOS 15.4, *)
extension ExtensionManager: WKWebExtensionControllerDelegate {
    nonisolated func webExtensionController(
        _: WKWebExtensionController,
        openWindowsFor _: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        MainActor.assumeIsolated {
            windowAdapterIfAny.map { [$0] } ?? []
        }
    }

    nonisolated func webExtensionController(
        _: WKWebExtensionController,
        focusedWindowFor _: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        MainActor.assumeIsolated { windowAdapterIfAny }
    }

    nonisolated func webExtensionController(
        _: WKWebExtensionController,
        presentActionPopup action: WKWebExtension.Action,
        for _: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        Task { @MainActor in
            if let popover = action.popupPopover, let anchor = self.pendingPopupAnchor {
                popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
            }
            completionHandler(nil)
        }
    }
}
