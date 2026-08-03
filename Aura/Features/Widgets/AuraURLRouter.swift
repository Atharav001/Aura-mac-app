import Foundation
import AppKit
import AuraShared
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
enum AuraURLRouter {
    static func handle(_ url: URL) {
        guard url.scheme == WidgetDeepLink.urlScheme || url.scheme == QuickComposeBridge.urlScheme else {
            return
        }

        NSApp.activate(ignoringOtherApps: true)

        switch url.host {
        case WidgetDeepLink.Host.compose.rawValue:
            QuickComposePanel.handle(url: url)
        case WidgetDeepLink.Host.action.rawValue:
            performSilentAction(url)
        case WidgetDeepLink.Host.panel.rawValue:
            openTodoPanel(url)
        default:
            if QuickComposeBridge.request(from: url) != nil {
                QuickComposePanel.handle(url: url)
            } else {
                openTodoPanel(url)
            }
        }
    }

    static func openTodoEditor(focusListID: UUID? = nil) {
        // Keep menu-bar (.accessory) policy — switching to .regular broke button clicks.
        NSApp.activate(ignoringOtherApps: true)
        PanelManager.shared.spawnTodoWidget()
        if let focusListID {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                NotificationCenter.default.post(
                    name: .auraFocusTodoList,
                    object: nil,
                    userInfo: ["listID": focusListID]
                )
            }
        }
    }

    static func openQuickCompose(forListID listID: UUID?, listName: String) {
        NSApp.activate(ignoringOtherApps: true)
        QuickComposePanel.present(
            QuickComposeBridge.Request(
                action: .addTask,
                listID: listID,
                placeholder: "Add to \(listName)…"
            )
        )
    }

    private static func performSilentAction(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        guard let opRaw = value("op"),
              let op = WidgetDeepLink.SilentOp(rawValue: opRaw)
        else { return }

        switch op {
        case .toggleTask:
            if let id = value("taskID").flatMap(UUID.init(uuidString:)) {
                SharedDataStore.shared.toggleItem(id: id)
            }
        case .deleteTask:
            if let id = value("taskID").flatMap(UUID.init(uuidString:)) {
                SharedDataStore.shared.deleteItem(id: id)
            }
        case .clearCompleted:
            if let id = value("listID").flatMap(UUID.init(uuidString:)) {
                SharedDataStore.shared.updateLists { lists in
                    guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
                    lists[index].items.removeAll { $0.isCompleted }
                }
            }
        }
        reloadWidgets()
    }

    private static func openTodoPanel(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let listID = items.first(where: { $0.name == "listID" })?.value.flatMap(UUID.init(uuidString:))
        openTodoEditor(focusListID: listID)
    }

    private static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.pomodoroWidgetKind)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

extension Notification.Name {
    static let auraFocusTodoList = Notification.Name("com.aura.focusTodoList")
}
