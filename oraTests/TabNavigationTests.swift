import Foundation
@testable import Ora
import SwiftData
import Testing

/// Covers the keyboard navigation added for Arc shortcut parity: walking the sidebar
/// order with ⌥⌘↑/↓ and reordering the active tab with ⌃⌘↑/↓.
@MainActor
struct TabNavigationTests {
    private struct Fixture {
        let manager: TabManager
        let container: TabContainer
        /// In sidebar order: favourites, then pinned, then normal.
        let tabs: [Tab]

        var orderedIDs: [UUID] {
            container.tabs.sorted { $0.order > $1.order }.map(\.id)
        }
    }

    /// Builds an in-memory TabManager with a single container holding the given tabs,
    /// created directly rather than through `addTab` so no WebView is spun up.
    private func makeFixture(
        favorites: Int = 0,
        pinned: Int = 0,
        normal: Int = 0
    ) throws -> Fixture {
        let modelContainer = try ModelConfiguration.createOraContainer(isPrivate: true)
        let modelContext = ModelContext(modelContainer)
        let manager = TabManager(
            modelContainer: modelContainer,
            modelContext: modelContext,
            mediaController: MediaController()
        )

        let container = manager.createContainer(name: "Test", emoji: "🧪")
        manager.activateContainer(container)

        // `order` is read descending by the sidebar, so counting down keeps the
        // created sequence and the on-screen sequence identical.
        var created: [Tab] = []
        var order = favorites + pinned + normal
        for (type, count) in [(TabType.fav, favorites), (.pinned, pinned), (.normal, normal)] {
            for index in 0 ..< count {
                let url = URL(string: "https://example.com/\(type.rawValue)/\(index)") ?? URL(
                    fileURLWithPath: "/"
                )
                let tab = Tab(
                    url: url,
                    title: "\(type.rawValue)-\(index)",
                    container: container,
                    type: type,
                    order: order,
                    tabManager: manager,
                    isPrivate: true
                )
                modelContext.insert(tab)
                container.tabs.append(tab)
                created.append(tab)
                order -= 1
            }
        }

        return Fixture(manager: manager, container: container, tabs: created)
    }

    @Test func selectAdjacentTabWalksSidebarOrderAcrossSections() throws {
        let fixture = try makeFixture(favorites: 1, pinned: 1, normal: 2)
        fixture.manager.activateTab(fixture.tabs[0])

        for expected in fixture.tabs.dropFirst() {
            fixture.manager.selectAdjacentTab(offset: 1)
            #expect(fixture.manager.activeTab?.id == expected.id)
        }
    }

    @Test func selectAdjacentTabWrapsAtBothEnds() throws {
        let fixture = try makeFixture(normal: 3)

        fixture.manager.activateTab(fixture.tabs[2])
        fixture.manager.selectAdjacentTab(offset: 1)
        #expect(fixture.manager.activeTab?.id == fixture.tabs[0].id)

        fixture.manager.selectAdjacentTab(offset: -1)
        #expect(fixture.manager.activeTab?.id == fixture.tabs[2].id)
    }

    @Test func selectAdjacentTabIsANoOpForASingleTab() throws {
        let fixture = try makeFixture(normal: 1)
        fixture.manager.activateTab(fixture.tabs[0])

        fixture.manager.selectAdjacentTab(offset: 1)
        #expect(fixture.manager.activeTab?.id == fixture.tabs[0].id)
    }

    @Test func moveActiveTabReordersWithinItsSection() throws {
        let fixture = try makeFixture(normal: 3)
        fixture.manager.activateTab(fixture.tabs[0])

        fixture.manager.moveActiveTab(offset: 1)

        #expect(fixture.orderedIDs == [fixture.tabs[1].id, fixture.tabs[0].id, fixture.tabs[2].id])
    }

    @Test func moveActiveTabStopsAtTheSectionEdges() throws {
        let fixture = try makeFixture(normal: 2)
        let before = fixture.orderedIDs

        fixture.manager.activateTab(fixture.tabs[0])
        fixture.manager.moveActiveTab(offset: -1)

        #expect(fixture.orderedIDs == before)
    }

    @Test func moveActiveTabNeverCrossesIntoAnotherSection() throws {
        let fixture = try makeFixture(pinned: 1, normal: 1)
        let normalTab = fixture.tabs[1]
        fixture.manager.activateTab(normalTab)

        // The pinned tab sits directly above it in the sidebar, but sections are sealed.
        fixture.manager.moveActiveTab(offset: -1)

        #expect(fixture.orderedIDs == fixture.tabs.map(\.id))
        #expect(normalTab.type == .normal)
    }
}
