import Foundation

/// Deep links from WidgetKit → Aura. Prefer Links over App Intents (adhoc widgets often swallow intents).
public enum WidgetDeepLink {
    public static let urlScheme = "aura"

    public enum Host: String {
        case compose
        case action
        case panel
    }

    public enum SilentOp: String {
        case toggleTask
        case deleteTask
        case clearCompleted
    }

    // MARK: - Compose (opens typing UI in Aura)

    public static func addTask(listID: UUID, listName: String) -> URL {
        compose(
            action: .addTask,
            listID: listID,
            placeholder: "Add to \(listName)…"
        )
    }

    public static func renameList(listID: UUID, currentName: String) -> URL {
        compose(
            action: .renameList,
            listID: listID,
            placeholder: "Rename list",
            seed: currentName
        )
    }

    public static func renameTask(taskID: UUID, currentTitle: String) -> URL {
        compose(
            action: .renameTask,
            taskID: taskID,
            placeholder: "Rename task",
            seed: currentTitle
        )
    }

    public static func createList() -> URL {
        compose(action: .createList, placeholder: "Name your new list")
    }

    public static func compose(
        action: QuickComposeBridge.Action,
        listID: UUID? = nil,
        taskID: UUID? = nil,
        placeholder: String,
        seed: String = ""
    ) -> URL {
        QuickComposeBridge.url(
            action: action,
            listID: listID,
            taskID: taskID,
            placeholder: placeholder,
            seed: seed
        )
    }

    // MARK: - Silent mutations (no typing UI)

    public static func toggleTask(_ id: UUID) -> URL {
        actionURL(op: .toggleTask, taskID: id)
    }

    public static func deleteTask(_ id: UUID) -> URL {
        actionURL(op: .deleteTask, taskID: id)
    }

    public static func clearCompleted(listID: UUID) -> URL {
        actionURL(op: .clearCompleted, listID: listID)
    }

    /// Opens the floating To-Do panel with real TextFields (best place to type a lot).
    public static func openTodoPanel(focusListID: UUID? = nil) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = Host.panel.rawValue
        components.path = "/todo"
        if let focusListID {
            components.queryItems = [URLQueryItem(name: "listID", value: focusListID.uuidString)]
        }
        return components.url ?? URL(string: "\(urlScheme)://panel/todo")!
    }

    private static func actionURL(op: SilentOp, listID: UUID? = nil, taskID: UUID? = nil) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = Host.action.rawValue
        var items = [URLQueryItem(name: "op", value: op.rawValue)]
        if let listID {
            items.append(URLQueryItem(name: "listID", value: listID.uuidString))
        }
        if let taskID {
            items.append(URLQueryItem(name: "taskID", value: taskID.uuidString))
        }
        components.queryItems = items
        return components.url ?? URL(string: "\(urlScheme)://action")!
    }
}
