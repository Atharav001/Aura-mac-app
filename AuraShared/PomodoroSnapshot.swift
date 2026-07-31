import Foundation

public struct PomodoroSnapshot: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable {
        case idle, running, paused, finished
    }

    public enum Phase: String, Codable, CaseIterable, Sendable {
        case focus = "Focus"
        case shortBreak = "Short Break"
        case longBreak = "Long Break"
    }

    public var state: State
    public var phase: Phase
    public var cycleCount: Int
    public var totalTime: TimeInterval
    public var timeRemaining: TimeInterval
    /// Wall-clock end when running — widgets can count down without the app.
    public var endDate: Date?
    public var autoContinue: Bool
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var cyclesBeforeLongBreak: Int
    public var updatedAt: Date

    public init(
        state: State = .idle,
        phase: Phase = .focus,
        cycleCount: Int = 0,
        totalTime: TimeInterval = 25 * 60,
        timeRemaining: TimeInterval = 25 * 60,
        endDate: Date? = nil,
        autoContinue: Bool = true,
        focusMinutes: Int = 25,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        cyclesBeforeLongBreak: Int = 4,
        updatedAt: Date = Date()
    ) {
        self.state = state
        self.phase = phase
        self.cycleCount = cycleCount
        self.totalTime = totalTime
        self.timeRemaining = timeRemaining
        self.endDate = endDate
        self.autoContinue = autoContinue
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.cyclesBeforeLongBreak = cyclesBeforeLongBreak
        self.updatedAt = updatedAt
    }

    public var progress: Double {
        guard totalTime > 0 else { return 0 }
        return max(0, min(1, 1.0 - (displayRemaining / totalTime)))
    }

    public var displayRemaining: TimeInterval {
        if state == .running, let endDate {
            return max(0, endDate.timeIntervalSinceNow)
        }
        return max(0, timeRemaining)
    }

    public var formattedTime: String {
        let remaining = displayRemaining
        let minutes = Int(remaining) / 60
        let seconds = Int(remaining) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    public func duration(for phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: return TimeInterval(focusMinutes * 60)
        case .shortBreak: return TimeInterval(shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(longBreakMinutes * 60)
        }
    }
}
