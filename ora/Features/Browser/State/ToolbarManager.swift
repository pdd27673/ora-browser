import Foundation
import SwiftUI

class ToolbarManager: ObservableObject {
    // Hidden by default: the address display lives at the top of the sidebar (Arc's
    // layout, via SidebarURLDisplay); ⇧⌘D brings the per-tab toolbar back.
    @AppStorage("ui.toolbar.hidden") var isToolbarHidden: Bool = true
    @AppStorage("ui.toolbar.showfullurl") var showFullURL: Bool = true
}
