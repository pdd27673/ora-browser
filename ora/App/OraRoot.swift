import Carbon.HIToolbox
import Foundation
import Inject
import SwiftData
import SwiftUI

final class PrivacyMode: ObservableObject {
    @Published var isPrivate: Bool

    init(isPrivate: Bool) {
        self.isPrivate = isPrivate
    }
}

struct OraRoot: View {
    @StateObject private var appState = AppState()
    @StateObject private var keyModifierListener = KeyModifierListener()
    @StateObject private var updateService = UpdateService()
    @StateObject private var mediaController: MediaController
    @StateObject private var tabManager: TabManager
    @StateObject private var historyManager: HistoryManager
    @StateObject private var downloadManager: DownloadManager
    @StateObject private var privacyMode: PrivacyMode
    @StateObject private var sidebarManager = SidebarManager()
    @StateObject private var splitManager = SplitViewManager()
    @StateObject private var toolbarManager = ToolbarManager()
    @StateObject private var dialogManager = DialogManager()
    private let toastManager = ToastManager.shared

    @ObserveInjection var inject

    let tabContext: ModelContext
    let historyContext: ModelContext
    let downloadContext: ModelContext
    @State private var window: NSWindow?

    init(isPrivate: Bool = false) {
        _privacyMode = StateObject(wrappedValue: PrivacyMode(isPrivate: isPrivate))

        let container: ModelContainer
        let modelContext: ModelContext
        do {
            container = try ModelConfiguration.createOraContainer(isPrivate: isPrivate)
            modelContext = ModelContext(container)
        } catch {
            deleteSwiftDataStore("OraData.sqlite")
            fatalError("Failed to initialize ModelContainer: \(error)")
        }

        self.tabContext = modelContext
        self.downloadContext = modelContext
        self.historyContext = modelContext
        let historyManagerObj = StateObject(
            wrappedValue: HistoryManager(
                modelContainer: container,
                modelContext: modelContext
            )
        )
        _historyManager = historyManagerObj

        let media = MediaController()
        _mediaController = StateObject(wrappedValue: media)

        _tabManager = StateObject(
            wrappedValue: TabManager(
                modelContainer: container,
                modelContext: modelContext,
                mediaController: media
            )
        )

        _downloadManager = StateObject(
            wrappedValue: DownloadManager(
                modelContainer: container,
                modelContext: modelContext
            )
        )
    }

