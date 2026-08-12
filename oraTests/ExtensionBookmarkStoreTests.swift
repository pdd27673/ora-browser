@testable import Ora
import XCTest

/// Covers the persistence that keeps extensions loading across launches. The failure this
/// guards against is silent — extensions simply stop appearing — so it is worth pinning
/// down the round trip, the migration from the old path list, and the handling of folders
/// that have gone away.
final class ExtensionBookmarkStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var tempRoot: URL!

    override func setUpWithError() throws {
        suiteName = "ora.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ora-bookmark-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: tempRoot)
    }

    private func makeStore() -> ExtensionBookmarkStore {
        ExtensionBookmarkStore(
            defaults: defaults,
            bookmarksKey: "test.bookmarks",
            legacyPathsKey: "test.paths"
        )
    }

    private func makeFolder(_ name: String) throws -> URL {
        let url = tempRoot.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testSavedFoldersComeBack() throws {
        let first = try makeFolder("one")
        let second = try makeFolder("two")

        let store = makeStore()
        store.save([first, second])
        store.releaseAll()

        let restored = makeStore().restore()
        XCTAssertEqual(
            Set(restored.map(\.standardizedFileURL.path)),
            Set([first, second].map(\.standardizedFileURL.path))
        )
    }

    func testSavingReplacesRatherThanAppends() throws {
        let first = try makeFolder("one")
        let second = try makeFolder("two")

        let store = makeStore()
        store.save([first, second])
        store.save([first])
        store.releaseAll()

        let restored = makeStore().restore()
        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored.first?.standardizedFileURL.path, first.standardizedFileURL.path)
    }

    func testLegacyPathsMigrateToBookmarks() throws {
        let folder = try makeFolder("legacy")
        defaults.set([folder.path], forKey: "test.paths")

        let restored = makeStore().restore()

        XCTAssertEqual(restored.map(\.standardizedFileURL.path), [folder.standardizedFileURL.path])
        XCTAssertNil(
            defaults.stringArray(forKey: "test.paths"),
            "The old path list should be cleared once migrated"
        )
        XCTAssertEqual(
            (defaults.array(forKey: "test.bookmarks") as? [Data])?.count,
            1,
            "Migration should leave a bookmark behind"
        )
    }

    func testMigrationSkipsFoldersThatNoLongerExist() {
        let missing = tempRoot.appendingPathComponent("never-created")
        defaults.set([missing.path], forKey: "test.paths")

        XCTAssertTrue(makeStore().restore().isEmpty)
        XCTAssertNil(defaults.stringArray(forKey: "test.paths"))
    }

    func testMigrationRunsOnlyOnce() throws {
        let folder = try makeFolder("once")
        defaults.set([folder.path], forKey: "test.paths")

        let first = makeStore()
        XCTAssertEqual(first.restore().count, 1)
        first.releaseAll()

        // A second launch must not re-add the same folder, and must not resurrect it if
        // the user has since removed the extension.
        let second = makeStore()
        XCTAssertEqual(second.restore().count, 1)
        second.releaseAll()

        let store = makeStore()
        store.save([])
        XCTAssertTrue(makeStore().restore().isEmpty)
    }

    func testDeletedFolderIsDroppedOnRestore() throws {
        let folder = try makeFolder("doomed")
        let store = makeStore()
        store.save([folder])
        store.releaseAll()

        try FileManager.default.removeItem(at: folder)

        XCTAssertTrue(
            makeStore().restore().isEmpty,
            "A bookmark to a deleted folder should be dropped, not returned"
        )
    }
}
