import Foundation
import AppKit
#if canImport(WidgetKit)
import WidgetKit
#endif

enum WidgetRegistrar {
    /// Registers `AuraWidgets.appex` with PluginKit and reloads timelines.
    static func registerEmbeddedWidgets() {
        guard let appex = Bundle.main.builtInPlugInsURL?
            .appendingPathComponent("AuraWidgets.appex"),
              FileManager.default.fileExists(atPath: appex.path)
        else {
            // Also try /Applications install path when running from /tmp
            let alt = URL(fileURLWithPath: "/Applications/Aura.app/Contents/PlugIns/AuraWidgets.appex")
            if FileManager.default.fileExists(atPath: alt.path) {
                runPluginKit(appexPath: alt.path)
            }
            reloadTimelines()
            return
        }

        runPluginKit(appexPath: appex.path)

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
        return FileManager.default.fileExists(
            atPath: "/Applications/Aura.app/Contents/PlugIns/AuraWidgets.appex"
        )
    }
}
