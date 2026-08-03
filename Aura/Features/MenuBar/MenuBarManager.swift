import AppKit
import SwiftUI

final class MenuBarManager: NSObject, @unchecked Sendable {
    static let shared = MenuBarManager()

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let viewModel = MenuBarViewModel()
    private var eventMonitor: Any?
    private var pendingAction: (() -> Void)?

    private override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: 28)
        popover = NSPopover()
        // Fully manual dismiss — prevents SwiftUI button actions from being cancelled.
        popover.behavior = .applicationDefined
        popover.animates = false
        popover.contentSize = NSSize(width: 320, height: 460)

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
        hostingController.view.frame = NSRect(x: 0, y: 0, width: 320, height: 460)
        popover.contentViewController = hostingController
        popover.contentSize = NSSize(width: 320, height: 460)
        popover.delegate = self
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
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // Make sure the popover window accepts clicks.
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
