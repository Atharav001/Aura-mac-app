import Foundation
import Combine
import UserNotifications
import AVFoundation
import AppKit
import UniformTypeIdentifiers
import AuraShared

/// Singleton Pomodoro engine shared by floating overlays and desktop widgets.
@MainActor
@Observable
final class PomodoroController {
    static let shared = PomodoroController()

    var state: PomodoroSnapshot.State = .idle
    var phase: PomodoroSnapshot.Phase = .focus
    var cycleCount: Int = 0
    var timeRemaining: TimeInterval = 25 * 60
    var totalTime: TimeInterval = 25 * 60
    var isAlarmPlaying = false
    var autoContinue = true
    var isEditingDuration = false
    var alarmURL: URL?

    private var alarmPlayer: AVAudioPlayer?
    private var cancellable: AnyCancellable?
    private var startDate: Date?
    private var shouldAutoStartNext = false
    private var suppressPersist = false
    private var darwinObserver: NSObjectProtocol?
    private var isApplyingRemote = false
    private var lastPersistedAt: Date = .distantPast

    var progress: Double {
        guard totalTime > 0 else { return 0 }
        return 1.0 - (timeRemaining / totalTime)
    }

    var formattedTime: String {
        let minutes = Int(timeRemaining) / 60
        let seconds = Int(timeRemaining) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var editableMinutes: Int {
        get { Int(round(totalTime / 60)) }
        set { applyEditedMinutes(newValue) }
    }

    var onComplete: ((PomodoroSnapshot.Phase) -> Void)?

    private init() {
        hydrateFromStore()
        darwinObserver = DarwinNotify.observe(AuraConstants.darwinNotifyName) { [weak self] in
            Task { @MainActor in
                self?.applyRemoteSnapshotIfNeeded()
            }
        }
        NotificationCenter.default.addObserver(
            forName: AuraConstants.NotificationName.pomodoroDataDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.applyRemoteSnapshotIfNeeded()
            }
        }
    }

    func hydrateFromStore() {
        let snap = SharedDataStore.shared.pomodoro
        apply(snapshot: snap, persist: false)
        if state == .running, let end = snap.endDate {
            startDate = Date().addingTimeInterval(-(totalTime - max(0, end.timeIntervalSinceNow)))
            startTimer()
        }
    }

    func applyRemoteSnapshotIfNeeded() {
        guard !isApplyingRemote else { return }
        let snap = SharedDataStore.shared.pomodoro
        // Ignore echoes of our own writes.
        if snap.updatedAt <= lastPersistedAt.addingTimeInterval(0.05) { return }
        isApplyingRemote = true
        defer { isApplyingRemote = false }

        let wasRunning = state == .running
        apply(snapshot: snap, persist: false)
        lastPersistedAt = snap.updatedAt
        if state == .running {
            if let end = snap.endDate {
                timeRemaining = max(0, end.timeIntervalSinceNow)
                startDate = Date().addingTimeInterval(-(totalTime - timeRemaining))
            }
            if !wasRunning || cancellable == nil {
                startTimer()
            }
        } else {
            cancellable?.cancel()
            startDate = nil
        }
    }

    func start(duration: TimeInterval? = nil) {
        let dur = duration ?? durationForCurrentPhase()
        totalTime = dur
        timeRemaining = dur
        state = .running
        shouldAutoStartNext = autoContinue
        startDate = Date()
        startTimer()
        persist()
    }

    func togglePause() {
        if state == .running {
            state = .paused
            cancellable?.cancel()
            startDate = nil
            persist()
        } else if state == .paused || state == .finished {
            state = .running
            startDate = Date().addingTimeInterval(-(totalTime - timeRemaining))
            startTimer()
            persist()
        } else if state == .idle {
            start()
        }
    }

    func reset() {
        cancellable?.cancel()
        stopAlarm()
        state = .idle
        phase = .focus
        cycleCount = 0
        shouldAutoStartNext = false
        timeRemaining = durationForCurrentPhase()
        totalTime = timeRemaining
        startDate = nil
        isEditingDuration = false
        persist()
    }

    func switchToPhase(_ newPhase: PomodoroSnapshot.Phase) {
        cancellable?.cancel()
        stopAlarm()
        phase = newPhase
        let dur = durationForCurrentPhase()
        totalTime = dur
        timeRemaining = dur
        state = .idle
        startDate = nil
        isEditingDuration = false
        persist()
    }

    func applyEditedMinutes(_ minutes: Int) {
        let clamped = max(1, min(180, minutes))
        let dur = TimeInterval(clamped * 60)
        totalTime = dur
        switch phase {
        case .focus:
            SharedDataStore.shared.updatePomodoro { $0.focusMinutes = clamped }
            DataStore.shared.set(key: .pomodoroFocusDuration, value: Double(clamped))
        case .shortBreak:
            SharedDataStore.shared.updatePomodoro { $0.shortBreakMinutes = clamped }
            DataStore.shared.set(key: .pomodoroShortBreakDuration, value: Double(clamped))
        case .longBreak:
            SharedDataStore.shared.updatePomodoro { $0.longBreakMinutes = clamped }
            DataStore.shared.set(key: .pomodoroLongBreakDuration, value: Double(clamped))
        }

        if state == .running {
            timeRemaining = min(timeRemaining, dur)
            startDate = Date().addingTimeInterval(-(totalTime - timeRemaining))
        } else {
            timeRemaining = dur
        }
        isEditingDuration = false
        persist()
    }

