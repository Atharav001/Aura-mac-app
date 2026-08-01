import SwiftUI
import AppKit
import AuraShared
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Tiny always-on-top typing panel — AppKit text field so keyboard focus actually works.
@MainActor
enum QuickComposePanel {
    private static var panel: KeyableComposePanel?
    private static var previousActivationPolicy: NSApplication.ActivationPolicy?
    private static var textField: NSTextField?

    static func present(_ request: QuickComposeBridge.Request) {
        prepareForKeyboard()

        if let existing = panel {
            configure(existing, request: request)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            focusTextField()
            return
        }

        let window = KeyableComposePanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 118),
            styleMask: [.titled, .fullSizeContentView, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Aura"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isFloatingPanel = true
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .moveToActiveSpace]
        window.minSize = NSSize(width: 360, height: 100)
        window.maxSize = NSSize(width: 700, height: 160)

        if let screen = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(CGPoint(x: screen.midX - 230, y: screen.midY + 90))
        }

        configure(window, request: request)
        panel = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        focusTextField()
    }

    static func dismiss() {
        panel?.orderOut(nil)
        textField = nil
        restoreActivationPolicyIfNeeded()
    }

    static func handle(url: URL) {
        if url.host == "compose" || url.host == nil,
           let request = QuickComposeBridge.request(from: url) {
            present(request)
            return
        }
        handlePendingIfAny()
    }

    static func handlePendingIfAny() {
        if let pending = QuickComposeBridge.consumePending() {
            present(pending)
        }
    }

    // MARK: - Build UI

    private static func configure(_ window: KeyableComposePanel, request: QuickComposeBridge.Request) {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 118))
        container.wantsLayer = true

        let effect = NSVisualEffectView(frame: container.bounds)
        effect.autoresizingMask = [.width, .height]
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 16
        effect.layer?.masksToBounds = true
        container.addSubview(effect)

        let title = NSTextField(labelWithString: request.placeholder)
        title.font = .systemFont(ofSize: 11, weight: .semibold)
        title.textColor = .secondaryLabelColor
        title.frame = NSRect(x: 18, y: 78, width: 420, height: 16)
        container.addSubview(title)

        let field = NSTextField(frame: NSRect(x: 18, y: 36, width: 300, height: 30))
        field.stringValue = request.seedText
        field.placeholderString = request.placeholder
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.isEditable = true
        field.isSelectable = true
        field.font = .systemFont(ofSize: 15, weight: .medium)
        field.target = ComposeActionTarget.shared
        field.action = #selector(ComposeActionTarget.submit(_:))
        container.addSubview(field)
        textField = field

        let save = NSButton(frame: NSRect(x: 328, y: 34, width: 70, height: 32))
        save.title = saveLabel(for: request.action)
        save.bezelStyle = .rounded
        save.keyEquivalent = "\r"
        save.target = ComposeActionTarget.shared
        save.action = #selector(ComposeActionTarget.submit(_:))
        container.addSubview(save)

        let cancel = NSButton(frame: NSRect(x: 404, y: 34, width: 36, height: 32))
        cancel.title = "✕"
        cancel.bezelStyle = .rounded
        cancel.keyEquivalent = "\u{1b}"
        cancel.target = ComposeActionTarget.shared
        cancel.action = #selector(ComposeActionTarget.cancel(_:))
        container.addSubview(cancel)

        ComposeActionTarget.shared.request = request
        ComposeActionTarget.shared.field = field

        window.contentView = container
    }

    private static func saveLabel(for action: QuickComposeBridge.Action) -> String {
        switch action {
        case .addTask: return "Add"
        case .renameTask, .renameList: return "Save"
        case .createList: return "Create"
        case .customPomodoroMinutes: return "Set"
        }
    }

    private static func prepareForKeyboard() {
        if NSApp.activationPolicy() != .regular {
            previousActivationPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.regular)
        }
    }

    private static func focusTextField() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard let panel, let textField else { return }
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(textField)
            textField.selectText(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard let panel, let textField else { return }
            panel.makeFirstResponder(textField)
        }
    }

    private static func restoreActivationPolicyIfNeeded() {
        let dockVisible = DataStore.shared.bool(for: .dockVisible, default: false)
        if dockVisible {
            previousActivationPolicy = nil
            return
        }
        if let previous = previousActivationPolicy {
            NSApp.setActivationPolicy(previous)
            previousActivationPolicy = nil
        } else if NSApp.activationPolicy() == .regular {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    fileprivate static func commit(request: QuickComposeBridge.Request, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch request.action {
        case .addTask:
            if SharedDataStore.shared.lists.isEmpty {
                _ = SharedDataStore.shared.addList(name: "Tasks")
            }
            SharedDataStore.shared.addItem(title: trimmed, toListID: request.listID)
        case .renameTask:
            if let id = request.taskID {
                SharedDataStore.shared.renameItem(id: id, title: trimmed)
            }
        case .renameList:
            if let id = request.listID {
                SharedDataStore.shared.renameList(id: id, name: trimmed)
            } else {
                _ = SharedDataStore.shared.addList(name: trimmed)
            }
        case .createList:
            _ = SharedDataStore.shared.addList(name: trimmed)
        case .customPomodoroMinutes:
            if let mins = Int(trimmed) {
                let clamped = max(1, min(180, mins))
                SharedDataStore.shared.updatePomodoro { snap in
                    switch snap.phase {
                    case .focus: snap.focusMinutes = clamped
                    case .shortBreak: snap.shortBreakMinutes = clamped
                    case .longBreak: snap.longBreakMinutes = clamped
                    }
                    let dur = TimeInterval(clamped * 60)
                    snap.totalTime = dur
                    snap.timeRemaining = dur
                    if snap.state == .running {
                        snap.endDate = Date().addingTimeInterval(dur)
                    }
                }
                DataStore.shared.set(key: .pomodoroFocusDuration, value: Double(clamped))
            }
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.pomodoroWidgetKind)
        #endif
        dismiss()
    }
}

private final class KeyableComposePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
private final class ComposeActionTarget: NSObject {
    static let shared = ComposeActionTarget()
    var request: QuickComposeBridge.Request?
    weak var field: NSTextField?

    @objc func submit(_ sender: Any?) {
        guard let request, let field else { return }
        QuickComposePanel.commit(request: request, text: field.stringValue)
    }

    @objc func cancel(_ sender: Any?) {
        QuickComposePanel.dismiss()
    }
}
