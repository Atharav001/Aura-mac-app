import Foundation
import AppKit
#if canImport(WidgetKit)
import WidgetKit
#endif

enum WidgetRegistrar {
    /// Registers `AuraWidgets.appex` with PluginKit and reloads timelines.
    static func registerEmbeddedWidgets() {
        let embeddedAppex = Bundle.main.builtInPlugInsURL?
            .appendingPathComponent("AuraWidgets.appex")
        let installedAppex = URL(fileURLWithPath: "/Applications/Aura.app/Contents/PlugIns/AuraWidgets.appex")

        let appexPath: String?
        if let embeddedAppex, FileManager.default.fileExists(atPath: embeddedAppex.path) {
            appexPath = embeddedAppex.path
        } else if FileManager.default.fileExists(atPath: installedAppex.path) {
            appexPath = installedAppex.path
        } else {
            appexPath = nil
        }

        if let appexPath {
            runPluginKit(appexPath: appexPath)
        }

        // Re-register the host app with Launch Services
        let appURL = Bundle.main.bundleURL
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
        task.arguments = ["-f", appURL.path]
        try? task.run()
        task.waitUntilExit()

        reloadTimelines()
    }

    private static func runPluginKit(appexPath: String) {
        let add = Process()
        add.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        add.arguments = ["-a", appexPath]
        try? add.run()
        add.waitUntilExit()

        let enable = Process()
        enable.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        enable.arguments = ["-e", "use", "-i", "com.aura.macos.widgets"]
        try? enable.run()
        enable.waitUntilExit()
    }

    private static func reloadTimelines() {
        #if canImport(WidgetKit)
        if #available(macOS 14.0, *) {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }

    /// Whether the extension is present inside the running/installed app.
    static var isExtensionInstalled: Bool {
        if let appex = Bundle.main.builtInPlugInsURL?
            .appendingPathComponent("AuraWidgets.appex"),
           FileManager.default.fileExists(atPath: appex.path) {
            return true
        }
        let installedAppex = URL(fileURLWithPath: "/Applications/Aura.app/Contents/PlugIns/AuraWidgets.appex")
        return FileManager.default.fileExists(atPath: installedAppex.path)
    }
}
