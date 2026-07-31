import WidgetKit
import SwiftUI
import AppIntents
import AuraShared

struct PomodoroDesktopEntry: TimelineEntry {
    let date: Date
    let snapshot: PomodoroSnapshot
}

struct PomodoroDesktopProvider: TimelineProvider {
    func placeholder(in context: Context) -> PomodoroDesktopEntry {
        PomodoroDesktopEntry(date: Date(), snapshot: PomodoroSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (PomodoroDesktopEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PomodoroDesktopEntry>) -> Void) {
        SharedDataStore.shared.reloadFromDisk()
        let snap = SharedDataStore.shared.pomodoro
        var entries: [PomodoroDesktopEntry] = []
        let now = Date()

        if snap.state == .running, let end = snap.endDate, end > now {
            // Emit entries so the countdown updates on the desktop.
            let steps = min(40, Int(end.timeIntervalSince(now) / 15) + 1)
            for i in 0...steps {
                let date = now.addingTimeInterval(TimeInterval(i * 15))
                guard date <= end.addingTimeInterval(1) else { break }
                var copy = snap
                copy.timeRemaining = max(0, end.timeIntervalSince(date))
                entries.append(PomodoroDesktopEntry(date: date, snapshot: copy))
            }
            entries.append(PomodoroDesktopEntry(
                date: end,
                snapshot: {
                    var finished = snap
                    finished.state = .finished
                    finished.timeRemaining = 0
                    finished.endDate = nil
                    return finished
                }()
            ))
            completion(Timeline(entries: entries, policy: .after(end.addingTimeInterval(1))))
        } else {
            completion(Timeline(entries: [PomodoroDesktopEntry(date: now, snapshot: snap)], policy: .after(now.addingTimeInterval(120))))
        }
    }

    private func makeEntry() -> PomodoroDesktopEntry {
        SharedDataStore.shared.reloadFromDisk()
        return PomodoroDesktopEntry(date: Date(), snapshot: SharedDataStore.shared.pomodoro)
    }
}

struct PomodoroDesktopWidget: Widget {
    let kind = AuraConstants.pomodoroWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PomodoroDesktopProvider()) { entry in
            PomodoroDesktopWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        Color.black.opacity(0.22)
                        LinearGradient(
                            colors: [
                                phaseColor(entry.snapshot.phase).opacity(0.28),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
        }
        .configurationDisplayName("Aura Pomodoro")
        .description("Glass focus timer with start/pause, reset, phase switch, and duration presets — synced with Aura.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct PomodoroDesktopWidgetView: View {
    let entry: PomodoroDesktopEntry
    @Environment(\.widgetFamily) private var family

    private var snap: PomodoroSnapshot { entry.snapshot }

    var body: some View {
        VStack(spacing: family == .systemSmall ? 8 : 12) {
            HStack {
                Text(snap.phase.rawValue)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                if snap.cycleCount > 0 {
                    Text("Cycle \(snap.cycleCount)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.08), lineWidth: family == .systemSmall ? 5 : 7)
                Circle()
                    .trim(from: 0, to: snap.progress)
                    .stroke(
                        AngularGradient(
                            colors: [
                                phaseColor(snap.phase).opacity(0.4),
                                phaseColor(snap.phase),
                                Color(red: 0.3, green: 0.85, blue: 0.9).opacity(0.6)
                            ],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: family == .systemSmall ? 5 : 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 2) {
                    Text(snap.formattedTime)
                        .font(.system(size: family == .systemSmall ? 22 : 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Text(stateLabel)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(width: ringSize, height: ringSize)

            HStack(spacing: 10) {
                Button(intent: TogglePomodoroIntent()) {
                    Label(
                        snap.state == .running ? "Pause" : "Start",
                        systemImage: snap.state == .running ? "pause.fill" : "play.fill"
                    )
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Button(intent: ResetPomodoroIntent()) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(7)
                        .background(Circle().fill(.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            if family != .systemSmall {
                HStack(spacing: 6) {
                    phaseChip(.focus, title: "Focus")
                    phaseChip(.shortBreak, title: "Short")
                    phaseChip(.longBreak, title: "Long")
                }

                HStack(spacing: 6) {
                    ForEach([15, 25, 45, 50], id: \.self) { minutes in
                        Button(intent: SetPomodoroMinutesIntent(minutes: minutes)) {
                            Text("\(minutes)m")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(currentMinutes == minutes ? .white : .white.opacity(0.45))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(
                                        currentMinutes == minutes
                                        ? phaseColor(snap.phase).opacity(0.3)
                                        : .white.opacity(0.06)
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
    }

    private var ringSize: CGFloat {
        family == .systemSmall ? 86 : 120
    }

    private var currentMinutes: Int {
        Int(round(snap.totalTime / 60))
    }

    private var stateLabel: String {
        switch snap.state {
        case .idle: return "Ready"
        case .running: return "Running"
        case .paused: return "Paused"
        case .finished: return "Complete"
        }
    }

    private func phaseChip(_ phase: PomodoroSnapshot.Phase, title: String) -> some View {
        Button(intent: SwitchPomodoroPhaseIntent(phase: phase)) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(snap.phase == phase ? .white : .white.opacity(0.4))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(snap.phase == phase ? phaseColor(phase).opacity(0.3) : .white.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }
}

private func phaseColor(_ phase: PomodoroSnapshot.Phase) -> Color {
    switch phase {
    case .focus: return Color(red: 0.35, green: 0.55, blue: 1.0)
    case .shortBreak: return Color(red: 0.25, green: 0.82, blue: 0.55)
    case .longBreak: return Color(red: 0.25, green: 0.78, blue: 0.9)
    }
}
