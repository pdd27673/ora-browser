import Foundation
import os.log

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ExtensionBookmarks")

/// Remembers the extension folders the user granted access to.
///
/// Storing paths is enough only while the app runs unsandboxed. Signing the app turns the
/// sandbox on, and a grant obtained from an open panel then lasts no longer than the
/// launch that produced it — a stored path resolves to a folder the app is not allowed to
/// read, so every extension silently fails to load on the next start. A security-scoped
/// bookmark carries the grant across launches instead.
///
/// Bookmarks are created with security scope where possible and without it otherwise:
/// `.withSecurityScope` depends on the sandbox entitlement, and this build runs both ways
/// depending on how it was signed. A plain bookmark still survives the folder being moved
/// or renamed, so the fallback loses only the part that an unsandboxed app does not need.
final class ExtensionBookmarkStore {
    private let defaults: UserDefaults
    private let bookmarksKey: String
    private let legacyPathsKey: String

    /// URLs whose security scope is currently held open, so access can be balanced.
    private var accessed: Set<URL> = []

    init(
        defaults: UserDefaults = .standard,
        bookmarksKey: String = "ora.extensions.bookmarks",
        legacyPathsKey: String = "ora.extensions.paths"
    ) {
        self.defaults = defaults
        self.bookmarksKey = bookmarksKey
        self.legacyPathsKey = legacyPathsKey
    }

    // MARK: - Saving

    /// Replaces the stored set with bookmarks for `urls`. Folders that cannot be
    /// bookmarked are dropped rather than stored as something that will not resolve.
    func save(_ urls: [URL]) {
        let bookmarks = urls.compactMap { url -> Data? in
            guard let data = makeBookmark(for: url) else {
                logger.error("Couldn't bookmark \(url.path, privacy: .public); it won't persist")
                return nil
            }
            return data
        }
        defaults.set(bookmarks, forKey: bookmarksKey)
        // The path list is what older builds wrote. Once bookmarks exist it is stale, and
        // leaving it behind would let a later migration resurrect removed extensions.
        defaults.removeObject(forKey: legacyPathsKey)
    }

    private func makeBookmark(for url: URL) -> Data? {
        if let scoped = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return scoped
        }
        return try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    // MARK: - Restoring

    /// Resolves every stored bookmark and opens its security scope.
    ///
    /// Scope stays open for the lifetime of the app: WebKit reads an extension's resources
    /// continuously, not once at load, so closing it after loading would break the
    /// extension the moment it needed a file. `releaseAll()` balances it at shutdown.
    func restore() -> [URL] {
        // Converts in place, so the loop below is the only thing that resolves bookmarks —
        // returning migrated URLs from here as well would load each of them twice.
        migrateLegacyPathsIfNeeded()

        var resolved: [URL] = []
        let bookmarks = defaults.array(forKey: bookmarksKey) as? [Data] ?? []
        var refreshed: [Data] = []
        var needsRewrite = false

        for data in bookmarks {
            guard let (url, isStale) = resolveBookmark(data) else {
                logger.error("Dropping an extension bookmark that no longer resolves")
                needsRewrite = true
                continue
            }
            beginAccess(url)
            resolved.append(url)

            // A stale bookmark still resolved, but its encoded location has moved on.
            // Re-encoding now keeps the next launch cheap and avoids it expiring later.
            if isStale, let fresh = makeBookmark(for: url) {
                refreshed.append(fresh)
                needsRewrite = true
            } else {
                refreshed.append(data)
            }
        }

        if needsRewrite {
            defaults.set(refreshed, forKey: bookmarksKey)
        }
        return resolved
    }

    private func resolveBookmark(_ data: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            return (url, isStale)
        }
        isStale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            return (url, isStale)
        }
        return nil
    }

    /// Upgrades the path list written by earlier builds. Paths that are still readable
    /// become bookmarks; ones that are not are dropped, since an unreadable path would
    /// fail on every launch with no way for the user to tell why.
    private func migrateLegacyPathsIfNeeded() {
        guard let paths = defaults.stringArray(forKey: legacyPathsKey), !paths.isEmpty else {
            return
        }
        defaults.removeObject(forKey: legacyPathsKey)

        let existing = defaults.array(forKey: bookmarksKey) as? [Data] ?? []
        var migrated: [Data] = []

        for path in paths {
            let url = URL(fileURLWithPath: path)
            guard FileManager.default.fileExists(atPath: url.path) else {
                logger.notice("Extension folder \(path, privacy: .public) is gone; not migrating")
                continue
            }
            guard let data = makeBookmark(for: url) else { continue }
            migrated.append(data)
        }

        if !migrated.isEmpty {
            defaults.set(existing + migrated, forKey: bookmarksKey)
            logger.info("Migrated \(migrated.count) extension folder(s) to bookmarks")
        }
    }

    // MARK: - Access lifetime

    private func beginAccess(_ url: URL) {
        guard !accessed.contains(url) else { return }
        if url.startAccessingSecurityScopedResource() {
            accessed.insert(url)
        }
    }

    func releaseAll() {
        for url in accessed {
            url.stopAccessingSecurityScopedResource()
        }
        accessed.removeAll()
    }

    deinit {
        for url in accessed {
            url.stopAccessingSecurityScopedResource()
        }
    }
}
