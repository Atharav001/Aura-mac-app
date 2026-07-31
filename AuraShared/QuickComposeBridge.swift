import Foundation

/// Cross-process bridge: WidgetKit taps write a request → Aura shows a focused typing panel.
public enum QuickComposeBridge {
    public static let urlScheme = "aura"
    public static let pendingKey = "pendingQuickCompose"
    public static let darwinName = "com.aura.macos.quickCompose" as CFString

    public enum Action: String, Codable, Sendable {
        case addTask
        case renameTask
        case renameList
        case createList
        case customPomodoroMinutes
    }

    public struct Request: Codable, Equatable, Sendable {
        public var action: Action
        public var listID: UUID?
        public var taskID: UUID?
        public var placeholder: String
        public var seedText: String
        public var createdAt: Date

        public init(
            action: Action,
            listID: UUID? = nil,
            taskID: UUID? = nil,
            placeholder: String,
            seedText: String = "",
            createdAt: Date = Date()
        ) {
            self.action = action
            self.listID = listID
            self.taskID = taskID
            self.placeholder = placeholder
            self.seedText = seedText
            self.createdAt = createdAt
        }
    }

    public static func composeURL(listID: UUID?, placeholder: String = "Type a new task…") -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "action", value: Action.addTask.rawValue),
            URLQueryItem(name: "placeholder", value: placeholder)
        ]
        if let listID {
            items.append(URLQueryItem(name: "listID", value: listID.uuidString))
        }
        components.queryItems = items
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    public static func renameTaskURL(taskID: UUID, currentTitle: String) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        components.queryItems = [
            URLQueryItem(name: "action", value: Action.renameTask.rawValue),
            URLQueryItem(name: "taskID", value: taskID.uuidString),
            URLQueryItem(name: "seed", value: currentTitle),
            URLQueryItem(name: "placeholder", value: "Rename task")
        ]
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    public static func renameListURL(listID: UUID, currentName: String) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        components.queryItems = [
            URLQueryItem(name: "action", value: Action.renameList.rawValue),
            URLQueryItem(name: "listID", value: listID.uuidString),
            URLQueryItem(name: "seed", value: currentName),
            URLQueryItem(name: "placeholder", value: "Rename list")
        ]
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    public static func createListURL(placeholder: String = "Name your new list") -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        components.queryItems = [
            URLQueryItem(name: "action", value: Action.createList.rawValue),
            URLQueryItem(name: "placeholder", value: placeholder)
        ]
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    public static func pomodoroMinutesURL() -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        components.queryItems = [
            URLQueryItem(name: "action", value: Action.customPomodoroMinutes.rawValue),
            URLQueryItem(name: "placeholder", value: "Minutes (1–180)"),
            URLQueryItem(name: "seed", value: "\(SharedDataStore.shared.pomodoro.focusMinutes)")
        ]
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    public static func writePending(_ request: Request) {
        guard let data = try? JSONEncoder().encode(request) else { return }
        UserDefaults(suiteName: AuraConstants.appGroupID)?.set(data, forKey: pendingKey)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(darwinName),
            nil,
            nil,
            true
        )
    }

    public static func consumePending() -> Request? {
        let defaults = UserDefaults(suiteName: AuraConstants.appGroupID)
        guard let data = defaults?.data(forKey: pendingKey),
              let request = try? JSONDecoder().decode(Request.self, from: data)
        else { return nil }
        defaults?.removeObject(forKey: pendingKey)
        return request
    }

    public static func request(from url: URL) -> Request? {
        guard url.scheme == urlScheme else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        let action = Action(rawValue: value("action") ?? Action.addTask.rawValue) ?? .addTask
        return Request(
            action: action,
            listID: value("listID").flatMap(UUID.init(uuidString:)),
            taskID: value("taskID").flatMap(UUID.init(uuidString:)),
            placeholder: value("placeholder") ?? "Type here…",
            seedText: value("seed") ?? ""
        )
    }

    public static func enqueueAndOpen(_ request: Request) {
        writePending(request)
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        var items = [
            URLQueryItem(name: "action", value: request.action.rawValue),
            URLQueryItem(name: "placeholder", value: request.placeholder),
            URLQueryItem(name: "seed", value: request.seedText)
        ]
        if let listID = request.listID {
            items.append(URLQueryItem(name: "listID", value: listID.uuidString))
        }
        if let taskID = request.taskID {
            items.append(URLQueryItem(name: "taskID", value: taskID.uuidString))
        }
        components.queryItems = items
        if let url = components.url {
            // Best-effort open; Aura handles it if already running.
            #if os(macOS)
            // NSWorkspace isn't available in all extension contexts the same way;
            // callers in the widget use Link / OpenURLIntent instead.
            _ = url
            #endif
        }
    }
}
