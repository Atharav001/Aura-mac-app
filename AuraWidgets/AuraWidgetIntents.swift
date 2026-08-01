import AppIntents
import Foundation
import WidgetKit
import AppKit
import AuraShared

// MARK: - Open Aura compose helper

@MainActor
private func openAuraCompose(_ request: QuickComposeBridge.Request) {
    QuickComposeBridge.writePending(request)
    let url = QuickComposeBridge.url(
        action: request.action,
        listID: request.listID,
        taskID: request.taskID,
        placeholder: request.placeholder,
        seed: request.seedText
    )
    // openAppWhenRun activates Aura; also push the URL so the panel opens immediately.
    NSWorkspace.shared.open(url)
}

// MARK: - Quick Compose

struct PresentQuickComposeIntent: AppIntent {
    static var title: LocalizedStringResource = "Type in Aura"
    static var description = IntentDescription("Open Aura’s typing panel so you can add or rename from a desktop widget.")
    static var openAppWhenRun = true
    static var isDiscoverable = false

    @Parameter(title: "Action")
    var actionRaw: String

    @Parameter(title: "List ID")
    var listID: String?

    @Parameter(title: "Task ID")
    var taskID: String?

    @Parameter(title: "Placeholder")
    var placeholder: String

    @Parameter(title: "Seed")
    var seed: String

    init() {
        actionRaw = QuickComposeBridge.Action.addTask.rawValue
        listID = nil
        taskID = nil
        placeholder = "Type a new task…"
        seed = ""
    }

    init(
        action: QuickComposeBridge.Action,
        listID: UUID? = nil,
        taskID: UUID? = nil,
        placeholder: String,
        seed: String = ""
    ) {
        self.actionRaw = action.rawValue
        self.listID = listID?.uuidString
        self.taskID = taskID?.uuidString
        self.placeholder = placeholder
        self.seed = seed
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let request = QuickComposeBridge.Request(
            action: QuickComposeBridge.Action(rawValue: actionRaw) ?? .addTask,
            listID: listID.flatMap(UUID.init(uuidString:)),
            taskID: taskID.flatMap(UUID.init(uuidString:)),
            placeholder: placeholder.isEmpty ? "Type here…" : placeholder,
            seedText: seed
        )
        openAuraCompose(request)
        return .result()
    }
}

// MARK: - To-Do

struct ToggleTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Aura Task"
    static var description = IntentDescription("Mark an Aura to-do complete or incomplete.")
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "Task ID")
    var taskID: String

    init() { taskID = "" }
    init(taskID: UUID) { self.taskID = taskID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        SharedDataStore.shared.toggleItem(id: id)
        reloadWidgets()
        return .result()
    }
}

struct AddTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Aura Task"
    static var description = IntentDescription("Type a new task into an Aura list.")
    static var openAppWhenRun = true
    static var isDiscoverable = true

    @Parameter(title: "Task", requestValueDialog: "Type a new task:")
    var title: String

    @Parameter(title: "List ID")
    var listID: String?

    @Parameter(title: "List Name")
    var listName: String

    init() {
        title = ""
        listID = nil
        listName = "List"
    }

    init(listID: UUID?, listName: String) {
        self.title = ""
        self.listID = listID?.uuidString
        self.listName = listName
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title) to \(\.$listName)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let target = listID.flatMap(UUID.init(uuidString:))
        openAuraCompose(
            QuickComposeBridge.Request(
                action: .addTask,
                listID: target,
                placeholder: "Add to \(listName)…"
            )
        )
        return .result()
    }
}

struct RenameTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Rename Aura Task"
    static var openAppWhenRun = true
    static var isDiscoverable = true

    @Parameter(title: "Task ID")
    var taskID: String

    @Parameter(title: "Current title")
    var currentTitle: String

    init() {
        taskID = ""
        currentTitle = ""
    }

    init(taskID: UUID, currentTitle: String) {
        self.taskID = taskID.uuidString
        self.currentTitle = currentTitle
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        openAuraCompose(
            QuickComposeBridge.Request(
                action: .renameTask,
                taskID: UUID(uuidString: taskID),
                placeholder: "Rename task",
                seedText: currentTitle
            )
        )
        return .result()
    }
}

struct DeleteTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Delete Aura Task"
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "Task ID")
    var taskID: String

    init() { taskID = "" }
    init(taskID: UUID) { self.taskID = taskID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        SharedDataStore.shared.deleteItem(id: id)
        reloadWidgets()
        return .result()
    }
}

struct ClearCompletedTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Clear Completed Aura Tasks"
    static var openAppWhenRun = false

    @Parameter(title: "List ID")
    var listID: String

    init() { listID = "" }
    init(listID: UUID) { self.listID = listID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: listID) else { return .result() }
        SharedDataStore.shared.updateLists { lists in
            guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
            lists[index].items.removeAll { $0.isCompleted }
        }
        reloadWidgets()
        return .result()
    }
}

struct RenameTodoListIntent: AppIntent {
    static var title: LocalizedStringResource = "Rename Aura List"
    static var openAppWhenRun = true

    @Parameter(title: "List ID")
    var listID: String

    @Parameter(title: "Current name")
    var currentName: String

    init() {
        listID = ""
        currentName = ""
    }

