import AppKit
import SwiftUI
import AuraShared

final class PanelManager: @unchecked Sendable {
    static let shared = PanelManager()

    private var panels: [UUID: FloatingPanel] = [:]
    private var observers: [UUID: NSObjectProtocol] = [:]
    private var keyedPanels: [String: UUID] = [:]
    private var todoColumnObserver: NSObjectProtocol?
    private let lock = NSLock()
    private let snapThreshold: CGFloat = 80.0
    private let edgePadding: CGFloat = 8.0

    static let pomodoroKey = "pomodoro"
    static let todoKey = "todo"
    static let stopwatchKey = "stopwatch"

    private init() {}

    @discardableResult
    @MainActor
    func spawnPanel<Content: View>(
        id: UUID = UUID(),
        key: String? = nil,
        size: NSSize = NSSize(width: 300, height: 400),
        position: CGPoint? = nil,
        @ViewBuilder content: () -> Content
    ) -> UUID {
        if let key {
            let existingID: UUID? = lock.withLock { keyedPanels[key] }
            if let existingID, let existing = panel(for: existingID), existing.isVisible {
                existing.orderFrontRegardless()
                existing.makeKeyAndOrderFront(nil)
                return existingID
            }
        }

        let panel = FloatingPanel(rootView: content(), size: size)
        panel.panelID = id
        panel.setAlwaysOnTop(true)
        panel.onClose = { [weak self] closedID in
            self?.closePanel(id: closedID)
        }

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let offset = CGFloat(lock.withLock { panels.count }) * 28
        let pos = position ?? CGPoint(
            x: screenFrame.midX - size.width / 2 + offset,
            y: screenFrame.midY - size.height / 2 - offset
        )
        panel.setFrameOrigin(pos)
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)

        let observer = addDragSnapping(to: panel)

