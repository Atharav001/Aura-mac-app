//
//  PomodoroTabView.swift
//  Aura
//
//  Interactive Focus / Pomodoro controls inside the *open* Dynamic Island.
//  The closed notch only shows a read-only timer | Focus/Break status meter.
//

import AuraShared
import SwiftUI

struct PomodoroTabView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @State private var controller = PomodoroController.shared
    @State private var editText = ""
    @FocusState private var isEditingFocused: Bool

    private var phaseColor: Color {
        switch controller.phase {
        case .focus: return Color(red: 0.45, green: 0.65, blue: 1.0)
        case .shortBreak: return Color(red: 0.35, green: 0.85, blue: 0.55)
        case .longBreak: return Color(red: 0.35, green: 0.80, blue: 0.90)
        }
    }

    private var phaseShortLabel: String {
        switch controller.phase {
        case .focus: return "Focus"
        case .shortBreak: return "Break"
        case .longBreak: return "Long Break"
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            leftColumn
            Divider()
                .background(Color.white.opacity(0.12))
                .frame(height: 110)
            rightColumn
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            // Keep closed-notch status wings in sync while the Focus tab is used.
            coordinator.pomodoroLiveActivityEnabled = true
        }
    }

    private var leftColumn: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: controller.progress)
                    .stroke(
                        AngularGradient(
                            colors: [phaseColor.opacity(0.35), phaseColor],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.3), value: controller.progress)

                VStack(spacing: 2) {
                    if controller.isEditingDuration {
                        TextField("", text: $editText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .frame(width: 72)
                            .focused($isEditingFocused)
                            .onSubmit { commitEdit() }
                            .onAppear {
                                editText = "\(controller.editableMinutes)"
                                isEditingFocused = true
                            }
                        Text("min · Enter")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    } else {
                        Text(controller.formattedTime)
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .animation(.linear(duration: 0.12), value: Int(controller.timeRemaining))
                            .onTapGesture {
                                controller.isEditingDuration = true
                                editText = "\(max(1, Int(controller.timeRemaining / 60)))"
                            }
                            .help("Click to edit minutes, press Enter to save")

                        Text(phaseShortLabel)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(phaseColor)
                    }
                }
            }
            .frame(width: 96, height: 96)
        }
        .frame(maxWidth: .infinity)
    }

    private var rightColumn: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                phaseChip("Focus", phase: .focus)
                phaseChip("Break", phase: .shortBreak)
                phaseChip("Long", phase: .longBreak)
            }

            HStack(spacing: 10) {
                if controller.state == .idle || controller.state == .finished {
                    controlButton(icon: "play.fill") {
                        controller.start()
                        coordinator.pomodoroLiveActivityEnabled = true
                    }
                } else {
                    controlButton(icon: controller.state == .running ? "pause.fill" : "play.fill") {
                        controller.togglePause()
                    }
                    controlButton(icon: "arrow.counterclockwise", muted: true) {
                        controller.reset()
                    }
                }

                controlButton(icon: "macwindow", muted: true) {
                    PanelManager.shared.restorePomodoroFromNotch()
                }
                .help("Open floating Pomodoro widget")
            }

            if controller.cycleCount > 0 {
                Text("Cycle \(controller.cycleCount)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func phaseChip(_ title: String, phase: PomodoroSnapshot.Phase) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                controller.switchToPhase(phase)
            }
        } label: {
            Text(title)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(controller.phase == phase ? .white : .white.opacity(0.45))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            controller.phase == phase
                                ? phaseColor.opacity(0.28)
                                : Color.white.opacity(0.06)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func controlButton(icon: String, muted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(muted ? .white.opacity(0.5) : .white)
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(muted ? Color.white.opacity(0.06) : phaseColor.opacity(0.22))
                )
        }
        .buttonStyle(.plain)
    }

    private func commitEdit() {
        let minutes = Int(editText.trimmingCharacters(in: .whitespaces)) ?? controller.editableMinutes
        controller.applyEditedMinutes(minutes)
    }
}
