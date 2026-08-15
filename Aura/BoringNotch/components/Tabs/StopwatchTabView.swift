//
//  StopwatchTabView.swift
//  Aura
//
//  Interactive Stopwatch controls inside the *open* Dynamic Island.
//

import AuraShared
import SwiftUI

struct StopwatchTabView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Bindable private var controller = StopwatchViewModel.shared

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
    }

    private var leftColumn: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.08), lineWidth: 5)

                if case .countdown = controller.mode {
                    Circle()
                        .trim(from: 0, to: controller.progress)
                        .stroke(
                            AngularGradient(
                                colors: [Color.cyan.opacity(0.35), Color.cyan],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.3), value: controller.progress)
                }

                VStack(spacing: 2) {
                    Text(controller.formattedTime)
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .animation(.linear(duration: 0.1), value: controller.elapsed)

                    Text(controller.mode == .stopwatch ? "Stopwatch" : "Timer")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.cyan)
                }
            }
            .frame(width: 96, height: 96)
        }
        .frame(maxWidth: .infinity)
    }

    private var rightColumn: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                // Play / Pause
                controlButton(
                    icon: controller.isRunning ? "pause.fill" : "play.fill",
                    color: controller.isRunning ? Color.orange : Color.green
                ) {
                    if controller.isRunning {
                        controller.stop()
                    } else {
                        controller.start()
                    }
                }

                // Reset
                controlButton(icon: "arrow.counterclockwise", muted: true) {
                    controller.reset()
                }

                // Lap (Flag)
                controlButton(icon: "flag.fill", muted: !controller.isRunning) {
                    controller.lap()
                }
                .disabled(!controller.isRunning)

                // Restore Floating Widget
                controlButton(icon: "macwindow", muted: true) {
                    PanelManager.shared.restoreStopwatchFromNotch()
                }
                .help("Open floating Stopwatch widget")
            }

            if !controller.laps.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Laps (\(controller.laps.count))")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))

                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(controller.laps.enumerated().reversed()), id: \.offset) { index, lap in
                                HStack {
                                    Text("Lap \(index + 1)")
                                        .font(.system(size: 8, weight: .regular))
                                        .foregroundStyle(.white.opacity(0.4))
                                    Spacer()
                                    Text(formatLapTime(lap))
                                        .font(.system(size: 8, weight: .regular, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .frame(maxHeight: 50)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func controlButton(
        icon: String,
        muted: Bool = false,
        color: Color = Color.white.opacity(0.22),
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(muted ? .white.opacity(0.4) : .white)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(muted ? Color.white.opacity(0.06) : color.opacity(0.3))
                )
        }
        .buttonStyle(.plain)
    }

    private func formatLapTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        let centiseconds = Int((time - floor(time)) * 100)
        return String(format: "%02d:%02d.%02d", minutes, seconds, centiseconds)
    }
}
