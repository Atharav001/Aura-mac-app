import AppKit
import SwiftUI

/// Animated glowing border overlay around screen boundaries when a timer completes.
struct ScreenEdgeGlowOverlay: View {
    @Binding var isActive: Bool
    @State private var glowOpacity: Double = 0

    var body: some View {
        ZStack {
            // Screen edge glowing border
            Rectangle()
                .stroke(
                    LinearGradient(
                        colors: [
                            Color(red: 0.35, green: 0.75, blue: 1.0),
                            Color(red: 0.55, green: 0.95, blue: 0.65),
                            Color(red: 1.0, green: 0.65, blue: 0.35),
                            Color(red: 0.35, green: 0.75, blue: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 6
                )
                .blur(radius: 4)
                .shadow(color: Color.cyan.opacity(0.85), radius: 12)
                .shadow(color: Color.orange.opacity(0.65), radius: 20)
                .opacity(glowOpacity)

            // Inner subtle border highlight
            Rectangle()
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.9), .cyan.opacity(0.8), .orange.opacity(0.85), .white.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
                .opacity(glowOpacity * 0.9)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .onChange(of: isActive) { _, active in
            if active { runGlowSequence() }
        }
        .onAppear {
            if isActive { runGlowSequence() }
        }
    }

    private func runGlowSequence() {
        glowOpacity = 0.0
        withAnimation(.easeIn(duration: 0.25)) {
            glowOpacity = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation(.easeInOut(duration: 0.5)) {
                glowOpacity = 0.45
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeInOut(duration: 0.5)) {
                glowOpacity = 1.0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.1) {
            withAnimation(.easeOut(duration: 0.6)) {
                glowOpacity = 0.0
            }
        }
    }
}

@MainActor
final class ScreenEdgeGlowManager: @unchecked Sendable {
    static let shared = ScreenEdgeGlowManager()

    private var panel: NSPanel?
    private var glowTask: Task<Void, Never>?

    private init() {}

    func triggerGlow() {
        glowTask?.cancel()
        showPanel()

        glowTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            self?.hidePanel()
        }
    }

    private func showPanel() {
        guard let screen = NSScreen.main else { return }
        if panel == nil {
            let glowView = ScreenEdgeGlowOverlay(isActive: .constant(true))
            let hostingView = NSHostingView(rootView: glowView)
            hostingView.translatesAutoresizingMaskIntoConstraints = false

            let newPanel = NSPanel(
                contentRect: screen.frame,
                styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
                backing: .buffered,
                defer: false
            )
            newPanel.isFloatingPanel = true
            newPanel.level = .statusBar
            newPanel.applyAuraSpaceBehavior(mode: .allSpaces)
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = false
            newPanel.isMovableByWindowBackground = false
            newPanel.ignoresMouseEvents = true
            newPanel.titleVisibility = .hidden
            newPanel.titlebarAppearsTransparent = true
            newPanel.isReleasedWhenClosed = false
            newPanel.contentView = hostingView

            panel = newPanel
        } else {
            panel?.setFrame(screen.frame, display: true)
        }
        panel?.orderFrontRegardless()
    }

    private func hidePanel() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}
