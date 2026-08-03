import SwiftUI
import UserNotifications
import AppKit
import Carbon
import CoreServices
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
    private var quickComposeDistributedObserver: NSObjectProtocol?
    private var quickComposePoll: Timer?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar / notch app: stay alive without a dock icon unless the user opts in.
        // Always re-assert this — stuck .regular breaks status-item / popover clicks.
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

        // Desktop widgets write a pending compose request, then activate Aura.
        registerURLEventHandler()
        quickComposeObserver = DarwinNotify.observe(QuickComposeBridge.darwinName) {
            QuickComposePanel.handlePendingIfAny()
        }
        quickComposeDistributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: QuickComposeBridge.distributedName,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                QuickComposePanel.handlePendingIfAny()
            }
        }
        // Poll briefly so a widget tap is never lost to launch/activation races.
        quickComposePoll = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in
            Task { @MainActor in
                QuickComposePanel.handlePendingIfAny()
            }
        }
        for delay in [0.05, 0.25, 0.6, 1.2] as [TimeInterval] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                QuickComposePanel.handlePendingIfAny()
            }
        }

        // Keep Launch Services URL claim fresh so desktop-widget taps open Aura.
        DispatchQueue.global(qos: .utility).async {
            let appURL = URL(fileURLWithPath: "/Applications/Aura.app")
            LSRegisterURL(appURL as CFURL, true)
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

    func applicationDidBecomeActive(_ notification: Notification) {
        QuickComposePanel.handlePendingIfAny()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            AuraURLRouter.handle(url)
        }
    }

    private func registerURLEventHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    @objc private func handleGetURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        guard
            let urlString = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
            let url = URL(string: urlString)
        else { return }
        AuraURLRouter.handle(url)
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
