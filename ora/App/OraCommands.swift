import SwiftUI

struct OraCommands: Commands {
    @AppStorage("AppAppearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @AppStorage("ui.sidebar.hidden") private var isSidebarHidden: Bool = false
    @AppStorage("ui.sidebar.position") private var sidebarPosition: SidebarPosition = .primary
    @AppStorage("ui.toolbar.hidden") private var isToolbarHidden: Bool = false
    @AppStorage("ui.toolbar.showfullurl") private var showFullURL: Bool = false
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Window") { openWindow(id: "normal") }
                .keyboardShortcut(KeyboardShortcuts.Window.new.keyboardShortcut)

            Button("New Private Window") { openWindow(id: "private") }
                .keyboardShortcut(KeyboardShortcuts.Window.newPrivate.keyboardShortcut)

            Button("New Little Arc Window") { openWindow(id: "peek") }
                .keyboardShortcut("n", modifiers: [.option, .command])

            Button("New Tab") {
                NotificationCenter.default.post(name: .showLauncher, object: NSApp.keyWindow)
            }.keyboardShortcut(KeyboardShortcuts.Tabs.new.keyboardShortcut)

            Divider()

            ImportDataButton()

            Divider()

            Button("Close Tab") {
                NotificationCenter.default.post(name: .closeActiveTab, object: NSApp.keyWindow)
            }.keyboardShortcut(KeyboardShortcuts.Tabs.close.keyboardShortcut)

            Button("Close Window") {
                if let keyWindow = NSApp.keyWindow,
                   ["Settings", "Passwords", "Little Arc"].contains(keyWindow.title)
                {
                    keyWindow.performClose(nil)
                }
            }
            .keyboardShortcut("w", modifiers: .command)
            .disabled({
                guard let keyWindow = NSApp.keyWindow else { return true }
                return !["Settings", "Passwords", "Little Arc"].contains(keyWindow.title)
            }())
        }

