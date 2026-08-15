//
//  StopwatchLiveActivity.swift
//  Aura
//
//  Compact closed-notch Stopwatch meter:
//  - Left side of camera cutout: Running formatted timer
//  - Right side of camera cutout: 3 action buttons (Flag/Lap, Pause/Play, Reset)
//

import AuraShared
import SwiftUI

struct StopwatchLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @Bindable private var controller = StopwatchViewModel.shared

    private var geo: NotchGeometry { vm.notchGeometry }
    private var barHeight: CGFloat { vm.effectiveClosedNotchHeight }
    private var leftWingWidth: CGFloat { geo.stopwatchLeftWingWidth(barHeight: barHeight) }
    private var rightWingWidth: CGFloat { geo.stopwatchRightWingWidth(barHeight: barHeight) }

    var body: some View {
        HStack(spacing: 0) {
            // Left wing — running timer flush against cutout
            Text(controller.formattedTime)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: leftWingWidth, height: barHeight, alignment: .trailing)
                .padding(.trailing, 3)

            // Camera cutout center chin
            Rectangle()
                .fill(.black)
                .frame(
                    width: geo.cutoutWidth - cornerRadiusInsets.closed.top,
                    height: barHeight
                )

            // Right wing — 3 control buttons (Flag, Pause/Play, Reset) flush against cutout
            HStack(spacing: 4) {
                // 1. Flag button (Lap)
                notchActionButton(
                    icon: "flag.fill",
                    tint: controller.isRunning ? Color(red: 1.0, green: 0.82, blue: 0.3) : Color.white.opacity(0.3),
                    disabled: !controller.isRunning,
                    helpText: "Lap"
                ) {
                    controller.lap()
                }

                // 2. Pause / Play button
                notchActionButton(
                    icon: controller.isRunning ? "pause.fill" : "play.fill",
                    tint: controller.isRunning ? Color(red: 1.0, green: 0.55, blue: 0.25) : Color(red: 0.35, green: 0.88, blue: 0.55),
                    disabled: false,
                    helpText: controller.isRunning ? "Pause" : "Start"
                ) {
                    if controller.isRunning {
                        controller.stop()
                    } else {
                        controller.start()
                    }
                }

                // 3. Reset button
                notchActionButton(
                    icon: "arrow.counterclockwise",
                    tint: Color.white.opacity(0.8),
                    disabled: false,
                    helpText: "Reset"
                ) {
                    controller.reset()
                }
            }
            .frame(width: rightWingWidth, height: barHeight, alignment: .leading)
            .padding(.leading, 3)
        }
        .frame(height: barHeight, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Stopwatch timer \(controller.formattedTime)")
    }

    private func notchActionButton(
        icon: String,
        tint: Color,
        disabled: Bool,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .background(
                    Circle()
                        .fill(Color.white.opacity(disabled ? 0.04 : 0.12))
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(helpText)
    }
}