    func selectAlarmSound() {
        let panel = NSOpenPanel()
        let aiff = UTType(filenameExtension: "aiff") ?? .audio
        let wav = UTType(filenameExtension: "wav") ?? .audio
        let mp3 = UTType(filenameExtension: "mp3") ?? .audio
        panel.allowedContentTypes = [aiff, wav, mp3]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        alarmURL = panel.url
    }

    func stopAlarm() {
        alarmPlayer?.stop()
        alarmPlayer = nil
        TimerAlertService.shared.stop()
        isAlarmPlaying = false
    }

    // MARK: - Private

    private func durationForCurrentPhase() -> TimeInterval {
        let snap = SharedDataStore.shared.pomodoro
        let focus = DataStore.shared.double(for: .pomodoroFocusDuration, default: Double(snap.focusMinutes))
        let shortB = DataStore.shared.double(for: .pomodoroShortBreakDuration, default: Double(snap.shortBreakMinutes))
        let longB = DataStore.shared.double(for: .pomodoroLongBreakDuration, default: Double(snap.longBreakMinutes))
        switch phase {
        case .focus: return focus * 60
        case .shortBreak: return shortB * 60
        case .longBreak: return longB * 60
        }
    }

    private func startTimer() {
        cancellable?.cancel()
        cancellable = Timer.publish(every: 0.25, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.tick()
            }
    }

    private func tick() {
        guard state == .running else { return }
        if let startDate {
            let elapsed = Date().timeIntervalSince(startDate)
            timeRemaining = max(0, totalTime - elapsed)
        }
        // Lightweight persist while running so widgets stay accurate.
        if Int(timeRemaining) % 5 == 0 {
            persist(light: true)
        }

        if timeRemaining <= 0 {
            cancellable?.cancel()
            state = .finished
            startDate = nil
            let completedPhase = phase
            playAlarm()
            TimerAlertService.shared.announceTimerComplete(
                source: "pomodoro",
                playSound: alarmURL == nil
            )
            onComplete?(completedPhase)
            NotificationCenter.default.post(name: .pomodoroComplete, object: completedPhase.rawValue)
            sendNotification(for: completedPhase)
            advanceCycle(from: completedPhase)
            persist()

            // If in notch form factor, maintain closed compact notch UI
            if BoringViewCoordinator.shared.pomodoroLiveActivityEnabled {
                BoringNotchHost.shared.close()
            }

            if shouldAutoStartNext && autoContinue {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    guard let self, self.autoContinue else { return }
                    self.stopAlarm()
                    self.start()
                }
            }
        }
    }

    private func advanceCycle(from completedPhase: PomodoroSnapshot.Phase) {
        let cyclesBeforeLongBreak = Int(
            DataStore.shared.double(
                for: .pomodoroCyclesBeforeLongBreak,
                default: Double(SharedDataStore.shared.pomodoro.cyclesBeforeLongBreak)
            )
        )
        switch completedPhase {
        case .focus:
            cycleCount += 1
            phase = (cycleCount % max(cyclesBeforeLongBreak, 1) == 0) ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            phase = .focus
        }
        let dur = durationForCurrentPhase()
        totalTime = dur
        timeRemaining = dur
    }

    private func playAlarm() {
        if let url = alarmURL {
            alarmPlayer = try? AVAudioPlayer(contentsOf: url)
            alarmPlayer?.numberOfLoops = 1
            alarmPlayer?.play()
            isAlarmPlaying = true
        } else {
            isAlarmPlaying = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.isAlarmPlaying = false
            }
        }
    }

    private func sendNotification(for completedPhase: PomodoroSnapshot.Phase) {
        let content = UNMutableNotificationContent()
        switch completedPhase {
        case .focus:
            content.title = "Focus Complete"
            content.body = "Time for a break — next phase starts automatically."
        case .shortBreak, .longBreak:
            content.title = "Break Over"
            content.body = "Ready to focus again — next session starts automatically."
        }
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }

    private func apply(snapshot: PomodoroSnapshot, persist: Bool) {
        suppressPersist = !persist
        state = snapshot.state
        phase = snapshot.phase
        cycleCount = snapshot.cycleCount
        totalTime = snapshot.totalTime
        timeRemaining = snapshot.displayRemaining
        autoContinue = snapshot.autoContinue
        suppressPersist = false
    }

    private func snapshot() -> PomodoroSnapshot {
        var snap = SharedDataStore.shared.pomodoro
        snap.state = state
        snap.phase = phase
        snap.cycleCount = cycleCount
        snap.totalTime = totalTime
        snap.timeRemaining = timeRemaining
        snap.endDate = (state == .running) ? Date().addingTimeInterval(timeRemaining) : nil
        snap.autoContinue = autoContinue
        snap.updatedAt = Date()
        return snap
    }

    private func persist(light: Bool = false) {
        guard !suppressPersist, !isApplyingRemote else { return }
        var snap = snapshot()
        if !light {
            snap.focusMinutes = Int(DataStore.shared.double(for: .pomodoroFocusDuration, default: Double(snap.focusMinutes)))
            snap.shortBreakMinutes = Int(DataStore.shared.double(for: .pomodoroShortBreakDuration, default: Double(snap.shortBreakMinutes)))
            snap.longBreakMinutes = Int(DataStore.shared.double(for: .pomodoroLongBreakDuration, default: Double(snap.longBreakMinutes)))
        }
        lastPersistedAt = snap.updatedAt
        SharedDataStore.shared.pomodoro = snap
    }
}
