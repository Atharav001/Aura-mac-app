//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Compact closed-notch meter — timer immediately left of cutout, Focus/Break immediately right.
//  Matches MusicLiveActivity footprint so we don't cover distant menu-bar icons.
//

import AuraShared
import SwiftUI

struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @Bindable private var controller = PomodoroController.shared

    private var geo: NotchGeometry { vm.notchGeometry }
    private var barHeight: CGFloat { vm.effectiveClosedNotchHeight }
    private var wingWidth: CGFloat { geo.compactWingWidth(barHeight: barHeight) }

    private var phaseLabel: String {
        switch controller.phase {
        case .focus: return "Focus"
        case .shortBreak, .longBreak: return "Break"
        }
    }

    private var phaseColor: Color {
        switch controller.phase {
        case .focus: return Color(red: 0.55, green: 0.78, blue: 1.0)
        case .shortBreak: return Color(red: 0.45, green: 0.92, blue: 0.62)
        case .longBreak: return Color(red: 0.45, green: 0.86, blue: 0.96)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left wing — timer flush against cutout
            Text(controller.formattedTime)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: wingWidth, height: barHeight, alignment: .trailing)
                .padding(.trailing, 3)

            // Camera cutout (same black chin width as MusicLiveActivity)
            Rectangle()
                .fill(.black)
                .frame(
                    width: geo.cutoutWidth - cornerRadiusInsets.closed.top,
                    height: barHeight
                )

            // Right wing — phase label flush against cutout
            Text(phaseLabel)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(phaseColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: wingWidth, height: barHeight, alignment: .leading)
                .padding(.leading, 3)
        }
        .frame(height: barHeight, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}
