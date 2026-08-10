//
//  PomodoroLiveActivity.swift
//  Aura
//
//  Closed-notch status meter — timer left of the cutout, Focus/Break on the right.
//  Wings are laid out from NSScreen auxiliary areas (NotchGeometry) so spacing
//  adapts to 14"/16" MacBook Pro, Air, and non-notch displays.
//

import AuraShared
import SwiftUI

// MARK: - High-contrast menu-bar label (readable on light & dark wallpapers)

private struct MenubarContrastText: View {
    let text: String
    var tint: Color = .white

    var body: some View {
        Text(text)
            .shadow(color: .black.opacity(0.95), radius: 0, x: 0, y: 0)
            .shadow(color: .black.opacity(0.85), radius: 1.5, x: 0, y: 0.5)
            .shadow(color: .black.opacity(0.55), radius: 3, x: 0, y: 1)
            .foregroundStyle(tint)
    }
}

// MARK: - Menu-bar wings (rendered over the system menu bar)

struct PomodoroMenubarWingsOverlay: View {
    @EnvironmentObject var vm: BoringViewModel
    @Bindable private var controller = PomodoroController.shared

    private var geometry: NotchGeometry { vm.notchGeometry }

    private var phaseLabel: String {
        switch controller.phase {
        case .focus: return "Focus"
        case .shortBreak, .longBreak: return "Break"
        }
    }

    private var phaseColor: Color {
        switch controller.phase {
        case .focus: return Color(red: 0.60, green: 0.78, blue: 1.0)
        case .shortBreak: return Color(red: 0.45, green: 0.92, blue: 0.62)
        case .longBreak: return Color(red: 0.45, green: 0.86, blue: 0.96)
        }
    }

    private var hostWidth: CGFloat { windowSize.width }

    private var wingWidth: CGFloat { geometry.wingWidth(hostWindowWidth: hostWidth) }

    private var rowHeight: CGFloat { max(vm.effectiveClosedNotchHeight, geometry.menuBarHeight) }

    var body: some View {
        HStack(spacing: 0) {
            // Left menu-bar wing — countdown (toward cutout)
            MenubarContrastText(text: controller.formattedTime)
                .font(.system(size: geometry.labelFontSize, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: wingWidth, alignment: .trailing)
                .padding(.trailing, geometry.wingGap)

            // Hardware cutout gap — transparent so the real menu bar shows through
            Color.clear
                .frame(width: geometry.cutoutWidth)

            // Right menu-bar wing — phase label (away from cutout)
            MenubarContrastText(text: phaseLabel, tint: phaseColor)
                .font(.system(size: geometry.labelFontSize, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: wingWidth, alignment: .leading)
                .padding(.leading, geometry.wingGap)
        }
        .frame(width: hostWidth, height: rowHeight, alignment: .center)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phaseLabel) timer \(controller.formattedTime)")
    }
}

/// Narrow black cutout filler inside the clipped notch (wings stay in the overlay).
struct PomodoroLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel

    var body: some View {
        Rectangle()
            .fill(.black)
            .frame(
                width: vm.notchGeometry.cutoutWidth,
                height: vm.effectiveClosedNotchHeight
            )
    }
}
