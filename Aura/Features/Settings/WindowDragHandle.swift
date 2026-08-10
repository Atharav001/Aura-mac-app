import AppKit
import SwiftUI

/// Full-bleed native drag region for borderless / transparent-titlebar windows.
/// Place this *under* interactive controls in a ZStack, and set
/// `.allowsHitTesting(false)` on Spacers so drags reach this view.
struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragRegionView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class DragRegionView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        // Transparent but present for hit-testing.
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        // performDrag tracks until mouse-up — smooth, no SwiftUI lag.
        window?.performDrag(with: event)
    }
}
