//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Closed-notch status meter only — timer left of the cutout, Focus/Break on the right.
//  Not interactive; open the Dynamic Island for pause / edit / reset.
//

import AuraShared
import SwiftUI

struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @State private var controller = PomodoroController.shared

    /// Matches battery expand chin so wings sit cleanly beside the camera cutout.
    static let expandedChinWidth: CGFloat = 560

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
            // Left wing — countdown only
            HStack {
                Text(controller.formattedTime)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.linear(duration: 0.12), value: Int(controller.timeRemaining))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)

            // Physical camera / notch cutout
            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width + 10)

            // Right wing — phase label only
            HStack {
                Text(phaseLabel)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(phaseColor)
                    .lineLimit(1)
            }
            .frame(width: 76, alignment: .trailing)
            .padding(.trailing, 10)
        }
        .frame(width: Self.expandedChinWidth, height: vm.effectiveClosedNotchHeight, alignment: .center)
        // Status meter is informational; hover/open is handled by the notch container.
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}
