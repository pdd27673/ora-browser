import Foundation

extension Notification.Name {
    static let toggleSidebar = Notification.Name("ToggleSidebar")
    static let toggleSidebarPosition = Notification.Name("ToggleSidebarPosition")
    static let copyAddressURL = Notification.Name("CopyAddressURL")

    static let showLauncher = Notification.Name("ShowLauncher")
    static let closeActiveTab = Notification.Name("CloseActiveTab")
    static let restoreLastTab = Notification.Name("RestoreLastTab")
    static let findInPage = Notification.Name("FindInPage")
    static let toggleFullURL = Notification.Name("ToggleFullURL")
    static let reloadPage = Notification.Name("ReloadPage")
    static let goBack = Notification.Name("GoBack")
    static let goForward = Notification.Name("GoForward")
    static let togglePinTab = Notification.Name("TogglePinTab")
    static let nextTab = Notification.Name("NextTab")
    static let previousTab = Notification.Name("PreviousTab")
    static let toggleToolbar = Notification.Name("ToggleToolbar")
    static let selectTabAtIndex = Notification.Name("SelectTabAtIndex") // userInfo: ["index": Int]
    static let selectNextTabInOrder = Notification.Name("SelectNextTabInOrder")
    static let selectPreviousTabInOrder = Notification.Name("SelectPreviousTabInOrder")
    static let moveTabUp = Notification.Name("MoveTabUp")
    static let moveTabDown = Notification.Name("MoveTabDown")
    static let archiveUnpinnedTabs = Notification.Name("ArchiveUnpinnedTabs")

    /// Spaces
    static let selectContainerAtIndex = Notification.Name("SelectContainerAtIndex") // userInfo: ["index": Int]

    /// Page zoom
    static let zoomIn = Notification.Name("ZoomIn")
    static let zoomOut = Notification.Name("ZoomOut")
    static let zoomReset = Notification.Name("ZoomReset")

    /// Find in page
    static let findNextMatch = Notification.Name("FindNextMatch")
    static let findPreviousMatch = Notification.Name("FindPreviousMatch")

    /// Split view
    static let addSplitPane = Notification.Name("AddSplitPane")
    static let closeSplitPane = Notification.Name("CloseSplitPane")
    static let focusSplitPaneAtIndex = Notification.Name("FocusSplitPaneAtIndex") // userInfo: ["index": Int]

    /// Misc chrome
    static let stopLoading = Notification.Name("StopLoading")
    static let toggleDownloads = Notification.Name("ToggleDownloads")
    static let toggleFullscreen = Notification.Name("ToggleFullscreen")

    // Per-window settings/events
    static let setAppearance = Notification.Name("SetAppearance") // userInfo: ["appearance": String]
    static let checkForUpdates = Notification.Name("CheckForUpdates")

    /// AppDelegate → UI routing
    static let openURL = Notification.Name("OpenURL") // userInfo: ["url": URL]
    /// Little Arc → main window promotion. Handled by non-private browser windows.
    static let openURLFromPeek = Notification.Name("OpenURLFromPeek") // userInfo: ["url": URL]

    // Cache and cookies
    static let clearCacheAndReload = Notification.Name("ClearCacheAndReload")
    static let clearCookiesAndReload = Notification.Name("ClearCookiesAndReload")
    static let spacePrivacySettingsChanged = Notification.Name("SpacePrivacySettingsChanged")

    /// App lifecycle
    static let quitRequested = Notification.Name("QuitRequested")
}
