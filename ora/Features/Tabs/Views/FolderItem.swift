import SwiftUI

/// A sidebar folder: disclosure row plus its tabs, indented, when open.
struct FolderItem: View {
    let folder: Folder
    let onSelectTab: (Tab) -> Void
    let onCloseTab: (Tab) -> Void

    @Environment(\.theme) private var theme
    @EnvironmentObject var tabManager: TabManager
    @State private var isHovering = false
    @State private var isRenaming = false
    @State private var draftName = ""
    @FocusState private var renameFieldFocused: Bool

    private var folderTabs: [Tab] {
        folder.tabs.sorted { $0.order > $1.order }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            headerRow
            if folder.isOpened {
                ForEach(folderTabs) { tab in
                    FolderTabRow(
                        tab: tab,
                        isSelected: tabManager.isActive(tab),
                        onTap: { onSelectTab(tab) },
                        onClose: { onCloseTab(tab) }
                    )
                    .padding(.leading, 18)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: folder.isOpened ? "chevron.down" : "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(theme.mutedForeground)
                .frame(width: 12)

            Image(systemName: folder.isOpened ? "folder.fill" : "folder")
                .font(.system(size: 12))
                .foregroundColor(theme.mutedForeground)

            if isRenaming {
                TextField("Folder name", text: $draftName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .focused($renameFieldFocused)
                    .onSubmit(commitRename)
                    .onExitCommand { isRenaming = false }
            } else {
                Text(folder.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(theme.foreground)
                    .lineLimit(1)
            }

            Spacer()

            if !isRenaming {
                Text("\(folderTabs.count)")
                    .font(.system(size: 11))
                    .foregroundColor(theme.mutedForeground.opacity(0.8))
            }
        }
        .padding(8)
        .background(
            isHovering ? theme.activeTabBackground.opacity(0.1) : .clear,
            in: .rect(cornerRadius: 10)
        )
        .contentShape(ConditionallyConcentricRectangle(cornerRadius: 10))
        .onTapGesture {
            guard !isRenaming else { return }
            tabManager.toggleFolder(folder)
        }
        .onHover { isHovering = $0 }
        .contextMenu {
            Button {
                startRenaming()
            } label: {
                Label("Rename Folder", systemImage: "pencil")
            }
            Button(role: .destructive) {
                tabManager.deleteFolder(folder)
            } label: {
                Label("Delete Folder", systemImage: "trash")
            }
        }
        .onDrop(of: [.text], isTargeted: nil) { providers in
            handleTabDrop(providers)
        }
    }

    private func startRenaming() {
        draftName = folder.name
        isRenaming = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            renameFieldFocused = true
        }
    }

    private func commitRename() {
        let trimmed = draftName.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            tabManager.renameFolder(folder, to: trimmed)
        }
        isRenaming = false
    }

    /// Accepts tab rows dragged from the list; the payload is the tab's UUID string.
    private func handleTabDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let idString = object as? String, let id = UUID(uuidString: idString) else { return }
            Task { @MainActor in
                if let tab = tabManager.tab(withID: id), tab.container.id == folder.container.id {
                    tabManager.moveTab(tab, toFolder: folder)
                }
            }
        }
        return true
    }
}

/// Compact tab row inside an open folder.
private struct FolderTabRow: View {
    let tab: Tab
    let isSelected: Bool
    let onTap: () -> Void
    let onClose: () -> Void

    @Environment(\.theme) private var theme
    @EnvironmentObject var tabManager: TabManager
    @State private var isHovering = false

    private var textColor: Color {
        isSelected ? .white : theme.foreground
    }

    var body: some View {
        HStack(spacing: 8) {
            FavIcon(
                isWebViewReady: tab.isWebViewReady,
                favicon: tab.favicon,
                faviconLocalFile: tab.faviconLocalFile,
                textColor: textColor,
                isPlayingMedia: tab.isPlayingMedia
            )
            Text(tab.title)
                .font(.system(size: 13))
                .foregroundColor(textColor)
                .lineLimit(1)
            Spacer()
            if isHovering {
                ActionButton(icon: "xmark", color: textColor, action: onClose)
                    .help("Close Tab")
            }
        }
        .padding(6)
        .background(
            isSelected
                ? theme.activeTabBackground
                : (isHovering ? theme.activeTabBackground.opacity(0.1) : .clear),
            in: .rect(cornerRadius: 8)
        )
        .contentShape(ConditionallyConcentricRectangle(cornerRadius: 8))
        .onTapGesture(perform: onTap)
        .onHover { isHovering = $0 }
        .contextMenu {
            Button {
                tabManager.moveTab(tab, toFolder: nil)
            } label: {
                Label("Remove from Folder", systemImage: "folder.badge.minus")
            }
            Button(role: .destructive, action: onClose) {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}
