import SwiftUI
import AppKit
import AuraShared
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Tiny always-on-top typing panel opened from desktop widgets so users can type immediately.
@MainActor
enum QuickComposePanel {
    private static var panel: KeyableComposePanel?
    private static var hosting: NSHostingView<QuickComposeView>?
    private static var previousActivationPolicy: NSApplication.ActivationPolicy?

    static func present(_ request: QuickComposeBridge.Request) {
        // Menu-bar (.accessory) apps cannot reliably take keyboard focus.
        // Temporarily become a regular app so the TextField accepts typing.
        if NSApp.activationPolicy() != .regular {
            previousActivationPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.regular)
        }

        let view = QuickComposeView(request: request) {
            dismiss()
        }

        if let existing = panel {
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 440, height: 104)
            existing.contentView = host
            hosting = host
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 440, height: 104)

        let window = KeyableComposePanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 104),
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
        window.contentView = host
        window.minSize = NSSize(width: 360, height: 96)
        window.maxSize = NSSize(width: 640, height: 140)

        if let screen = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(CGPoint(x: screen.midX - 220, y: screen.midY + 80))
        }

        panel = window
        hosting = host
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func dismiss() {
        panel?.orderOut(nil)
        restoreActivationPolicyIfNeeded()
    }

    static func handle(url: URL) {
        if let request = QuickComposeBridge.request(from: url) {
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
}

/// NSPanel that can become key so the TextField accepts typing immediately.
private final class KeyableComposePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct QuickComposeView: View {
    let request: QuickComposeBridge.Request
    let onDismiss: () -> Void

    @State private var text: String = ""
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(request.placeholder)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0.35, green: 0.55, blue: 1.0))

                TextField(request.placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(colorScheme == .dark ? .white : .black.opacity(0.9))
                    .focused($focused)
                    .onSubmit(save)

                Button(action: save) {
                    Text(saveLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.32, green: 0.55, blue: 1.0),
                                        Color(red: 0.25, green: 0.75, blue: 0.85)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 18)
                Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.5), lineWidth: 1)
        )
        .padding(6)
        .onAppear {
            text = request.seedText
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                focused = true
            }
        }
    }

    private var iconName: String {
        switch request.action {
        case .addTask: return "square.and.pencil"
        case .renameTask, .renameList: return "pencil"
        case .createList: return "folder.badge.plus"
        case .customPomodoroMinutes: return "timer"
        }
    }

    private var saveLabel: String {
        switch request.action {
        case .addTask: return "Add"
        case .renameTask, .renameList: return "Save"
        case .createList: return "Create"
        case .customPomodoroMinutes: return "Set"
        }
    }

    private func save() {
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
        onDismiss()
    }
}
