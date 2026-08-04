import Foundation
import Observation
import AuraShared

@Observable
@MainActor
final class TodoViewModel {
    var lists: [TodoList] = []
    var newItemTitle = ""
    /// Per-column draft text so each list has its own add field.
    var columnDrafts: [UUID: String] = [:]
    var newListName = ""
    var completedItemID: UUID?
    var activeComposeListID: UUID?
    var isCreatingList = false
    var editingItemID: UUID?
    var editingItemTitle = ""
    var editingListID: UUID?
    var editingListName = ""

    private var darwinObserver: NSObjectProtocol?

    init() {
        reload()
        darwinObserver = DarwinNotify.observe(AuraConstants.darwinNotifyName) { [weak self] in
            Task { @MainActor in
                self?.reload(fromDisk: true)
            }
        }
        NotificationCenter.default.addObserver(
            forName: AuraConstants.NotificationName.todoDataDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reload(fromDisk: false)
            }
        }
    }

    var visibleLists: [TodoList] {
        let pinned = lists.filter(\.isPinnedVisible)
        return pinned.isEmpty ? Array(lists.prefix(1)) : pinned
    }

    func reload(fromDisk: Bool = false) {
        if fromDisk {
            SharedDataStore.shared.reloadFromDisk()
        }
        lists = SharedDataStore.shared.lists
        if activeComposeListID == nil {
            activeComposeListID = visibleLists.first?.id ?? lists.first?.id
        }
    }

    func addItem(to listID: UUID? = nil) {
        let target = listID ?? activeComposeListID ?? visibleLists.first?.id
        let title: String
        if let target, let draft = columnDrafts[target], !draft.isEmpty {
            title = draft
            columnDrafts[target] = ""
        } else {
            title = newItemTitle
            newItemTitle = ""
        }
        SharedDataStore.shared.addItem(title: title, toListID: target)
        reload()
    }

    func draftBindingValue(for listID: UUID) -> String {
        columnDrafts[listID] ?? ""
    }

    func setDraft(_ text: String, for listID: UUID) {
        columnDrafts[listID] = text
    }

    func beginRenameList(_ list: TodoList) {
        editingListID = list.id
        editingListName = list.name
    }

    func commitRenameList() {
        guard let id = editingListID else { return }
        SharedDataStore.shared.renameList(id: id, name: editingListName)
        editingListID = nil
        editingListName = ""
        reload()
    }

    func cancelRenameList() {
        editingListID = nil
        editingListName = ""
    }

    func toggleItem(_ item: TodoItem) {
        SharedDataStore.shared.toggleItem(id: item.id)
        if !item.isCompleted {
            completedItemID = item.id
        } else if completedItemID == item.id {
            completedItemID = nil
        }
        reload()
    }

    func deleteItem(_ item: TodoItem) {
        SharedDataStore.shared.deleteItem(id: item.id)
        if completedItemID == item.id { completedItemID = nil }
        // Refresh from the in-memory store immediately (already mutated + saved).
        reload(fromDisk: false)
    }

    func toggleStar(_ item: TodoItem) {
        SharedDataStore.shared.toggleStarItem(id: item.id)
        reload()
    }

    func beginEdit(_ item: TodoItem) {
        editingItemID = item.id
        editingItemTitle = item.title
    }

    func commitEdit() {
        guard let id = editingItemID else { return }
        SharedDataStore.shared.renameItem(id: id, title: editingItemTitle)
        editingItemID = nil
        editingItemTitle = ""
        reload()
    }

    func cancelEdit() {
        editingItemID = nil
        editingItemTitle = ""
    }

    func createList() {
        let id = SharedDataStore.shared.addList(name: newListName)
        newListName = ""
        isCreatingList = false
        activeComposeListID = id
        reload()
    }

    func deleteList(_ list: TodoList) {
        SharedDataStore.shared.deleteList(id: list.id)
        if activeComposeListID == list.id {
            activeComposeListID = nil
        }
        reload()
    }

    func renameList(_ list: TodoList, to name: String) {
        SharedDataStore.shared.renameList(id: list.id, name: name)
        reload()
    }

    func toggleListVisibility(_ list: TodoList) {
        SharedDataStore.shared.setListVisible(id: list.id, visible: !list.isPinnedVisible)
        reload()
    }

    func clearConfetti() {
        completedItemID = nil
    }
}
