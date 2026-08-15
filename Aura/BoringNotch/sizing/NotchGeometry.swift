//
//  NotchGeometry.swift
//  Aura
//
//  Physical notch / menu-bar layout measured from NSScreen.
//  Recomputed when the display or scaled resolution changes.
//
//  Reference hardware (points, macOS 12+ APIs):
//  • 14" MacBook Pro — cutout ≈ 185 × 32
//  • 16" MacBook Pro — cutout ≈ 220 × 38
//  • MacBook Air (notch) — cutout ≈ 180 × 32
//

import AppKit
import Defaults
import SwiftUI

/// Measured notch + menu-bar wing layout for the active display.
struct NotchGeometry: Equatable, Sendable {
    /// Detected hardware class (auto from NSScreen cutout size).
    enum Profile: String, Sendable {
        case macBookPro14
        case macBookPro16
        case macBookAirNotch
        case notchedDisplay
        case noNotch

        var displayName: String {
            switch self {
            case .macBookPro14: return "MacBook Pro 14\""
            case .macBookPro16: return "MacBook Pro 16\""
            case .macBookAirNotch: return "MacBook Air"
            case .notchedDisplay: return "Notched Mac"
            case .noNotch: return "No notch"
            }
        }
    }

    let profile: Profile
    /// Camera housing width (screen.width − leftAux − rightAux).
    let cutoutWidth: CGFloat
    /// `safeAreaInsets.top` on notched Macs.
    let cutoutHeight: CGFloat
    /// Menu-bar strip left of the cutout (`auxiliaryTopLeftArea.width`).
    let leftAuxiliaryWidth: CGFloat
    /// Menu-bar strip right of the cutout (`auxiliaryTopRightArea.width`).
    let rightAuxiliaryWidth: CGFloat
    /// Full menu-bar height (`frame.maxY − visibleFrame.maxY`).
    let menuBarHeight: CGFloat
    let hasPhysicalNotch: Bool
    let screenWidth: CGFloat

    /// Horizontal gap between wing text and the cutout edge.
    var wingGap: CGFloat { max(4, min(8, cutoutHeight * 0.18)) }

    /// Label size scaled to menu-bar height.
    var labelFontSize: CGFloat { min(13, max(10.5, cutoutHeight * 0.38)) }

    /// Expanded row width — matches battery plug animation (640pt host window).
    var liveActivityWidth: CGFloat { max(windowSize.width, cutoutWidth + 200) }

    /// Tight wings hugging the cutout — same scale as MusicLiveActivity, widened for text.
    func compactLiveActivityWidth(barHeight: CGFloat) -> CGFloat {
        let wing = compactWingWidth(barHeight: barHeight)
        return cutoutWidth + (2 * wing)
    }

    func compactWingWidth(barHeight: CGFloat) -> CGFloat {
        // Music uses barHeight − 12; Pomodoro needs ~5 chars (MM:SS).
        max(54, min(68, barHeight * 1.65))
    }

    /// Left wing width for Stopwatch (Timer text MM:SS.ss).
    func stopwatchLeftWingWidth(barHeight: CGFloat) -> CGFloat {
        max(60, min(76, barHeight * 1.95))
    }

    /// Right wing width for Stopwatch (3 action buttons: Flag, Pause/Play, Reset).
    func stopwatchRightWingWidth(barHeight: CGFloat) -> CGFloat {
        max(72, min(90, barHeight * 2.25))
    }

    /// Total closed island width for Stopwatch live activity.
    func stopwatchLiveActivityWidth(barHeight: CGFloat) -> CGFloat {
        cutoutWidth + stopwatchLeftWingWidth(barHeight: barHeight) + stopwatchRightWingWidth(barHeight: barHeight)
    }

    /// Classify cutout dimensions into a known Mac profile.
    static func detectProfile(cutoutW: CGFloat, cutoutH: CGFloat) -> Profile {
        guard cutoutW > 40, cutoutH > 0 else { return .noNotch }
        // 16" MBP ≈ 220 × 38 pt
        if cutoutW >= 205 || cutoutH >= 36 { return .macBookPro16 }
        // 14" MBP ≈ 185 × 32–33 pt
        if cutoutW >= 178 && cutoutW <= 200 && cutoutH >= 30 { return .macBookPro14 }
        // MacBook Air notch ≈ 180 × 32 pt
        if cutoutW >= 170 && cutoutH <= 33 { return .macBookAirNotch }
        return .notchedDisplay
    }

    // MARK: - Measurement

    @MainActor
    static func measure(screen: NSScreen?) -> NotchGeometry {
        guard let screen else { return .fallbackNonNotch }

        let menuBarHeight = max(22, screen.frame.maxY - screen.visibleFrame.maxY)
        let hasNotch = screen.safeAreaInsets.top > 0

        if hasNotch,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea,
           leftArea.width > 0, rightArea.width > 0
        {
            let cutoutW = screen.frame.width - leftArea.width - rightArea.width
            var cutoutH = screen.safeAreaInsets.top
            switch Defaults[.notchHeightMode] {
            case .matchMenuBar:
                cutoutH = menuBarHeight
            case .custom:
                cutoutH = Defaults[.notchHeight]
            case .matchRealNotchSize:
                break
            }
            guard cutoutW > 40, cutoutH > 0 else { return .fallbackNotch(menuBarHeight: menuBarHeight) }

            return NotchGeometry(
                profile: detectProfile(cutoutW: cutoutW, cutoutH: cutoutH),
                cutoutWidth: cutoutW,
                cutoutHeight: cutoutH,
                leftAuxiliaryWidth: leftArea.width,
                rightAuxiliaryWidth: rightArea.width,
                menuBarHeight: menuBarHeight,
                hasPhysicalNotch: true,
                screenWidth: screen.frame.width
            )
        }

        return .fallbackNonNotch(menuBarHeight: menuBarHeight, screenWidth: screen.frame.width)
    }

    /// 14" class fallback when APIs are unavailable.
    static var fallbackNotch: NotchGeometry {
        fallbackNotch(menuBarHeight: 32)
    }

    static func fallbackNotch(menuBarHeight: CGFloat) -> NotchGeometry {
        NotchGeometry(
            profile: .macBookPro14,
            cutoutWidth: 185,
            cutoutHeight: 32,
            leftAuxiliaryWidth: 100,
            rightAuxiliaryWidth: 100,
            menuBarHeight: menuBarHeight,
            hasPhysicalNotch: true,
            screenWidth: 1512
        )
    }

    static var fallbackNonNotch: NotchGeometry {
        fallbackNonNotch(menuBarHeight: 28, screenWidth: 1440)
    }

    static func fallbackNonNotch(menuBarHeight: CGFloat, screenWidth: CGFloat = 1440) -> NotchGeometry {
        NotchGeometry(
            profile: .noNotch,
            cutoutWidth: 180,
            cutoutHeight: max(28, menuBarHeight),
            leftAuxiliaryWidth: 90,
            rightAuxiliaryWidth: 90,
            menuBarHeight: menuBarHeight,
            hasPhysicalNotch: false,
            screenWidth: screenWidth
        )
    }
}

@MainActor
enum NotchGeometryStore {
    static func cutoutSize(for screenUUID: String?) -> CGSize {
        let screen = screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? NSScreen.main
        let geo = NotchGeometry.measure(screen: screen)
        return CGSize(width: geo.cutoutWidth, height: geo.cutoutHeight)
    }
}
