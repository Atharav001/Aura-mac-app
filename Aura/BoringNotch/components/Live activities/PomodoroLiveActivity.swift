//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Closed-notch status — timer left / Focus|Break right of the cutout.
//  Uses the same expanding HStack pattern as the battery plug banner (proven visible).
//

import AuraShared
import SwiftUI

struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @Bindable private var controller = PomodoroController.shared

    private var geo: NotchGeometry { vm.notchGeometry }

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
            // Left wing — countdown (same slot as battery status text)
            HStack(spacing: 4) {
                Image(systemName: controller.phase == .focus ? "timer" : "cup.and.saucer.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(phaseColor.opacity(0.85))
                Text(controller.formattedTime)
                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, alignment: .trailing)

            // Camera cutout gap
            Rectangle()
                .fill(.black)
                .frame(width: geo.cutoutWidth + 10)

            // Right wing — phase label (same slot as battery icon)
            HStack {
                Text(phaseLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(phaseColor)
                    .lineLimit(1)
            }
            .frame(width: 80, alignment: .leading)
            .padding(.trailing, 6)
        }
        .frame(width: geo.liveActivityWidth, height: vm.effectiveClosedNotchHeight, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}
