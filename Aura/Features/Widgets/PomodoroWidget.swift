import SwiftUI
import AuraShared

struct PomodoroWidget: View {
    @State private var controller = PomodoroController.shared
    @State private var editText = ""
    @FocusState private var isEditingFocused: Bool
    let initialDuration: TimeInterval?
    let autoStart: Bool

    init(initialDuration: TimeInterval? = nil, autoStart: Bool = false) {
        self.initialDuration = initialDuration
        self.autoStart = autoStart
    }

    var body: some View {
        VStack(spacing: 14) {
            phaseIndicator
            timerRing
            controls
            phasePicker
            durationChips

            Toggle(isOn: Binding(
                get: { controller.autoContinue },
                set: { newValue in
                    controller.autoContinue = newValue
                    SharedDataStore.shared.updatePomodoro { $0.autoContinue = newValue }
                }
            )) {
                Text("Auto loop focus ↔ break")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(Color(red: 0.35, green: 0.6, blue: 1.0).opacity(0.85))

            if controller.isAlarmPlaying {
                alarmControls
            } else if controller.state == .idle {
                alarmSelectButton
            }
        }
        .padding(.vertical, 6)
        .onAppear {
            if autoStart, controller.state == .idle {
                if let dur = initialDuration {
                    controller.start(duration: dur)
                } else {
                    controller.start()
                }
            } else if let dur = initialDuration, controller.state == .idle {
                controller.totalTime = dur
                controller.timeRemaining = dur
            }
        }
    }

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.07), lineWidth: 7)

            Circle()
                .trim(from: 0, to: controller.progress)
                .stroke(
                    AngularGradient(
                        colors: [
                            phaseColor(controller.phase).opacity(0.35),
                            phaseColor(controller.phase).opacity(0.95),
                            Color(red: 0.3, green: 0.85, blue: 0.9).opacity(0.55)
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.35), value: controller.progress)
                .shadow(color: phaseColor(controller.phase).opacity(0.25), radius: 8)

            VStack(spacing: 4) {
                if controller.isEditingDuration {
                    TextField("", text: $editText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .frame(width: 100)
                        .focused($isEditingFocused)
                        .onSubmit { commitEdit() }
                        .onAppear {
                            editText = "\(controller.editableMinutes)"
                            isEditingFocused = true
                        }
                    Text("min · Enter to save")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                } else {
                    Text(controller.formattedTime)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .animation(.linear(duration: 0.15), value: controller.timeRemaining)
                        .onTapGesture {
                            controller.isEditingDuration = true
                            editText = "\(max(1, Int(controller.timeRemaining / 60)))"
                        }
                        .help("Click to edit duration")

                    Text(stateLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.42))
                }
            }
        }
        .frame(width: 158, height: 158)
    }

    private var stateLabel: String {
        switch controller.state {
        case .idle: return "Ready"
        case .running: return "Running"
        case .paused: return "Paused"
        case .finished: return "Complete!"
        }
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if controller.state == .idle || controller.state == .finished {
                widgetButton(icon: "play.fill", label: "Start") {
                    controller.start()
                }
            } else {
                widgetButton(
                    icon: controller.state == .running ? "pause.fill" : "play.fill",
                    label: controller.state == .running ? "Pause" : "Resume"
                ) {
                    controller.togglePause()
                }

                widgetButton(icon: "arrow.counterclockwise", label: "Reset", tint: .white.opacity(0.55)) {
                    controller.reset()
                }
            }
        }
    }

    private var durationChips: some View {
        HStack(spacing: 6) {
            ForEach([15, 25, 45, 50], id: \.self) { minutes in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        controller.applyEditedMinutes(minutes)
                    }
                } label: {
                    Text("\(minutes)m")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(controller.editableMinutes == minutes ? .white : .white.opacity(0.45))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(controller.editableMinutes == minutes
                                      ? phaseColor(controller.phase).opacity(0.28)
                                      : .white.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
                .help("Set \(minutes) minute \(controller.phase.rawValue.lowercased())")
            }
        }
    }

    private var phaseIndicator: some View {
        HStack(spacing: 6) {
            ForEach(PomodoroSnapshot.Phase.allCases, id: \.self) { phase in
                Circle()
                    .fill(phaseColor(phase))
                    .frame(width: 7, height: 7)
                    .opacity(controller.phase == phase ? 1 : 0.2)
                    .scaleEffect(controller.phase == phase ? 1.15 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.75), value: controller.phase)
            }
            Text(controller.phase.rawValue)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.leading, 4)
            Spacer()
            if controller.cycleCount > 0 {
                Text("Cycle \(controller.cycleCount)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .padding(.horizontal, 4)
    }

    private var phasePicker: some View {
        HStack(spacing: 8) {
            phaseButton("Focus", phase: .focus)
            phaseButton("Short", phase: .shortBreak)
            phaseButton("Long", phase: .longBreak)
        }
    }

    private func phaseButton(_ label: String, phase: PomodoroSnapshot.Phase) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                controller.switchToPhase(phase)
            }
        } label: {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(controller.phase == phase ? .white : .white.opacity(0.4))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(controller.phase == phase ? phaseColor(phase).opacity(0.28) : .white.opacity(0.04))
                )
        }
        .buttonStyle(.plain)
    }

    private var alarmControls: some View {
        Button { controller.stopAlarm() } label: {
            HStack(spacing: 6) {
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text("Stop Alarm")
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(.red.opacity(0.75))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.red.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
    }

    private var alarmSelectButton: some View {
        Button { controller.selectAlarmSound() } label: {
            HStack(spacing: 6) {
                Image(systemName: controller.alarmURL != nil ? "music.note.list" : "bell")
                    .font(.system(size: 10, weight: .semibold))
                Text(controller.alarmURL?.lastPathComponent ?? "Set Alarm Sound")
                    .font(.system(size: 10, weight: .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .foregroundStyle(controller.alarmURL != nil ? .orange.opacity(0.75) : .white.opacity(0.4))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
    }

    private func commitEdit() {
        let minutes = Int(editText.trimmingCharacters(in: .whitespaces)) ?? controller.editableMinutes
        controller.applyEditedMinutes(minutes)
    }

    private func phaseColor(_ phase: PomodoroSnapshot.Phase) -> Color {
        switch phase {
        case .focus: return Color(red: 0.35, green: 0.55, blue: 1.0)
        case .shortBreak: return Color(red: 0.25, green: 0.82, blue: 0.55)
        case .longBreak: return Color(red: 0.25, green: 0.78, blue: 0.9)
        }
    }

    private func widgetButton(icon: String, label: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(tint)
            .frame(width: 58, height: 46)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(.white.opacity(0.06), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
