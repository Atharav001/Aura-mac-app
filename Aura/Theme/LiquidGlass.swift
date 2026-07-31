import SwiftUI
import AppKit

/// Frosted / liquid-glass tokens that adapt to light & dark appearance.
enum LiquidGlass {
    static var isDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static var primaryText: Color {
        isDark ? Color.white.opacity(0.92) : Color.black.opacity(0.88)
    }

    static var secondaryText: Color {
        isDark ? Color.white.opacity(0.52) : Color.black.opacity(0.48)
    }

    static var tertiaryText: Color {
        isDark ? Color.white.opacity(0.32) : Color.black.opacity(0.32)
    }

    static var hairline: Color {
        isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }

    static var fill: Color {
        isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.55)
    }

    static var fillStrong: Color {
        isDark ? Color.white.opacity(0.12) : Color.white.opacity(0.72)
    }

    static var fillSoft: Color {
        isDark ? Color.white.opacity(0.045) : Color.white.opacity(0.35)
    }

    static var tintWash: Color {
        isDark
            ? Color(red: 0.45, green: 0.68, blue: 1.0).opacity(0.10)
            : Color(red: 0.55, green: 0.75, blue: 1.0).opacity(0.18)
    }

    static var material: NSVisualEffectView.Material {
        // hudWindow / popover give the closest “liquid glass” frost on recent macOS.
        isDark ? .hudWindow : .popover
    }

    static var blending: NSVisualEffectView.BlendingMode { .behindWindow }
}

struct LiquidGlassBackground: View {
    var cornerRadius: CGFloat = 22
    var intensity: Double = 0.55
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            VisualEffectView(
                material: dark ? .hudWindow : .popover,
                blendingMode: .behindWindow,
                cornerRadius: cornerRadius
            )

            // Soft refractive wash
            LinearGradient(
                colors: dark
                    ? [
                        Color.white.opacity(0.14 * intensity),
                        Color(red: 0.35, green: 0.55, blue: 1.0).opacity(0.08 * intensity),
                        Color.clear
                    ]
                    : [
                        Color.white.opacity(0.55 * intensity),
                        Color(red: 0.75, green: 0.88, blue: 1.0).opacity(0.35 * intensity),
                        Color.white.opacity(0.15 * intensity)
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Depth plate so light mode stays readable over busy wallpapers
            (dark ? Color.black.opacity(0.18 * intensity) : Color.white.opacity(0.12 * intensity))
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: dark
                            ? [Color.white.opacity(0.28), Color.white.opacity(0.06), Color.white.opacity(0.14)]
                            : [Color.white.opacity(0.95), Color.white.opacity(0.35), Color.black.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(dark ? 0.35 : 0.12), radius: 24, y: 10)
    }
}

struct FrostCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(dark ? Color.white.opacity(0.06) : Color.white.opacity(0.45))
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(dark ? Color.white.opacity(0.10) : Color.white.opacity(0.65), lineWidth: 0.8)
            )
    }
}

extension View {
    func frostCard(cornerRadius: CGFloat = 14) -> some View {
        modifier(FrostCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassChrome(cornerRadius: CGFloat = 22, intensity: Double = 0.55) -> some View {
        background {
            LiquidGlassBackground(cornerRadius: cornerRadius, intensity: intensity)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