        lock.withLock {
            panels[id] = panel
            observers[id] = observer
            if let key {
                keyedPanels[key] = id
            }
        }
        return id
    }

    @MainActor
    func spawnTodoWidget(size: NSSize? = nil) {
        // Stay accessory — forcing .regular was killing menu-bar click handling.
        NSApp.activate(ignoringOtherApps: true)

        let maxCols = min(3, max(2, Int(DataStore.shared.double(for: .todoMaxColumns, default: 3))))
        let visible = max(2, min(maxCols, max(2, SharedDataStore.shared.visibleLists.count)))
        let defaultSize = NSSize(
            width: CGFloat(210 * visible + 28),
            height: 480
        )
        let panelID = spawnPanel(key: Self.todoKey, size: size ?? defaultSize) {
            WidgetContainer(usesAdaptiveScale: false, designWidth: 640, designHeight: 480) {
                TodoWidget()
            }
        }

        if let panel = panel(for: panelID) {
            // Drag from top chrome via WindowDragHandle (native performDrag).
            // Keep background-move off so task buttons stay clickable.
            panel.isMovableByWindowBackground = false
            panel.applyComfortableResizeEdges()
            panel.makeKeyAndOrderFront(nil)
        }

        if let todoColumnObserver {
            NotificationCenter.default.removeObserver(todoColumnObserver)
        }
        todoColumnObserver = NotificationCenter.default.addObserver(
            forName: .todoWidgetColumnCountDidChange,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let count = note.userInfo?["count"] as? Int,
                  let panel = self.panel(for: panelID) else { return }
            let cols = min(3, max(1, count))
            let target = NSSize(width: CGFloat(210 * cols + 28), height: max(panel.frame.height, 420))
            var frame = panel.frame
            let deltaW = target.width - frame.width
            frame.size = target
            frame.origin.x -= deltaW / 2
            panel.setFrame(frame, display: true, animate: true)
        }
    }

    @MainActor
    func spawnPomodoroWidget(initialDuration: TimeInterval? = nil, autoStart: Bool = false) {
        NSApp.activate(ignoringOtherApps: true)

        if let existingID = lock.withLock({ keyedPanels[Self.pomodoroKey] }),
           let existing = panel(for: existingID),
           existing.isVisible {
            existing.orderFrontRegardless()
            existing.makeKeyAndOrderFront(nil)
            applyPomodoro(duration: initialDuration, autoStart: autoStart)
            return
        }

        _ = spawnPanel(key: Self.pomodoroKey, size: NSSize(width: 300, height: 520)) {
            WidgetContainer(
                designWidth: 260,
                designHeight: 400,
                onMoveToNotch: { PanelManager.shared.movePomodoroToNotch() }
            ) {
                PomodoroWidget(initialDuration: initialDuration, autoStart: autoStart)
            }
        }
    }

    /// Closes the floating Pomodoro panel and pins a closed-notch status meter
    /// (timer | Focus/Break). Does not open the island — open on hover to edit/pause.
    @MainActor
    func movePomodoroToNotch() {
        if let existingID = lock.withLock({ keyedPanels[Self.pomodoroKey] }) {
            closePanel(id: existingID, clearPomodoroPin: false)
        }
        let coordinator = BoringViewCoordinator.shared
        coordinator.pomodoroLiveActivityEnabled = true
        coordinator.currentView = .pomodoro
        // Stay closed so the left/right wings are visible without hovering the island.
        BoringNotchHost.shared.refreshAllNotchGeometry()
        BoringNotchHost.shared.close()
    }

    /// Dismisses notch live activity and reopens the floating Pomodoro widget.
    @MainActor
    func restorePomodoroFromNotch() {
        BoringViewCoordinator.shared.pomodoroLiveActivityEnabled = false
        if BoringViewCoordinator.shared.currentView == .pomodoro {
            BoringViewCoordinator.shared.currentView = .home
        }
        BoringNotchHost.shared.close()
        spawnPomodoroWidget()
    }

    /// Clears notch pin when the user closes the floating widget.
    @MainActor
    func clearPomodoroNotchPinIfNeeded() {
        BoringViewCoordinator.shared.pomodoroLiveActivityEnabled = false
    }

    @MainActor
    func spawnStopwatchWidget() {
        NSApp.activate(ignoringOtherApps: true)

        if let existingID = lock.withLock({ keyedPanels[Self.stopwatchKey] }),
           let existing = panel(for: existingID),
           existing.isVisible {
            existing.orderFrontRegardless()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        _ = spawnPanel(key: Self.stopwatchKey, size: NSSize(width: 280, height: 420)) {
            WidgetContainer(
                designWidth: 260,
                designHeight: 400,
                onMoveToNotch: { PanelManager.shared.moveStopwatchToNotch() }
            ) {
                StopwatchWidget()
            }
        }
    }

    /// Closes floating Stopwatch panel and pins a closed-notch status meter around Dynamic Island.
    @MainActor
    func moveStopwatchToNotch() {
        if let existingID = lock.withLock({ keyedPanels[Self.stopwatchKey] }) {
            closePanel(id: existingID, clearPomodoroPin: false)
        }
        let coordinator = BoringViewCoordinator.shared
        coordinator.stopwatchLiveActivityEnabled = true
        coordinator.currentView = .stopwatch
        BoringNotchHost.shared.refreshAllNotchGeometry()
        BoringNotchHost.shared.close()
    }

    /// Dismisses notch live activity and reopens floating Stopwatch widget.
    @MainActor
    func restoreStopwatchFromNotch() {
        BoringViewCoordinator.shared.stopwatchLiveActivityEnabled = false
        if BoringViewCoordinator.shared.currentView == .stopwatch {
            BoringViewCoordinator.shared.currentView = .home
        }
        BoringNotchHost.shared.close()
        spawnStopwatchWidget()
    }

    /// Clears notch pin when user closes floating widget.
    @MainActor
    func clearStopwatchNotchPinIfNeeded() {
        BoringViewCoordinator.shared.stopwatchLiveActivityEnabled = false
    }

    @MainActor
    func applyPomodoro(duration: TimeInterval?, autoStart: Bool) {
        let controller = PomodoroController.shared
        if autoStart {
            controller.reset()
            if let duration {
                controller.start(duration: duration)
            } else {
                controller.start()
            }
        } else if let duration {
            controller.reset()
            controller.totalTime = duration
            controller.timeRemaining = duration
        }
    }

    /// Places both glass widgets on the desktop in a tidy layout (no System Settings).
    @MainActor
    func placeDesktopWidgets() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let todoSize = NSSize(width: 520, height: 520)
        let pomoSize = NSSize(width: 300, height: 520)
        let padding: CGFloat = 28

        let todoOrigin = CGPoint(
            x: screen.minX + padding,
            y: screen.maxY - todoSize.height - padding - 12
        )
        let pomoOrigin = CGPoint(
            x: screen.maxX - pomoSize.width - padding,
            y: screen.maxY - pomoSize.height - padding - 12
        )

        _ = spawnPanel(key: Self.todoKey, size: todoSize, position: todoOrigin) {
            WidgetContainer(usesAdaptiveScale: false, designWidth: 640, designHeight: 480) {
                TodoWidget()
            }
        }
        _ = spawnPanel(key: Self.pomodoroKey, size: pomoSize, position: pomoOrigin) {
            WidgetContainer(
                designWidth: 260,
                designHeight: 400,
                onMoveToNotch: { PanelManager.shared.movePomodoroToNotch() }
            ) {
                PomodoroWidget()
            }
        }

        // Re-register gallery extension in the background (best-effort).
        DispatchQueue.global(qos: .utility).async {
            WidgetRegistrar.registerEmbeddedWidgets()
        }
    }

    private var settingsWindow: NSWindow?

    @MainActor
    func openSettingsWindow() {
        if let existing = settingsWindow, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView()
            .frame(minWidth: 520, idealWidth: 820, maxWidth: .infinity, minHeight: 400, idealHeight: 600, maxHeight: .infinity)
        let hostingView = NSHostingView(rootView: settingsView)
        hostingView.autoresizingMask = [.width, .height]

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Aura Settings"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.isOpaque = false
        window.backgroundColor = NSColor.black.withAlphaComponent(0.001)
        window.hasShadow = true
        window.isMovable = true
        window.isMovableByWindowBackground = true
        window.contentView = hostingView
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 520, height: 400)
        window.maxSize = NSSize(width: 1400, height: 1200)
        window.setContentSize(NSSize(width: 820, height: 600))
        window.center()
        window.makeKeyAndOrderFront(nil)

        NSApp.setActivationPolicy(.regular)
        MenuBarIconFactory.applyApplicationIcon()
        NSApp.activate(ignoringOtherApps: true)

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.settingsWindow = nil
                self?.restoreAccessoryPolicyIfNeeded()
            }
        }

        settingsWindow = window
    }

    func closePanel(id: UUID, clearPomodoroPin: Bool = true) {
        let (wasPomodoro, wasStopwatch): (Bool, Bool) = lock.withLock {
            (keyedPanels[Self.pomodoroKey] == id, keyedPanels[Self.stopwatchKey] == id)
        }
        let info: (panel: FloatingPanel?, observer: NSObjectProtocol?) = lock.withLock {
            keyedPanels = keyedPanels.filter { $0.value != id }
            return (panels.removeValue(forKey: id), observers.removeValue(forKey: id))
        }
        if let observer = info.observer {
            NotificationCenter.default.removeObserver(observer)
        }
        Task { @MainActor in
            if wasPomodoro && clearPomodoroPin {
                clearPomodoroNotchPinIfNeeded()
            }
            if wasStopwatch && clearPomodoroPin {
                clearStopwatchNotchPinIfNeeded()
            }
            // Only dismiss this widget — never terminate the menu-bar / notch app.
            if let panel = info.panel {
                panel.orderOut(nil)
                panel.close()
            }
            restoreAccessoryPolicyIfNeeded()
        }
    }

    func closeAll() {
        let allData: ([FloatingPanel], [NSObjectProtocol]) = lock.withLock {
            let panels = Array(self.panels.values)
            let obs = Array(self.observers.values)
            self.panels.removeAll()
            self.observers.removeAll()
            return (panels, obs)
        }
        allData.1.forEach { NotificationCenter.default.removeObserver($0) }
        Task { @MainActor in
            allData.0.forEach { panel in
                panel.orderOut(nil)
                panel.close()
            }
            restoreAccessoryPolicyIfNeeded()
        }
    }

    /// After the last widget/settings window closes, return to menu-bar mode (app stays running).
    @MainActor
    func restoreAccessoryPolicyIfNeeded() {
        let dockVisible = DataStore.shared.bool(for: .dockVisible, default: false)
        let hasSettings = settingsWindow?.isVisible == true
        let hasPanels = lock.withLock { !panels.isEmpty }
        if !dockVisible && !hasSettings && !hasPanels {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func panel(for id: UUID) -> FloatingPanel? {
        lock.withLock { panels[id] }
    }

    private func addDragSnapping(to panel: NSPanel) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: panel,
            queue: .main
        ) { [weak self] notification in
            guard let movedWindow = notification.object as? NSWindow else { return }
            Task { @MainActor [weak self] in
                self?.snapWindowToEdge(window: movedWindow)
            }
        }
    }

    @MainActor
    private func snapWindowToEdge(window: NSWindow) {
        guard let screenFrame = NSScreen.main?.visibleFrame else { return }
        guard !window.inLiveResize else { return }

        let frame = window.frame
        let threshold: CGFloat = snapThreshold
        var targetOrigin = frame.origin

        if frame.minX < screenFrame.minX + threshold {
            targetOrigin.x = screenFrame.minX + edgePadding
        } else if frame.maxX > screenFrame.maxX - threshold {
            targetOrigin.x = screenFrame.maxX - frame.width - edgePadding
        }

        if frame.maxY > screenFrame.maxY - threshold {
            targetOrigin.y = screenFrame.maxY - frame.height - edgePadding
        } else if frame.minY < screenFrame.minY + threshold {
            targetOrigin.y = screenFrame.minY + edgePadding
        }

        guard targetOrigin != frame.origin else { return }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrameOrigin(targetOrigin)
        }
    }
}
