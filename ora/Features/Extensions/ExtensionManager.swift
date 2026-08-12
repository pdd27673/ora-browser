import AppKit
import Foundation
import os.log
@preconcurrency import WebKit

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ExtensionManager")

/// Loads WebExtensions (unpacked, manifest.json-style — the Chrome/Firefox format)
/// through WebKit's native `WKWebExtension` support, available from macOS 15.4.
///
/// v1 scope: content scripts, declarative blocking, storage and messaging — everything a
/// loaded extension does inside pages. Toolbar popups and browser-action UI are not
/// surfaced yet.
@MainActor
final class ExtensionManager: ObservableObject {
    static let shared = ExtensionManager()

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

    private let pathsDefaultsKey = "ora.extensions.paths"
    private var controllerStorage: Any?
    private var contextsByID: [String: Any] = [:]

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
        let paths = UserDefaults.standard.stringArray(forKey: pathsDefaultsKey) ?? []
        for path in paths {
            await install(from: URL(fileURLWithPath: path), persist: false)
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
                persistPaths()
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
        persistPaths()
    }

    private func persistPaths() {
        UserDefaults.standard.set(installed.map(\.url.path), forKey: pathsDefaultsKey)
    }
}
