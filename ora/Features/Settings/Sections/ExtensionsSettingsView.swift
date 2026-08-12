import AppKit
import SwiftUI

struct ExtensionsSettingsView: View {
    @ObservedObject private var manager = ExtensionManager.shared
    @Environment(\.theme) private var theme

    var body: some View {
        List {
            if !ExtensionManager.isSupported {
                Section {
                    Label(
                        "Extensions require macOS 15.4 or later.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .foregroundColor(theme.mutedForeground)
                }
            }

            Section("Installed") {
                if manager.installed.isEmpty {
                    Text("No extensions installed.")
                        .foregroundColor(theme.mutedForeground)
                }
                ForEach(manager.installed) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 13, weight: .medium))
                            Text("\(item.version) — \(item.url.path)")
                                .font(.system(size: 11))
                                .foregroundColor(theme.mutedForeground)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("Remove") {
                            manager.uninstall(item)
                        }
                    }
                }
            }

            Section {
                Button("Install Unpacked Extension…") {
                    pickExtensionFolder()
                }
                .disabled(!ExtensionManager.isSupported)

                Text(
                    "Choose an unpacked extension folder containing a manifest.json — "
                        + "the same format Chrome and Firefox extensions use. Content scripts "
                        + "and blocking work; toolbar popups aren't surfaced yet."
                )
                .font(.system(size: 11))
                .foregroundColor(theme.mutedForeground)

                if let error = manager.lastError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundColor(.red)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func pickExtensionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose an unpacked extension folder (containing manifest.json)"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await ExtensionManager.shared.install(from: url) }
        }
    }
}
