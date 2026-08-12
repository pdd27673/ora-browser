import AppKit
import SwiftUI

/// One button per installed extension, shown under the sidebar's address display.
/// Clicking runs the extension's action; popups anchor to the clicked button.
struct ExtensionButtonsRow: View {
    @ObservedObject private var manager = ExtensionManager.shared
    @EnvironmentObject var tabManager: TabManager
    @Environment(\.theme) private var theme

    var body: some View {
        if !manager.installed.isEmpty {
            HStack(spacing: 4) {
                ForEach(manager.installed) { item in
                    ExtensionActionButton(
                        icon: manager.actionIcon(for: item, size: 16),
                        tooltip: item.name
                    ) { anchor in
                        manager.performAction(for: item, anchor: anchor, activeTab: tabManager.activeTab)
                    }
                    .frame(width: 24, height: 22)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
        }
    }
}

/// AppKit-backed so the click hands over a concrete NSView for the popup to anchor to.
private struct ExtensionActionButton: NSViewRepresentable {
    let icon: NSImage?
    let tooltip: String
    let onClick: (NSView) -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked(_:)))
        button.isBordered = false
        button.bezelStyle = .accessoryBarAction
        button.imageScaling = .scaleProportionallyDown
        configure(button)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.onClick = onClick
        configure(button)
    }

    private func configure(_ button: NSButton) {
        if let icon {
            icon.size = NSSize(width: 16, height: 16)
            button.image = icon
        } else {
            button.image = NSImage(
                systemSymbolName: "puzzlepiece.extension",
                accessibilityDescription: tooltip
            )
        }
        button.toolTip = tooltip
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onClick: onClick)
    }

    final class Coordinator: NSObject {
        var onClick: (NSView) -> Void

        init(onClick: @escaping (NSView) -> Void) {
            self.onClick = onClick
        }

        @objc func clicked(_ sender: NSButton) {
            onClick(sender)
        }
    }
}