    init(listID: UUID, currentName: String) {
        self.listID = listID.uuidString
        self.currentName = currentName
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        openAuraCompose(
            QuickComposeBridge.Request(
                action: .renameList,
                listID: UUID(uuidString: listID),
                placeholder: "Rename list",
                seedText: currentName
            )
        )
        return .result()
    }
}

struct CreateTodoListIntent: AppIntent {
    static var title: LocalizedStringResource = "Create Aura List"
    static var openAppWhenRun = true
    static var isDiscoverable = true

    @Parameter(title: "List name", requestValueDialog: "Name for the new list?")
    var name: String

    init() { name = "" }
    init(name: String) { self.name = name }

    @MainActor
    func perform() async throws -> some IntentResult {
        openAuraCompose(
            QuickComposeBridge.Request(
                action: .createList,
                placeholder: "Name your new list",
                seedText: name
            )
        )
        return .result()
    }
}

struct ToggleListVisibilityIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Aura List Visibility"
    static var openAppWhenRun = false

    @Parameter(title: "List ID")
    var listID: String

    init() { listID = "" }
    init(listID: UUID) { self.listID = listID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: listID) else { return .result() }
        let lists = SharedDataStore.shared.lists
        guard let list = lists.first(where: { $0.id == id }) else { return .result() }
        SharedDataStore.shared.setListVisible(id: id, visible: !list.isPinnedVisible)
        reloadWidgets()
        return .result()
    }
}

// MARK: - Pomodoro

struct TogglePomodoroIntent: AppIntent {
    static var title: LocalizedStringResource = "Start or Pause Aura Pomodoro"
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SharedDataStore.shared.updatePomodoro { snap in
            switch snap.state {
            case .running:
                snap.state = .paused
                snap.timeRemaining = snap.displayRemaining
                snap.endDate = nil
            case .paused, .finished:
                snap.state = .running
                snap.endDate = Date().addingTimeInterval(max(1, snap.timeRemaining))
            case .idle:
                let dur = snap.duration(for: snap.phase)
                snap.totalTime = dur
                snap.timeRemaining = dur
                snap.state = .running
                snap.endDate = Date().addingTimeInterval(dur)
            }
        }
        reloadWidgets()
        return .result()
    }
}

struct ResetPomodoroIntent: AppIntent {
    static var title: LocalizedStringResource = "Reset Aura Pomodoro"
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        SharedDataStore.shared.updatePomodoro { snap in
            snap.state = .idle
            snap.phase = .focus
            snap.cycleCount = 0
            snap.endDate = nil
            let dur = snap.duration(for: .focus)
            snap.totalTime = dur
            snap.timeRemaining = dur
        }
        reloadWidgets()
        return .result()
    }
}

struct SetPomodoroMinutesIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Aura Pomodoro Minutes"
    static var openAppWhenRun = false

    @Parameter(title: "Minutes")
    var minutes: Int

    init() { minutes = 25 }
    init(minutes: Int) { self.minutes = minutes }

    @MainActor
    func perform() async throws -> some IntentResult {
        let clamped = max(1, min(180, minutes))
        SharedDataStore.shared.updatePomodoro { snap in
            switch snap.phase {
            case .focus: snap.focusMinutes = clamped
            case .shortBreak: snap.shortBreakMinutes = clamped
            case .longBreak: snap.longBreakMinutes = clamped
            }
            let dur = TimeInterval(clamped * 60)
            snap.totalTime = dur
            if snap.state == .running {
                snap.timeRemaining = min(snap.displayRemaining, dur)
                snap.endDate = Date().addingTimeInterval(snap.timeRemaining)
            } else {
                snap.timeRemaining = dur
                snap.endDate = nil
            }
        }
        reloadWidgets()
        return .result()
    }
}

struct SetCustomPomodoroMinutesIntent: AppIntent {
    static var title: LocalizedStringResource = "Custom Aura Pomodoro Minutes"
    static var openAppWhenRun = true

    @Parameter(title: "Minutes", requestValueDialog: "Focus / break length in minutes:")
    var minutes: Int

    init() { minutes = 25 }

    @MainActor
    func perform() async throws -> some IntentResult {
        openAuraCompose(
            QuickComposeBridge.Request(
                action: .customPomodoroMinutes,
                placeholder: "Minutes (1–180)",
                seedText: "\(SharedDataStore.shared.pomodoro.focusMinutes)"
            )
        )
        return .result()
    }
}

struct SwitchPomodoroPhaseIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch Aura Pomodoro Phase"
    static var openAppWhenRun = false

    @Parameter(title: "Phase")
    var phaseRaw: String

    init() { phaseRaw = PomodoroSnapshot.Phase.focus.rawValue }
    init(phase: PomodoroSnapshot.Phase) { phaseRaw = phase.rawValue }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let phase = PomodoroSnapshot.Phase(rawValue: phaseRaw) else { return .result() }
        SharedDataStore.shared.updatePomodoro { snap in
            snap.phase = phase
            snap.state = .idle
            snap.endDate = nil
            let dur = snap.duration(for: phase)
            snap.totalTime = dur
            snap.timeRemaining = dur
        }
        reloadWidgets()
        return .result()
    }
}

// MARK: - Helpers

@MainActor
private func reloadWidgets() {
    WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
    WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.pomodoroWidgetKind)
}