    var body: some View {
        BrowserView()
            .background(WindowReader(window: $window))
            .background(
                WindowAccessor(
                    isFullscreen: Binding(
                        get: { appState.isFullscreen },
                        set: { newValue in appState.isFullscreen = newValue }
                    )
                )
            )
            .environment(\.window, window)
            .environmentObject(appState)
            .environmentObject(tabManager)
            .environmentObject(historyManager)
            .environmentObject(mediaController)
            .environmentObject(keyModifierListener)
            .environmentObject(CustomKeyboardShortcutManager.shared)
            .environmentObject(AppearanceManager.shared)
            .environmentObject(downloadManager)
            .environmentObject(updateService)
            .environmentObject(privacyMode)
            .environmentObject(sidebarManager)
            .environmentObject(splitManager)
            .environmentObject(toolbarManager)
            .environmentObject(dialogManager)
            .environmentObject(toastManager)
            .dialogs(manager: dialogManager)
            .modelContext(tabContext)
            .modelContext(historyContext)
            .modelContext(downloadContext)
            .withTheme()
            .enableInjection()
            .onAppear {
                downloadManager.toastManager = toastManager
                Task {
                    let containerIDs = await MainActor.run {
                        (try? tabContext.fetch(FetchDescriptor<TabContainer>()))?.map(\.id) ?? []
                    }
                    await AdBlockService.shared.start(containerIDs: containerIDs)
                }
                Task { await ExtensionManager.shared.loadPersisted() }
                if !privacyMode.isPrivate {
                    ExtensionManager.shared.attach(tabManager: tabManager)
                }

                // Dialog keyboard shortcuts (highest priority — checked first)
                keyModifierListener.registerKeyDownHandler { event in
                    // Escape: dismiss top dialog
                    if event.keyCode == 53, !dialogManager.dialogs.isEmpty {
                        DispatchQueue.main.async { dialogManager.dismissTop() }
                        return true
                    }
                    // Return: confirm top dialog (only if it carries a confirm action)
                    if event.keyCode == 36, let onConfirm = dialogManager.dialogs.last?.onConfirm {
                        DispatchQueue.main.async {
                            onConfirm()
                            dialogManager.dismissTop()
                        }
                        return true
                    }
                    return false
                }

                keyModifierListener.registerKeyDownHandler { event in
                    guard !appState.isFloatingTabSwitchVisible else { return false }

                    if event.keyCode == 48 {
                        if event.modifierFlags.contains(.control) {
                            DispatchQueue.main.async {
                                appState.isFloatingTabSwitchVisible = true
                            }
                            return true
                        }
                    }
                    return false
                }

                // Split view chords, matched by key code rather than SwiftUI key
                // equivalents: ⌃⇧+ types "+" only through shift (and ⌃⇧1 types "!"),
                // so character-based matching can never see these combinations.
                keyModifierListener.registerKeyDownHandler { event in
                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    guard flags == [.control, .shift] else { return false }

                    let post: (Notification.Name, Int?) -> Bool = { name, index in
                        DispatchQueue.main.async {
                            NotificationCenter.default.post(
                                name: name,
                                object: NSApp.keyWindow,
                                userInfo: index.map { ["index": $0] }
                            )
                        }
                        return true
                    }

                    switch Int(event.keyCode) {
                    case kVK_ANSI_Equal, kVK_ANSI_KeypadPlus:
                        return post(.addSplitPane, nil)
                    case kVK_ANSI_Minus, kVK_ANSI_KeypadMinus:
                        return post(.closeSplitPane, nil)
                    case kVK_ANSI_1: return post(.focusSplitPaneAtIndex, 1)
                    case kVK_ANSI_2: return post(.focusSplitPaneAtIndex, 2)
                    case kVK_ANSI_3: return post(.focusSplitPaneAtIndex, 3)
                    case kVK_ANSI_4: return post(.focusSplitPaneAtIndex, 4)
                    default: return false
                    }
                }

                // Cmd+Q quit confirmation
                NotificationCenter.default.addObserver(forName: .quitRequested, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    guard window != nil else {
                        NSApp.reply(toApplicationShouldTerminate: true)
                        return
                    }
                    dialogManager.confirm(
                        title: "Quit Ora?",
                        message: "Are you sure you want to quit?",
                        iconImage: Image("OraColorLogo"),
                        confirmLabel: "Quit",
                        variant: .destructive,
                        onConfirm: { NSApp.reply(toApplicationShouldTerminate: true) },
                        onCancel: { NSApp.reply(toApplicationShouldTerminate: false) }
                    )
                }

                if SettingsStore.shared.autoUpdateEnabled {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        updateService.checkForUpdatesInBackground()
                    }
                }
                NotificationCenter.default.addObserver(forName: .showLauncher, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        // No active-tab guard: ⌘T must work from an empty space too.
                        appState.showLauncher.toggle()
                    }
                }
                NotificationCenter.default.addObserver(forName: .closeActiveTab, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.closeActiveTab()
                    }
                }
                NotificationCenter.default.addObserver(forName: .restoreLastTab, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.restoreLastTab()
                    }
                }
                NotificationCenter.default.addObserver(forName: .findInPage, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        if let activeTab = tabManager.activeTab {
                            appState.showFinderIn = activeTab.id
                        }
                    }
                }
                NotificationCenter.default.addObserver(forName: .toggleFullURL, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    toolbarManager.showFullURL.toggle()
                }
                NotificationCenter.default.addObserver(forName: .toggleToolbar, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        toolbarManager.isToolbarHidden.toggle()
                    }
                }
                NotificationCenter.default.addObserver(forName: .reloadPage, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.reload()
                    }
                }
                NotificationCenter.default.addObserver(forName: .goBack, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.goBack()
                    }
                }
                NotificationCenter.default.addObserver(forName: .goForward, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.goForward()
                    }
                }
                NotificationCenter.default.addObserver(forName: .togglePinTab, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        if let tab = tabManager.activeTab {
                            tabManager.togglePinTab(tab)
                        }
                    }
                }
                NotificationCenter.default.addObserver(forName: .nextTab, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    appState.isFloatingTabSwitchVisible = true
                }
                NotificationCenter.default.addObserver(forName: .previousTab, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    appState.isFloatingTabSwitchVisible = true
                }
                NotificationCenter.default.addObserver(forName: .setAppearance, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    if let raw = note.userInfo?["appearance"] as? String,
                       let mode = AppAppearance(rawValue: raw)
                    {
                        AppearanceManager.shared.appearance = mode
                    }
                }
                NotificationCenter.default.addObserver(forName: .checkForUpdates, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    updateService.checkForUpdates()
                }
                NotificationCenter.default.addObserver(forName: .selectTabAtIndex, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        if let index = note.userInfo?["index"] as? Int {
                            tabManager.selectTabAtIndex(index)
                        }
                    }
                }
                NotificationCenter.default
                    .addObserver(forName: .selectNextTabInOrder, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            tabManager.selectAdjacentTab(offset: 1)
                        }
                    }
                NotificationCenter.default
                    .addObserver(forName: .selectPreviousTabInOrder, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            tabManager.selectAdjacentTab(offset: -1)
                        }
                    }
                NotificationCenter.default.addObserver(forName: .moveTabDown, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.moveActiveTab(offset: 1)
                    }
                }
                NotificationCenter.default.addObserver(forName: .moveTabUp, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.moveActiveTab(offset: -1)
                    }
                }
                NotificationCenter.default
                    .addObserver(forName: .archiveUnpinnedTabs, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            tabManager.archiveUnpinnedTabs()
                        }
                    }
                NotificationCenter.default
                    .addObserver(forName: .selectContainerAtIndex, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            if let index = note.userInfo?["index"] as? Int {
                                tabManager.selectContainerAtIndex(index)
                            }
                        }
                    }
                NotificationCenter.default.addObserver(forName: .stopLoading, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.stopLoading()
                    }
                }
                NotificationCenter.default.addObserver(forName: .zoomIn, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.zoomIn()
                    }
                }
                NotificationCenter.default.addObserver(forName: .zoomOut, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.zoomOut()
                    }
                }
                NotificationCenter.default.addObserver(forName: .zoomReset, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        tabManager.activeTab?.resetZoom()
                    }
                }
                NotificationCenter.default.addObserver(forName: .toggleDownloads, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        downloadManager.isShowingDownloadsHistory.toggle()
                    }
                }
                NotificationCenter.default.addObserver(forName: .toggleFullscreen, object: nil, queue: .main) { note in
                    guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                    (window ?? NSApp.keyWindow)?.toggleFullScreen(nil)
                }
                NotificationCenter.default.addObserver(forName: .addSplitPane, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        guard let container = tabManager.activeContainer,
                              let currentID = tabManager.activeTab?.id else { return }

                        // A split left behind by other tabs shouldn't swallow this one:
                        // splitting a non-member starts a fresh split around it.
                        if splitManager.isSplit, !splitManager.contains(currentID) {
                            splitManager.closeSplit()
                        }
                        guard splitManager.canAddPane else { return }

                        // The new pane is always a fresh empty tab — never an existing
                        // one yanked out of the sidebar — and opens ready to type into.
                        let newTab = tabManager.addTab(
                            container: container,
                            historyManager: historyManager,
                            downloadManager: downloadManager,
                            isPrivate: privacyMode.isPrivate
                        )
                        splitManager.addPane(newTab.id, currentTabID: currentID)
                        tabManager.activateTab(id: newTab.id)
                        // The launcher fills the fresh pane in place; works whether the
                        // per-tab toolbar is shown or hidden.
                        appState.launcherNavigatesInActiveTab = true
                        appState.showLauncher = true
                    }
                }
                NotificationCenter.default.addObserver(forName: .closeSplitPane, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                        // Only acts while the split is actually on screen.
                        guard let activeID = tabManager.activeTab?.id,
                              splitManager.contains(activeID) else { return }
                        splitManager.closePane(at: splitManager.focusedIndex)
                        if let focused = splitManager.focusedTabID {
                            tabManager.activateTab(id: focused)
                        }
                    }
                }
                NotificationCenter.default
                    .addObserver(forName: .focusSplitPaneAtIndex, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            guard let index = note.userInfo?["index"] as? Int else { return }
                            guard let activeID = tabManager.activeTab?.id,
                                  splitManager.contains(activeID) else { return }
                            splitManager.focusPane(at: index - 1)
                            if let focused = splitManager.focusedTabID {
                                tabManager.activateTab(id: focused)
                            }
                        }
                    }
                NotificationCenter.default.addObserver(forName: .openURL, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        let targetWindow = window ?? NSApp.keyWindow
                        if let sender = note.object as? NSWindow {
                            guard sender === targetWindow else { return }
                        } else {
                            guard NSApp.keyWindow === targetWindow else { return }
                        }
                        guard let url = note.userInfo?["url"] as? URL else { return }
                        tabManager.openTab(
                            url: url,
                            historyManager: historyManager,
                            downloadManager: downloadManager,
                            focusAfterOpening: true,
                            isPrivate: privacyMode.isPrivate
                        )
                    }
                }

                NotificationCenter.default.addObserver(forName: .openURLFromPeek, object: nil, queue: .main) { note in
                    Task { @MainActor in
                        // Promotion targets regular browsing windows, never private ones.
                        guard !privacyMode.isPrivate else { return }
                        guard let url = note.userInfo?["url"] as? URL else { return }
                        tabManager.openTab(
                            url: url,
                            historyManager: historyManager,
                            downloadManager: downloadManager,
                            focusAfterOpening: true,
                            isPrivate: false
                        )
                        window?.makeKeyAndOrderFront(nil)
                    }
                }

                NotificationCenter.default
                    .addObserver(forName: .spacePrivacySettingsChanged, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard let containerId = note.userInfo?["containerId"] as? UUID else { return }
                            tabManager.refreshPrivacySettings(for: containerId)
                        }
                    }

                // Clear cache and reload
                NotificationCenter.default
                    .addObserver(forName: .clearCacheAndReload, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }
                            if let activeTab = tabManager.activeTab {
                                let host = activeTab.url.host ?? ""
                                let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                                PrivacyService
                                    .clearCacheForHost(
                                        for: domain,
                                        container: activeTab.container
                                    ) { [weak toastManager] in
                                        DispatchQueue.main.async {
                                            activeTab.reload()
                                            toastManager?.show("Cache cleared for \(domain)", icon: .system("trash"))
                                        }
                                    }
                            }
                        }
                    }

                // Clear cookies and reload
                NotificationCenter.default
                    .addObserver(forName: .clearCookiesAndReload, object: nil, queue: .main) { note in
                        Task { @MainActor in
                            guard note.object as? NSWindow === window ?? NSApp.keyWindow else { return }

                            if let activeTab = tabManager.activeTab {
                                let host = activeTab.url.host ?? ""
                                let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                                PrivacyService
                                    .clearCookiesForHost(
                                        for: host,
                                        container: activeTab.container
                                    ) { [weak toastManager] in
                                        DispatchQueue.main.async {
                                            activeTab.reload()
                                            toastManager?.show("Cookies cleared for \(domain)", icon: .system("trash"))
                                        }
                                    }
                            }
                        }
                    }
            }
    }
}
