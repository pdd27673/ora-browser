import Foundation
@testable import Ora
import Testing

@MainActor
struct SplitViewManagerTests {
    private func ids(_ count: Int) -> [UUID] {
        (0 ..< count).map { _ in UUID() }
    }

    @Test func addingTheFirstPaneSeedsTheSplitWithTheCurrentTab() {
        let manager = SplitViewManager()
        let tabs = ids(2)

        #expect(!manager.isSplit)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        #expect(manager.paneTabIDs == tabs)
        #expect(manager.isSplit)
        #expect(manager.focusedTabID == tabs[1])
    }

    @Test func addingAPaneAlreadyOnScreenIsIgnored() {
        let manager = SplitViewManager()
        let tabs = ids(2)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        manager.addPane(tabs[0], currentTabID: tabs[1])

        #expect(manager.paneTabIDs == tabs)
    }

    @Test func panesAreCappedAtTheMaximum() {
        let manager = SplitViewManager()
        let tabs = ids(SplitViewManager.maxPanes + 2)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        for tab in tabs.dropFirst(2) {
            manager.addPane(tab, currentTabID: tabs[0])
        }

        #expect(manager.paneTabIDs.count == SplitViewManager.maxPanes)
        #expect(!manager.canAddPane)
    }

    @Test func closingDownToOnePaneEndsTheSplitEntirely() {
        let manager = SplitViewManager()
        let tabs = ids(2)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        manager.closePane(at: 1)

        #expect(manager.paneTabIDs.isEmpty)
        #expect(!manager.isSplit)
        #expect(manager.focusedIndex == 0)
    }

    @Test func closingAPaneFromAThreeWaySplitKeepsTheRest() {
        let manager = SplitViewManager()
        let tabs = ids(3)
        manager.addPane(tabs[1], currentTabID: tabs[0])
        manager.addPane(tabs[2], currentTabID: tabs[0])

        manager.closePane(at: 0)

        #expect(manager.paneTabIDs == [tabs[1], tabs[2]])
        #expect(manager.focusedIndex == 1)
    }

    @Test func splittingWithTheActiveTabSeedsAFreshSplit() {
        let manager = SplitViewManager()
        let tabs = ids(2)

        manager.splitWithActive(tabs[1], activeTabID: tabs[0])

        #expect(manager.paneTabIDs == tabs)
        #expect(manager.focusedTabID == tabs[1])
    }

    @Test func splittingWhileTheActiveTabIsOutsideAnOldSplitReplacesIt() {
        let manager = SplitViewManager()
        let tabs = ids(4)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        // tabs[2] is active but not a member; splitting it with tabs[3]
        // must not graft onto the stale arrangement.
        manager.splitWithActive(tabs[3], activeTabID: tabs[2])

        #expect(manager.paneTabIDs == [tabs[2], tabs[3]])
    }

    @Test func splittingATabWithItselfIsIgnored() {
        let manager = SplitViewManager()
        let tab = UUID()

        manager.splitWithActive(tab, activeTabID: tab)

        #expect(manager.paneTabIDs.isEmpty)
    }

    @Test func membershipReflectsOnlyCurrentPanes() {
        let manager = SplitViewManager()
        let tabs = ids(3)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        #expect(manager.contains(tabs[0]))
        #expect(manager.contains(tabs[1]))
        #expect(!manager.contains(tabs[2]))
    }

    @Test func pruningDropsPanesForClosedTabs() {
        let manager = SplitViewManager()
        let tabs = ids(3)
        manager.addPane(tabs[1], currentTabID: tabs[0])
        manager.addPane(tabs[2], currentTabID: tabs[0])

        manager.prune(keeping: [tabs[0], tabs[2]])

        #expect(manager.paneTabIDs == [tabs[0], tabs[2]])
    }

    @Test func pruningBelowTwoPanesCollapsesTheSplit() {
        let manager = SplitViewManager()
        let tabs = ids(2)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        manager.prune(keeping: [tabs[0]])

        #expect(manager.paneTabIDs.isEmpty)
        #expect(!manager.isSplit)
    }

    @Test func focusingAnOutOfRangePaneIsIgnored() {
        let manager = SplitViewManager()
        let tabs = ids(2)
        manager.addPane(tabs[1], currentTabID: tabs[0])

        manager.focusPane(at: 7)

        #expect(manager.focusedIndex == 1)
    }
}
