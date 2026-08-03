import AppKit
import SwiftUI

final class MenuBarManager: NSObject, @unchecked Sendable {
    static let shared = MenuBarManager()

    static let popoverWidth: CGFloat = 320

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let viewModel = MenuBarViewModel()
    private var eventMonitor: Any?
    private var pendingAction: (() -> Void)?
    private var hostingController: NSHostingController<MenuBarView>?

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: 28)
        popover = NSPopover()
        // Fully manual dismiss — prevents SwiftUI button actions from being cancelled.
        popover.behavior = .applicationDefined
        popover.animates = false
        popover.contentSize = NSSize(width: Self.popoverWidth, height: 1)

        super.init()

        configureStatusButton()
        configurePopover()
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        let icon = MenuBarIconFactory.makeIcon(size: 18)
        icon.isTemplate = true
        button.image = icon
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = "Aura"
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp])
        button.isEnabled = true
        let visible = DataStore.shared.bool(for: .menuBarIconVisible, default: true)
        button.isHidden = !visible
        statusItem.isVisible = visible
    }

    private func configurePopover() {
        let root = MenuBarView(viewModel: viewModel)
        let hostingController = NSHostingController(rootView: root)
        self.hostingController = hostingController
        if #available(macOS 13.0, *) {
            hostingController.sizingOptions = [.intrinsicContentSize]
        }
        hostingController.view.frame = NSRect(
            x: 0,
            y: 0,
            width: Self.popoverWidth,
            height: 1
        )
        popover.contentViewController = hostingController
        popover.delegate = self
        updatePopoverContentSize()
    }

    /// Size the popover to the SwiftUI content — no forced min height that leaves empty chrome.
    private func updatePopoverContentSize() {
        guard let hostingController else { return }

        hostingController.view.layoutSubtreeIfNeeded()

        let proposal = NSSize(width: Self.popoverWidth, height: CGFloat.greatestFiniteMagnitude)
        var fitting = hostingController.sizeThatFits(in: proposal)
        if fitting.height <= 1 {
            fitting = hostingController.view.fittingSize
        }
        if fitting.height <= 1 {
            fitting.height = hostingController.view.intrinsicContentSize.height
        }

        let screenMax = (NSScreen.main?.visibleFrame.height ?? 900) * 0.9
        let height = min(max(ceil(fitting.height), 120), screenMax)
        let size = NSSize(width: Self.popoverWidth, height: height)

        hostingController.preferredContentSize = size
        hostingController.view.setFrameSize(size)
        popover.contentSize = size
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            if popover.contentViewController == nil {
                configurePopover()
            }
            NSApp.activate(ignoringOtherApps: true)
            updatePopoverContentSize()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // Re-measure after first layout pass so focus/list pickers don't clip.
            DispatchQueue.main.async { [weak self] in
                self?.updatePopoverContentSize()
            }
            popover.contentViewController?.view.window?.makeKey()
            startEventMonitor()
        }
    }

    /// Close the menu first, then run the action so window-spawning isn't cancelled.
    func runAfterClosingPopover(_ action: @escaping () -> Void) {
        pendingAction = action
        closePopover()
        // If popover wasn't open, run immediately.
        if !popover.isShown {
            flushPendingAction()
            return
        }
        // Fallback if popoverDidClose never fires (race / outside click).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.flushPendingAction()
        }
    }

    private func flushPendingAction() {
        let action = pendingAction
        pendingAction = nil
        guard let action else { return }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            action()
        }
    }

    private func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                self?.closePopover()
            }
        }
    }

    private func stopEventMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    func closePopover() {
        stopEventMonitor()
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func toggleIconVisibility(_ visible: Bool) {
        statusItem.isVisible = visible
        if let button = statusItem.button {
            button.isHidden = !visible
        }
    }
}

extension MenuBarManager: NSPopoverDelegate {
    func popoverWillShow(_ notification: Notification) {
        viewModel.refreshAudioFiles()
        updatePopoverContentSize()
    }

    func popoverDidClose(_ notification: Notification) {
        stopEventMonitor()
        // Run deferred “open window” actions after the menu is fully gone.
        DispatchQueue.main.async { [weak self] in
            self?.flushPendingAction()
        }
    }

    func popoverShouldDetach(_ popover: NSPopover) -> Bool {
        false
    }
}
