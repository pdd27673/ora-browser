import SwiftUI

/// The sidebar row for a split: its member tabs rendered as one joined pill,
/// `[tab1 ×] | [tab2 ×]`, the way Arc and Orion draw grouped tabs.
struct SplitTabGroupItem: View {
    let tabs: [Tab]
    let onSelect: (Tab) -> Void
    let onClose: (Tab) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var splitManager: SplitViewManager

    /// The pill highlights as one unit whenever any member is active.
    private var isGroupActive: Bool {
        tabs.contains { tabManager.isActive($0) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                if index > 0 {
                    Rectangle()
                        .fill(theme.invertedSolidWindowBackgroundColor.opacity(0.15))
                        .frame(width: 1)
                        .padding(.vertical, 6)
                }
                SplitGroupSegment(
                    tab: tab,
                    isFocused: tabManager.isActive(tab),
                    isGroupActive: isGroupActive,
                    onSelect: { onSelect(tab) },
                    onClose: { onClose(tab) }
                )
            }
        }
        .background(
            isGroupActive ? theme.activeTabBackground : theme.activeTabBackground.opacity(0.08),
            in: .rect(cornerRadius: 10)
        )
        .overlay(
            ConditionallyConcentricRectangle(cornerRadius: 10)
                .stroke(theme.invertedSolidWindowBackgroundColor.opacity(0.12), lineWidth: 1)
        )
        .contentShape(ConditionallyConcentricRectangle(cornerRadius: 10))
        .contextMenu {
            Button {
                splitManager.closeSplit()
            } label: {
                Label("Ungroup Split", systemImage: "rectangle.split.2x1.slash")
            }
        }
        .geometryGroup()
    }
}

private struct SplitGroupSegment: View {
    let tab: Tab
    let isFocused: Bool
    let isGroupActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovering = false

    private var textColor: Color {
        isGroupActive ? .white : theme.foreground
    }

    var body: some View {
        HStack(spacing: 6) {
            FavIcon(
                isWebViewReady: tab.isWebViewReady,
                favicon: tab.favicon,
                faviconLocalFile: tab.faviconLocalFile,
                textColor: textColor,
                isPlayingMedia: tab.isPlayingMedia
            )
            Text(tab.title)
                .font(.system(size: 12, weight: isFocused ? .semibold : .regular))
                .foregroundColor(textColor.opacity(isFocused ? 1 : 0.75))
                .lineLimit(1)
                .truncationMode(.tail)

            if isHovering {
                ActionButton(icon: "xmark", color: textColor, action: onClose)
                    .help("Close Tab")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovering = $0 }
    }
}
