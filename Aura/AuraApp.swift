import SwiftUI
import UserNotifications
import AppKit
import AuraShared

@main
struct AuraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Retained so AppKit never treats “zero windows” as a reason to exit a menu-bar app.
    private var keepAliveWindow: NSWindow?
    private var quickComposeObserver: NSObjectProtocol?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar / notch app: stay alive without a dock icon unless the user opts in.
        let dockVisible = DataStore.shared.bool(for: .dockVisible, default: false)
        NSApp.setActivationPolicy(dockVisible ? .regular : .accessory)

        installKeepAliveWindow()

        _ = DataStore.shared
        _ = SharedDataStore.shared
        _ = PomodoroController.shared
        _ = MenuBarManager.shared
        MenuBarIconFactory.applyApplicationIcon()
        // Boring Notch Dynamic Island (vendored from TheBoredTeam/boring.notch)
        BoringNotchHost.shared.setup()
        FocusManager.shared.setup()

        applyStoredAppearance()

        if dockVisible {
            MenuBarIconFactory.applyApplicationIcon()
        }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        // Register WidgetKit extension so Edit Widgets can discover Aura (when signed).
        DispatchQueue.global(qos: .utility).async {
            WidgetRegistrar.registerEmbeddedWidgets()
        }

        // Desktop widgets open `aura://compose…` → focused typing panel (real keyboard).
        quickComposeObserver = DarwinNotify.observe(QuickComposeBridge.darwinName) {
            QuickComposePanel.handlePendingIfAny()
        }
        DispatchQueue.main.async {
            QuickComposePanel.handlePendingIfAny()
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStartPomodoro),
            name: .startPomodoro,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStartDeepWork),
            name: .startDeepWork,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePomodoroComplete),
            name: .pomodoroComplete,
            object: nil
        )
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            QuickComposePanel.handle(url: url)
        }
    }

    /// Invisible retained window — closing Pomodoro/Stopwatch/etc. must not quit Aura.
    private func installKeepAliveWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.transient, .ignoresCycle, .canJoinAllSpaces]
        window.orderOut(nil)
        keepAliveWindow = window
    }

    func applyStoredAppearance() {
        let mode = DataStore.shared.string(for: .appearanceMode) ?? "dark"
        switch mode {
        case "light":
            NSApp.appearance = NSAppearance(named: .aqua)
        case "dark":
            NSApp.appearance = NSAppearance(named: .darkAqua)
        default:
            NSApp.appearance = nil
        }
    }

    @MainActor
    @objc func handleStartPomodoro() {
        FocusManager.shared.startFocus()
        let focusMins = DataStore.shared.double(for: .pomodoroFocusDuration, default: 25)
        _ = PomodoroController.shared
        PanelManager.shared.spawnPomodoroWidget(initialDuration: focusMins * 60, autoStart: true)
    }

    @MainActor
    @objc func handleStartDeepWork() {
        FocusManager.shared.startFocus()
        _ = PomodoroController.shared
        PanelManager.shared.spawnPomodoroWidget(initialDuration: 50 * 60, autoStart: true)
    }

    @objc func handlePomodoroComplete() {
        // Soft celebration only — do not tear down focus during auto-loop
        FocusManager.shared.viewModel.triggerCompletionWave()
    }
}
