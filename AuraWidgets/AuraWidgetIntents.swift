import AppIntents
import Foundation
import AuraShared

struct ToggleTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Aura Task"
    static var description = IntentDescription("Mark an Aura to-do task complete or incomplete.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task ID")
    var taskID: String

    init() {}
    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        SharedDataStore.shared.toggleItem(id: id)
        return .result()
    }
}

struct AddTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Aura Task"
    static var description = IntentDescription("Add a task to an Aura to-do list.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task", requestValueDialog: "What should Aura add?")
    var title: String

    @Parameter(title: "List ID")
    var listID: String?

    init() {}
    init(listID: UUID?) {
        self.listID = listID?.uuidString
    }

    func perform() async throws -> some IntentResult {
        let target = listID.flatMap(UUID.init(uuidString:))
        SharedDataStore.shared.addItem(title: title, toListID: target)
        return .result()
    }
}

struct DeleteTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Delete Aura Task"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task ID")
    var taskID: String

    init() {}
    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        SharedDataStore.shared.deleteItem(id: id)
        return .result()
    }
}

struct ToggleListVisibilityIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Aura List Visibility"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "List ID")
    var listID: String

    init() {}
    init(listID: UUID) {
        self.listID = listID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: listID) else { return .result() }
        let lists = SharedDataStore.shared.lists
        guard let list = lists.first(where: { $0.id == id }) else { return .result() }
        SharedDataStore.shared.setListVisible(id: id, visible: !list.isPinnedVisible)
        return .result()
    }
}

struct CreateTodoListIntent: AppIntent {
    static var title: LocalizedStringResource = "Create Aura List"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "List name", requestValueDialog: "Name for the new list?")
    var name: String

    init() { name = "" }
    init(name: String) { self.name = name }

    func perform() async throws -> some IntentResult {
        _ = SharedDataStore.shared.addList(name: name)
        return .result()
    }
}

struct TogglePomodoroIntent: AppIntent {
    static var title: LocalizedStringResource = "Start or Pause Aura Pomodoro"
    static var openAppWhenRun: Bool = false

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
        return .result()
    }
}

struct ResetPomodoroIntent: AppIntent {
    static var title: LocalizedStringResource = "Reset Aura Pomodoro"
    static var openAppWhenRun: Bool = false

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
        return .result()
    }
}

struct SetPomodoroMinutesIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Aura Pomodoro Minutes"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Minutes")
    var minutes: Int

    init() { minutes = 25 }
    init(minutes: Int) { self.minutes = minutes }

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
        return .result()
    }
}

struct SwitchPomodoroPhaseIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch Aura Pomodoro Phase"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Phase")
    var phaseRaw: String

    init() { phaseRaw = PomodoroSnapshot.Phase.focus.rawValue }
    init(phase: PomodoroSnapshot.Phase) { phaseRaw = phase.rawValue }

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
        return .result()
    }
}
