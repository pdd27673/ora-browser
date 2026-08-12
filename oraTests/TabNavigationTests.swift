import Foundation
@testable import Ora
import SwiftData
import Testing

/// Covers the keyboard navigation added for Arc shortcut parity: walking the sidebar
/// order with ⌥⌘↑/↓ and reordering the active tab with ⌃⌘↑/↓.
@MainActor
struct TabNavigationTests {
    /// Builds an in-memory TabManager with a single container holding the given tabs,
    /// created directly rather than through `addTab` so no WebView is spun up.
    private func makeManager(
        favorites: Int = 0,
        pinned: Int = 0,
        normal: Int = 0
    ) throws -> (TabManager, TabContainer, [Tab]) {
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
                let tab = Tab(
                    url: URL(string: "https://example.com/\(type.rawValue)/\(index)")!,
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

        return (manager, container, created)
    }

    @Test func selectAdjacentTabWalksSidebarOrderAcrossSections() throws {
        let (manager, _, tabs) = try makeManager(favorites: 1, pinned: 1, normal: 2)
        manager.activateTab(tabs[0])

        for expected in tabs.dropFirst() {
            manager.selectAdjacentTab(offset: 1)
            #expect(manager.activeTab?.id == expected.id)
        }
    }

    @Test func selectAdjacentTabWrapsAtBothEnds() throws {
        let (manager, _, tabs) = try makeManager(normal: 3)

        manager.activateTab(tabs[2])
        manager.selectAdjacentTab(offset: 1)
        #expect(manager.activeTab?.id == tabs[0].id)

        manager.selectAdjacentTab(offset: -1)
        #expect(manager.activeTab?.id == tabs[2].id)
    }

    @Test func selectAdjacentTabIsANoOpForASingleTab() throws {
        let (manager, _, tabs) = try makeManager(normal: 1)
        manager.activateTab(tabs[0])

        manager.selectAdjacentTab(offset: 1)
        #expect(manager.activeTab?.id == tabs[0].id)
    }

    @Test func moveActiveTabReordersWithinItsSection() throws {
        let (manager, container, tabs) = try makeManager(normal: 3)
        manager.activateTab(tabs[0])

        manager.moveActiveTab(offset: 1)

        let ordered = container.tabs.sorted { $0.order > $1.order }
        #expect(ordered.map(\.id) == [tabs[1].id, tabs[0].id, tabs[2].id])
    }

    @Test func moveActiveTabStopsAtTheSectionEdges() throws {
        let (manager, container, tabs) = try makeManager(normal: 2)
        let before = container.tabs.sorted { $0.order > $1.order }.map(\.id)

        manager.activateTab(tabs[0])
        manager.moveActiveTab(offset: -1)

        #expect(container.tabs.sorted { $0.order > $1.order }.map(\.id) == before)
    }

    @Test func moveActiveTabNeverCrossesIntoAnotherSection() throws {
        let (manager, container, tabs) = try makeManager(pinned: 1, normal: 1)
        let normalTab = tabs[1]
        manager.activateTab(normalTab)

        // The pinned tab sits directly above it in the sidebar, but sections are sealed.
        manager.moveActiveTab(offset: -1)

        #expect(container.tabs.sorted { $0.order > $1.order }.map(\.id) == tabs.map(\.id))
        #expect(normalTab.type == .normal)
    }
}