        CommandGroup(after: .undoRedo) {
            Button("Find in Page") {
                NotificationCenter.default.post(name: .findInPage, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Edit.find.keyboardShortcut)

            Button("Find Next") {
                NotificationCenter.default.post(name: .findNextMatch, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Edit.findNext.keyboardShortcut)

            Button("Find Previous") {
                NotificationCenter.default.post(name: .findPreviousMatch, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Edit.findPrevious.keyboardShortcut)

            Divider()

            Button("Copy URL") {
                NotificationCenter.default.post(name: .copyAddressURL, object: nil)
            }
            .keyboardShortcut(KeyboardShortcuts.Address.copyURL.keyboardShortcut)
        }

        CommandGroup(replacing: .sidebar) {
            // APPEARANCE
            Picker("Appearance", selection: Binding(
                get: { AppAppearance(rawValue: appearanceRaw) ?? .system },
                set: { newValue in
                    appearanceRaw = newValue.rawValue
                    NotificationCenter.default.post(
                        name: .setAppearance,
                        object: NSApp.keyWindow,
                        userInfo: ["appearance": newValue.rawValue]
                    )
                }
            )) {
                ForEach(AppAppearance.allCases) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }

            Divider()

            // VISIBILITY
            Button(isSidebarHidden ? "Show Sidebar" : "Hide Sidebar") {
                NotificationCenter.default.post(name: .toggleSidebar, object: nil)
            }
            .keyboardShortcut(KeyboardShortcuts.App.toggleSidebar.keyboardShortcut)

            Button(isToolbarHidden ? "Show Toolbar" : "Hide Toolbar") {
                NotificationCenter.default.post(name: .toggleToolbar, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.App.toggleToolbar.keyboardShortcut)

            Divider()

            // LAYOUT
            Button(sidebarPosition == .primary ? "Right Side Tabs" : "Left Side Tabs") {
                NotificationCenter.default.post(name: .toggleSidebarPosition, object: nil)
            }

            Button(showFullURL ? "Hide Full URL" : "Show Full URL") {
                NotificationCenter.default.post(name: .toggleFullURL, object: NSApp.keyWindow)
            }

            Divider()

            // ZOOM
            Button("Zoom In") {
                NotificationCenter.default.post(name: .zoomIn, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Zoom.zoomIn.keyboardShortcut)

            Button("Zoom Out") {
                NotificationCenter.default.post(name: .zoomOut, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Zoom.zoomOut.keyboardShortcut)

            Button("Actual Size") {
                NotificationCenter.default.post(name: .zoomReset, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Zoom.reset.keyboardShortcut)

            Divider()

            Button("Show Downloads") {
                NotificationCenter.default.post(name: .toggleDownloads, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Downloads.show.keyboardShortcut)

            Button("Enter Full Screen") {
                NotificationCenter.default.post(name: .toggleFullscreen, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Window.fullscreen.keyboardShortcut)

            Divider()
        }

        CommandMenu("Navigation") {
            Button("Reload Page") {
                NotificationCenter.default.post(name: .reloadPage, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Navigation.reload.keyboardShortcut)

            Button("Clear Cache & Reload") {
                NotificationCenter.default.post(name: .clearCacheAndReload, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Navigation.hardReload.keyboardShortcut)

            Button("Stop Loading") {
                NotificationCenter.default.post(name: .stopLoading, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Navigation.stopLoading.keyboardShortcut)

            Button("Clear Cookies & Reload") {
                NotificationCenter.default.post(name: .clearCookiesAndReload, object: NSApp.keyWindow)
            }
            .keyboardShortcut("r", modifiers: [.command, .option, .shift])

            Divider()

            Button("Back") {
                NotificationCenter.default.post(name: .goBack, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Navigation.back.keyboardShortcut)

            Button("Forward") {
                NotificationCenter.default.post(name: .goForward, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Navigation.forward.keyboardShortcut)
        }

        CommandMenu("Tabs") {
            Button("Reopen Closed Tab") {
                NotificationCenter.default.post(name: .restoreLastTab, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.restore.keyboardShortcut)

            Divider()

            Button("Pin Tab") {
                NotificationCenter.default.post(name: .togglePinTab, object: NSApp.keyWindow)
            }.keyboardShortcut(KeyboardShortcuts.Tabs.pin.keyboardShortcut)

            Button("Archive Unpinned Tabs") {
                NotificationCenter.default.post(name: .archiveUnpinnedTabs, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.archiveUnpinned.keyboardShortcut)

            Divider()

            Button("Next Tab") {
                NotificationCenter.default.post(name: .nextTab, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.next.keyboardShortcut)

            Button("Previous Tab") {
                NotificationCenter.default.post(name: .previousTab, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.previous.keyboardShortcut)

            Divider()

            Button("Select Tab Below") {
                NotificationCenter.default.post(name: .selectNextTabInOrder, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.selectNextInOrder.keyboardShortcut)

            Button("Select Tab Above") {
                NotificationCenter.default.post(name: .selectPreviousTabInOrder, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.selectPreviousInOrder.keyboardShortcut)

            Button("Move Tab Down") {
                NotificationCenter.default.post(name: .moveTabDown, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.moveRight.keyboardShortcut)

            Button("Move Tab Up") {
                NotificationCenter.default.post(name: .moveTabUp, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Tabs.moveLeft.keyboardShortcut)

            Divider()

            // Quick Tab Selection (1–9)
            ForEach(1 ... 9, id: \.self) { index in
                Button("Tab \(index)") {
                    NotificationCenter.default.post(
                        name: .selectTabAtIndex,
                        object: NSApp.keyWindow,
                        userInfo: ["index": index]
                    )
                }
                .keyboardShortcut(KeyboardShortcuts.Tabs.keyboardShortcut(for: index))
            }
        }

        CommandMenu("Split View") {
            Button("Add Split") {
                NotificationCenter.default.post(name: .addSplitPane, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Split.add.keyboardShortcut)

            Button("Close Split") {
                NotificationCenter.default.post(name: .closeSplitPane, object: NSApp.keyWindow)
            }
            .keyboardShortcut(KeyboardShortcuts.Split.close.keyboardShortcut)

            Divider()

            ForEach(Array(KeyboardShortcuts.Split.focusPanes.enumerated()), id: \.element.id) { index, definition in
                Button(definition.name) {
                    NotificationCenter.default.post(
                        name: .focusSplitPaneAtIndex,
                        object: NSApp.keyWindow,
                        userInfo: ["index": index + 1]
                    )
                }
                .keyboardShortcut(definition.keyboardShortcut)
            }
        }

        CommandMenu("Spaces") {
            ForEach(Array(KeyboardShortcuts.Spaces.all.enumerated()), id: \.element.id) { index, definition in
                Button(definition.name) {
                    NotificationCenter.default.post(
                        name: .selectContainerAtIndex,
                        object: NSApp.keyWindow,
                        userInfo: ["index": index + 1]
                    )
                }
                .keyboardShortcut(definition.keyboardShortcut)
            }
        }

        CommandMenu("Passwords") {
            Button("Manage Passwords") {
                openPasswordsWindow()
            }
        }

        CommandGroup(replacing: .appInfo) {
            Button("About Ora") { showAboutWindow() }
            Button("Check for Updates") {
                NotificationCenter.default.post(
                    name: .checkForUpdates,
                    object: NSApp.keyWindow
                )
            }
        }

        CommandGroup(replacing: .appSettings) {
            Button("Settings...") {
                openWindow(id: "settings")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }

    // MARK: - Utility Helpers

    private func showAboutWindow() {
        let alert = NSAlert()
        alert.messageText = "Ora Browser"
        alert.informativeText = """
        Version \(getAppVersion())

        Fast, secure, and beautiful browser built for macOS.

        © 2025 Ora Browser
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func getAppVersion() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
        return "\(version) (\(build))"
    }
}
