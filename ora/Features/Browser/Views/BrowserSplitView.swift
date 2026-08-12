import SwiftUI

struct BrowserSplitView: View {
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var toolbarManager: ToolbarManager
    @EnvironmentObject var sidebarManager: SidebarManager
    @EnvironmentObject var toastManager: ToastManager
    @EnvironmentObject var splitManager: SplitViewManager
    @Environment(\.theme) private var theme

    private var targetSide: SplitSide {
        sidebarManager.sidebarPosition == .primary ? .primary : .secondary
    }

    private var splitFraction: FractionHolder {
        sidebarManager.sidebarPosition == .primary
            ? sidebarManager.currentFraction
            : sidebarManager.currentFraction.inverted()
    }

    private var minPF: CGFloat {
        sidebarManager.sidebarPosition == .primary ? 0.16 : 0.7
    }

    private var minSF: CGFloat {
        sidebarManager.sidebarPosition == .primary ? 0.7 : 0.16
    }

    private var prioritySide: SplitSide {
        sidebarManager.sidebarPosition == .primary ? .primary : .secondary
    }

    private var dragToHidePFlag: Bool {
        sidebarManager.sidebarPosition == .primary
    }

    private var dragToHideSFlag: Bool {
        sidebarManager.sidebarPosition == .secondary
    }

    var body: some View {
        HSplit(left: { primaryPane() }, right: { secondaryPane() })
            .hide(sidebarManager.hiddenSidebar)
            .splitter { Splitter.invisible() }
            .fraction(splitFraction)
            .constraints(
                minPFraction: minPF,
                minSFraction: minSF,
                priority: prioritySide,
                dragToHideP: dragToHidePFlag,
                dragToHideS: dragToHideSFlag
            )
            .styling(hideSplitter: true)
    }

    private func primaryPane() -> some View {
        paneContent(
            isSidebarPane: sidebarManager.sidebarPosition == .primary,
            isOtherPaneHidden: sidebarManager.hiddenSidebar.side == .secondary
        )
    }

    private func secondaryPane() -> some View {
        paneContent(
            isSidebarPane: sidebarManager.sidebarPosition == .secondary,
            isOtherPaneHidden: sidebarManager.hiddenSidebar.side == .primary
        )
    }

    @ViewBuilder
    private func paneContent(isSidebarPane: Bool, isOtherPaneHidden: Bool) -> some View {
        if isSidebarPane, !isOtherPaneHidden {
            SidebarView()
        } else {
            contentView()
        }
    }

    /// The split renders only while the active tab is one of its members; any other tab
    /// shows alone, and the split is waiting untouched when a member is selected again.
    private var isShowingSplit: Bool {
        guard splitManager.isSplit, let activeTab = tabManager.activeTab else { return false }
        return splitManager.contains(activeTab.id)
    }

    private func contentView() -> some View {
        Group {
            if isShowingSplit {
                splitPanes(splitManager.paneTabIDs)
            } else if let activeTab = tabManager.activeTab {
                BrowserContentContainer {
                    BrowserWebContentView(tab: activeTab)
                }
            } else {
                BrowserContentContainer {
                    HomeView()
                }
            }
        }
        .toast(manager: toastManager)
    }

    // MARK: - Split panes

    /// Renders the panes as right-nested `HSplit`s, so three panes become
    /// `pane0 | (pane1 | pane2)`. Each level gets its own fraction holder keyed by depth,
    /// which is what lets the divider positions persist across launches.
    ///
    /// Type-erased because the nesting is recursive, and an opaque return type cannot be
    /// inferred in terms of itself. Capped at four panes, so the cost is irrelevant.
    private func splitPanes(_ tabIDs: [UUID]) -> AnyView {
        guard tabIDs.count > 1 else {
            return AnyView(pane(for: tabIDs.first))
        }

        let depth = splitManager.paneTabIDs.count - tabIDs.count
        return AnyView(
            HSplit(
                left: { pane(for: tabIDs.first) },
                right: { splitPanes(Array(tabIDs.dropFirst())) }
            )
            .fraction(
                FractionHolder.usingUserDefaults(
                    1.0 / CGFloat(tabIDs.count),
                    key: "ui.split.fraction.\(depth)"
                )
            )
            .constraints(minPFraction: 0.15, minSFraction: 0.15)
        )
    }

    /// Matches BrowserContentContainer's clip radius so the ring hugs the content edge.
    private var paneCornerRadius: CGFloat {
        if #available(macOS 26, *) {
            13
        } else {
            6
        }
    }

    @ViewBuilder
    private func pane(for tabID: UUID?) -> some View {
        if let tabID, let tab = tabManager.tab(withID: tabID) {
            let isFocused = splitManager.focusedTabID == tabID
            BrowserContentContainer {
                BrowserWebContentView(tab: tab, isSplitPane: true)
                    .overlay {
                        // Drawn inside the container so the clip shape trims it to the
                        // pane's own rounded edge. Neutral rather than the accent color:
                        // it should read as "this pane has focus", not as decoration.
                        RoundedRectangle(cornerRadius: paneCornerRadius, style: .continuous)
                            .strokeBorder(
                                theme.foreground.opacity(isFocused ? 0.28 : 0.08),
                                lineWidth: 1
                            )
                            .allowsHitTesting(false)
                    }
            }
            .onTapGesture {
                focusPane(showing: tabID)
            }
        } else {
            BrowserContentContainer { HomeView() }
        }
    }

    private func focusPane(showing tabID: UUID) {
        guard let index = splitManager.indexOfPane(showing: tabID) else { return }
        splitManager.focusPane(at: index)
        tabManager.activateTab(id: tabID)
    }
}
