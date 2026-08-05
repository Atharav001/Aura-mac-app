import AppKit
import SwiftUI

@MainActor
final class FloatingPanel: NSPanel {
    var panelID: UUID = UUID()
    var onClose: ((UUID) -> Void)?

    init(contentView: NSView, size: NSSize) {
        // Never combine .borderless with .titled — it breaks mouse hits.
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        applyAuraSpaceBehavior(mode: .allSpaces)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        contentMinSize = NSSize(width: 280, height: 300)
        minSize = NSSize(width: 280, height: 300)
        maxSize = NSSize(width: 1100, height: 1200)
        self.contentView = contentView
        contentView.autoresizingMask = [.width, .height]
        applyComfortableResizeEdges()
    }

    /// Hook for panel setup after spawn (resize grip lives in WidgetContainer).
    func applyComfortableResizeEdges() {
        // Borderless panels have thin edge hit-targets; the bottom-trailing
        // WindowResizeHandle provides a reliable grabber instead.
    }

    convenience init(rootView: some View, size: NSSize) {
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        self.init(contentView: hosting, size: size)
    }

    func setIgnoresMouseEvents(_ flag: Bool) {
        ignoresMouseEvents = flag
    }

    func setAlwaysOnTop(_ enabled: Bool) {
        level = enabled ? .floating : .normal
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.keyCode == 13 && event.modifierFlags.contains(.command) {
            onClose?(panelID)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
