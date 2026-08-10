//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Closed-notch status meter — timer left of the cutout, Focus/Break on the right.
//  Rendered over the menu bar (outside the black notch clip) so wings stay visible
//  on every MacBook notch width / height.
//

import AuraShared
import SwiftUI

/// Layout metrics derived from the physical notch size on the current display.
struct PomodoroNotchMetrics {
    let cutoutWidth: CGFloat
    let barHeight: CGFloat
    let wingWidth: CGFloat
    let expandedWidth: CGFloat

    init(closedNotchSize: CGSize, effectiveHeight: CGFloat) {
        cutoutWidth = max(closedNotchSize.width, 120)
        barHeight = max(effectiveHeight, 22)

        // Scale wing gutters with notch height (14"/16" MacBooks differ).
        let scaled = barHeight * 2.85
        wingWidth = min(140, max(78, scaled))
        expandedWidth = cutoutWidth + (2 * wingWidth)
    }

    static func make(from vm: BoringViewModel) -> PomodoroNotchMetrics {
        PomodoroNotchMetrics(
            closedNotchSize: vm.closedNotchSize,
            effectiveHeight: vm.effectiveClosedNotchHeight
        )
    }
}

/// Menu-bar wings overlay — sits above the black cutout, not inside the clipped pill.
struct PomodoroMenubarWingsOverlay: View {
    @EnvironmentObject var vm: BoringViewModel
    @State private var controller = PomodoroController.shared

    private var metrics: PomodoroNotchMetrics {
        PomodoroNotchMetrics.make(from: vm)
    }

    private var phaseLabel: String {
        switch controller.phase {
        case .focus: return "Focus"
        case .shortBreak, .longBreak: return "Break"
        }
    }

    private var phaseColor: Color {
        switch controller.phase {
        case .focus: return Color(red: 0.55, green: 0.75, blue: 1.0)
        case .shortBreak: return Color(red: 0.40, green: 0.90, blue: 0.60)
        case .longBreak: return Color(red: 0.40, green: 0.85, blue: 0.95)
        }
    }

    private var labelSize: CGFloat {
        min(14, max(11, metrics.barHeight * 0.38))
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left wing — countdown, aligned toward the cutout
            Text(controller.formattedTime)
                .font(.system(size: labelSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.55), radius: 1.5, y: 0.5)
                .frame(width: metrics.wingWidth, alignment: .trailing)
                .padding(.trailing, 4)

            // Transparent gap over the hardware camera cutout
            Color.clear
                .frame(width: metrics.cutoutWidth)

            // Right wing — phase label, aligned away from the cutout
            Text(phaseLabel)
                .font(.system(size: labelSize, weight: .semibold, design: .rounded))
                .foregroundStyle(phaseColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.55), radius: 1.5, y: 0.5)
                .frame(width: metrics.wingWidth, alignment: .leading)
                .padding(.leading, 4)
        }
        .frame(width: metrics.expandedWidth, height: metrics.barHeight, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .center)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}

/// Legacy name kept for call sites inside NotchLayout (center cutout filler).
struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel

    var body: some View {
        Rectangle()
            .fill(.black)
            .frame(
                width: max(vm.closedNotchSize.width, 120),
                height: vm.effectiveClosedNotchHeight
            )
    }
}
