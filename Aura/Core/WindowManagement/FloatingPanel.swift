import AppKit
import SwiftUI

@MainActor
final class FloatingPanel: NSPanel {
    var panelID: UUID = UUID()
    var onClose: ((UUID) -> Void)?

    init(contentView: NSView, size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .moveToActiveSpace]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        // Keep panels managed by PanelManager — auto-release on close can tear down the process
        // when this was the last visible window in a SwiftUI Settings-only app.
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        // Must become key so To-Do TextFields accept typing.
        becomesKeyOnlyIfNeeded = false
        contentMinSize = NSSize(width: 180, height: 150)
        minSize = NSSize(width: 180, height: 150)
        maxSize = NSSize(width: 900, height: 1100)
        self.contentView = contentView
        contentView.autoresizingMask = [.width, .height]
    }

    convenience init(rootView: some View, size: NSSize) {
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: size)
        // Critical: hosting must resize with the panel when dragging edges
        hosting.autoresizingMask = [.width, .height]
        self.init(contentView: hosting, size: size)
    }

    func setIgnoresMouseEvents(_ flag: Bool) {
        ignoresMouseEvents = flag
    }

    func setAlwaysOnTop(_ enabled: Bool) {
        level = enabled ? .statusBar : .floating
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
