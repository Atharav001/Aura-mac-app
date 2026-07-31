import Foundation
import AuraShared

/// Compatibility façade over `PomodoroController` for older call sites / docs.
typealias PomodoroViewModel = PomodoroController

extension PomodoroController {
    typealias State = PomodoroSnapshot.State
    typealias Phase = PomodoroSnapshot.Phase
}

extension Notification.Name {
    static let pomodoroComplete = Notification.Name("com.aura.pomodoroComplete")
}
