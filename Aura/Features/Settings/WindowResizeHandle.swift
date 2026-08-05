import AppKit
import SwiftUI

/// Bottom-trailing grabber that resizes the hosting NSWindow with native mouse tracking.
struct WindowResizeHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        ResizeRegionView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class ResizeRegionView: NSView {
    private var startFrame: NSRect = .zero
    private var startScreenPoint: NSPoint = .zero

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        startFrame = window.frame
        startScreenPoint = window.convertPoint(toScreen: event.locationInWindow)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let current = window.convertPoint(toScreen: event.locationInWindow)
        let dx = current.x - startScreenPoint.x
        let dy = current.y - startScreenPoint.y

        var next = startFrame
        next.size.width = max(window.minSize.width, startFrame.width + dx)
        // Screen Y grows upward; dragging down (negative dy) should grow height.
        next.size.height = max(window.minSize.height, startFrame.height - dy)
        next.origin.y = startFrame.maxY - next.size.height

        let maxW = window.maxSize.width > 0 ? window.maxSize.width : next.size.width
        let maxH = window.maxSize.height > 0 ? window.maxSize.height : next.size.height
        next.size.width = min(maxW, next.size.width)
        next.size.height = min(maxH, next.size.height)
        next.origin.y = startFrame.maxY - next.size.height

        window.setFrame(next, display: true, animate: false)
    }
}
