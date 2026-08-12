import SwiftUI

/// Tracks which tabs are shown side by side in the content area.
///
/// A split is a property of the window, not of a space: the panes hold tab ids and the
/// focused pane's tab is always the `TabManager`'s active tab, so everything that already
/// reads `activeTab` — the URL bar's actions, keyboard commands, the sidebar highlight —
/// keeps working untouched.
@MainActor
final class SplitViewManager: ObservableObject {
    /// Arc caps splits at four panes; more than that and each pane is too narrow to browse.
    /// `nonisolated` so the shortcut definitions can size themselves off it at load time.
    nonisolated static let maxPanes = 4

    /// Tab ids left to right. Fewer than two means the content area renders normally.
    @Published private(set) var paneTabIDs: [UUID] = []
    @Published private(set) var focusedIndex: Int = 0

    var isSplit: Bool {
        paneTabIDs.count > 1
    }

    var canAddPane: Bool {
        paneTabIDs.count < Self.maxPanes
    }

    var focusedTabID: UUID? {
        guard paneTabIDs.indices.contains(focusedIndex) else { return nil }
        return paneTabIDs[focusedIndex]
    }

    /// Opens a split, seeding it with the tab already on screen when there isn't one yet.
    func addPane(_ tabID: UUID, currentTabID: UUID?) {
        if paneTabIDs.isEmpty, let currentTabID {
            paneTabIDs = [currentTabID]
        }
        guard canAddPane, !paneTabIDs.contains(tabID) else { return }
        paneTabIDs.append(tabID)
        focusedIndex = paneTabIDs.count - 1
    }

    func closePane(at index: Int) {
        guard paneTabIDs.indices.contains(index) else { return }
        paneTabIDs.remove(at: index)
        if paneTabIDs.count < 2 {
            paneTabIDs = []
            focusedIndex = 0
        } else {
            focusedIndex = min(focusedIndex, paneTabIDs.count - 1)
        }
    }

    /// Collapses the split back to the focused pane's tab.
    func closeSplit() {
        paneTabIDs = []
        focusedIndex = 0
    }

    func focusPane(at index: Int) {
        guard paneTabIDs.indices.contains(index) else { return }
        focusedIndex = index
    }

    func indexOfPane(showing tabID: UUID) -> Int? {
        paneTabIDs.firstIndex(of: tabID)
    }

    /// Points the focused pane at a different tab — what selecting a sidebar tab does
    /// while a split is open, rather than tearing the split down.
    func replaceFocusedPane(with tabID: UUID) {
        guard isSplit, paneTabIDs.indices.contains(focusedIndex) else { return }
        // Focus the existing pane instead of showing one tab twice.
        if let existing = indexOfPane(showing: tabID) {
            focusedIndex = existing
            return
        }
        paneTabIDs[focusedIndex] = tabID
    }

    /// Drops panes whose tabs no longer exist, e.g. after a tab is closed.
    func prune(keeping liveTabIDs: Set<UUID>) {
        guard !paneTabIDs.isEmpty else { return }
        let survivors = paneTabIDs.filter { liveTabIDs.contains($0) }
        guard survivors.count != paneTabIDs.count else { return }
        paneTabIDs = survivors.count < 2 ? [] : survivors
        focusedIndex = min(focusedIndex, max(paneTabIDs.count - 1, 0))
    }
}
