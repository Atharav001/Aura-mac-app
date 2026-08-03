import SwiftUI
import AppKit

struct GlassmorphicModifier: ViewModifier {
    let opacity: Double
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let cornerRadius: CGFloat
    @State private var settings = AppSettingsManager.shared

    init(opacity: Double = 0.18, material: NSVisualEffectView.Material = .sidebar, blendingMode: NSVisualEffectView.BlendingMode = .withinWindow, cornerRadius: CGFloat = 16) {
        self.opacity = opacity
        self.material = material
        self.blendingMode = blendingMode
        self.cornerRadius = cornerRadius
    }

    func body(content: Content) -> some View {
        if settings.glassmorphismEnabled {
            content
                .background(
                    ZStack {
                        // Light-aware base so popovers aren't forced black
                        Color(nsColor: .windowBackgroundColor).opacity(0.35)
                        VisualEffectView(
                            material: LiquidGlass.material,
                            blendingMode: LiquidGlass.blending,
                            cornerRadius: cornerRadius
                        )
                        .opacity(max(0.55, opacity))
                        LiquidGlass.tintWash
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(LiquidGlass.hairline, lineWidth: 0.8)
                        .allowsHitTesting(false)
                )
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    var cornerRadius: CGFloat = 16

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = cornerRadius
        view.layer?.cornerCurve = .continuous
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.layer?.cornerRadius = cornerRadius
    }
}

extension View {
    func glassmorphic(
        opacity: Double = 0.18,
        material: NSVisualEffectView.Material = .sidebar,
        blendingMode: NSVisualEffectView.BlendingMode = .withinWindow,
        cornerRadius: CGFloat = 16
    ) -> some View {
        modifier(GlassmorphicModifier(opacity: opacity, material: material, blendingMode: blendingMode, cornerRadius: cornerRadius))
    }
}
