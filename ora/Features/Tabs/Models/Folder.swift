import Foundation
import SwiftData

// MARK: - Folder

@Model
class Folder: ObservableObject, Identifiable {
    var id: UUID
    var name: String
    var isOpened: Bool
    var createdAt: Date = Date()

    @Relationship(inverse: \TabContainer.folders) var container: TabContainer
    /// Tabs filed into this folder. Deleting the folder releases them back to the list.
    @Relationship(deleteRule: .nullify) var tabs: [Tab] = []

    init(
        id: UUID = UUID(),
        name: String,
        isOpened: Bool = true,
        container: TabContainer
    ) {
        self.id = id
        self.name = name
        self.isOpened = isOpened
        self.container = container
    }
}
