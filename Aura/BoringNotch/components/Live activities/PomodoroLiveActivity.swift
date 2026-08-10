//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Closed-notch Pomodoro wings — same left / chin / right layout as battery plug animation.
//

import AuraShared
import SwiftUI

struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @State private var controller = PomodoroController.shared

    private var phaseLabel: String {
        switch controller.phase {
        case .focus: return "Focus"
        case .shortBreak, .longBreak: return "Break"
        }
    }

    private var phaseColor: Color {
        switch controller.phase {
        case .focus: return Color(red: 0.45, green: 0.65, blue: 1.0)
        case .shortBreak: return Color(red: 0.35, green: 0.85, blue: 0.55)
        case .longBreak: return Color(red: 0.35, green: 0.80, blue: 0.90)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: controller.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(phaseColor.opacity(0.9))
                Text(controller.formattedTime)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.linear(duration: 0.12), value: Int(controller.timeRemaining))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 10)

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width + 10)

            HStack {
                Text(phaseLabel)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(phaseColor)
                    .lineLimit(1)
            }
            .frame(width: 76, alignment: .trailing)
            .padding(.trailing, 8)
        }
        .frame(height: vm.effectiveClosedNotchHeight, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}
