import AppIntents
import Foundation
import WidgetKit
import AuraShared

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

/// Tap “Add to Work/Personal” → macOS shows a text field dialog (works inside WidgetKit).
struct AddTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Aura Task"
    static var description = IntentDescription("Type a new task into an Aura list.")
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "Task", requestValueDialog: "Type your task:")
    var title: String

    @Parameter(title: "List ID")
    var listID: String

    @Parameter(title: "List Name")
    var listName: String

    init() {
        title = ""
        listID = ""
        listName = "List"
    }

    init(listID: UUID, listName: String) {
        self.title = ""
        self.listID = listID.uuidString
        self.listName = listName
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Add task to \(\.$listName)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        var text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            text = try await $title.requestValue(IntentDialog("Add to \(listName):"))
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !text.isEmpty else { return .result() }
        guard let target = UUID(uuidString: listID) else { return .result() }
        SharedDataStore.shared.addItem(title: text, toListID: target)
        reloadWidgets()
        return .result()
    }
}

struct RenameTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Rename Aura Task"
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "Task ID")
    var taskID: String

    @Parameter(title: "New title", requestValueDialog: "Rename task to:")
    var newTitle: String

    init() {
        taskID = ""
        newTitle = ""
    }

    init(taskID: UUID, currentTitle: String) {
        self.taskID = taskID.uuidString
        self.newTitle = currentTitle
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        var text = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        text = try await $newTitle.requestValue(IntentDialog("Rename task to:"))
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .result() }
        SharedDataStore.shared.renameItem(id: id, title: text)
        reloadWidgets()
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

struct StarTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Star Aura Task"
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "Task ID")
    var taskID: String

    init() { taskID = "" }
    init(taskID: UUID) { self.taskID = taskID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        SharedDataStore.shared.toggleStarItem(id: id)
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
    static var openAppWhenRun = false

    @Parameter(title: "List ID")
    var listID: String

    @Parameter(title: "List name", requestValueDialog: "Rename list to:")
    var name: String

    init() {
        listID = ""
        name = ""
    }

    init(listID: UUID, currentName: String) {
        self.listID = listID.uuidString
        self.name = currentName
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: listID) else { return .result() }
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        text = try await $name.requestValue(IntentDialog("Rename list to:"))
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .result() }
        SharedDataStore.shared.renameList(id: id, name: text)
        reloadWidgets()
        return .result()
    }
}

struct CreateTodoListIntent: AppIntent {
    static var title: LocalizedStringResource = "Create Aura List"
    static var openAppWhenRun = false
    static var isDiscoverable = true

    @Parameter(title: "List name", requestValueDialog: "Name for the new list:")
    var name: String

    init() { name = "" }

    @MainActor
    func perform() async throws -> some IntentResult {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            text = try await $name.requestValue(IntentDialog("Name for the new list:"))
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !text.isEmpty else { return .result() }
        _ = SharedDataStore.shared.addList(name: text)
        reloadWidgets()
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
    static var openAppWhenRun = false

    @Parameter(title: "Minutes", requestValueDialog: "Minutes (1–180):")
    var minutes: Int

    init() { minutes = 25 }

    @MainActor
    func perform() async throws -> some IntentResult {
        let value = try await $minutes.requestValue(IntentDialog("Minutes (1–180):"))
        let clamped = max(1, min(180, value))
        SharedDataStore.shared.updatePomodoro { snap in
            switch snap.phase {
            case .focus: snap.focusMinutes = clamped
            case .shortBreak: snap.shortBreakMinutes = clamped
            case .longBreak: snap.longBreakMinutes = clamped
            }
            let dur = TimeInterval(clamped * 60)
            snap.totalTime = dur
            snap.timeRemaining = dur
            if snap.state == .running {
                snap.endDate = Date().addingTimeInterval(dur)
            } else {
                snap.endDate = nil
            }
        }
        reloadWidgets()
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
