import Foundation

/// Cross-process bridge: WidgetKit taps write a request → Aura shows a focused typing panel.
public enum QuickComposeBridge {
    public static let urlScheme = "aura"
    public static let pendingKey = "pendingQuickCompose"
    public static let pendingFileName = "pending_quick_compose.json"
    public static let darwinName = "com.aura.macos.quickCompose" as CFString
    public static let distributedName = Notification.Name("com.aura.macos.quickCompose")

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
        url(
            action: .addTask,
            listID: listID,
            placeholder: placeholder
        )
    }

    public static func renameTaskURL(taskID: UUID, currentTitle: String) -> URL {
        url(
            action: .renameTask,
            taskID: taskID,
            placeholder: "Rename task",
            seed: currentTitle
        )
    }

    public static func renameListURL(listID: UUID, currentName: String) -> URL {
        url(
            action: .renameList,
            listID: listID,
            placeholder: "Rename list",
            seed: currentName
        )
    }

    public static func createListURL(placeholder: String = "Name your new list") -> URL {
        url(action: .createList, placeholder: placeholder)
    }

    public static func pomodoroMinutesURL() -> URL {
        url(
            action: .customPomodoroMinutes,
            placeholder: "Minutes (1–180)",
            seed: "\(SharedDataStore.shared.pomodoro.focusMinutes)"
        )
    }

    public static func url(
        action: Action,
        listID: UUID? = nil,
        taskID: UUID? = nil,
        placeholder: String,
        seed: String = ""
    ) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "compose"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "action", value: action.rawValue),
            URLQueryItem(name: "placeholder", value: placeholder),
            URLQueryItem(name: "seed", value: seed)
        ]
        if let listID {
            items.append(URLQueryItem(name: "listID", value: listID.uuidString))
        }
        if let taskID {
            items.append(URLQueryItem(name: "taskID", value: taskID.uuidString))
        }
        components.queryItems = items
        return components.url ?? URL(string: "\(urlScheme)://compose")!
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    public static func writePending(_ request: Request) {
        guard let data = try? encoder.encode(request) else { return }

        // File in App Group — most reliable shared IPC for sandboxed app + appex.
        if let fileURL = pendingFileURL() {
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: fileURL, options: .atomic)
        }

        UserDefaults(suiteName: AuraConstants.appGroupID)?.set(data, forKey: pendingKey)
        UserDefaults(suiteName: AuraConstants.appGroupID)?.synchronize()

        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(darwinName),
            nil,
            nil,
            true
        )

        DistributedNotificationCenter.default().postNotificationName(
            distributedName,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    public static func consumePending() -> Request? {
        // Prefer file (written by widget intent).
        if let fileURL = pendingFileURL(),
           let data = try? Data(contentsOf: fileURL),
           let request = decodeRequest(from: data) {
            try? FileManager.default.removeItem(at: fileURL)
            UserDefaults(suiteName: AuraConstants.appGroupID)?.removeObject(forKey: pendingKey)
            // Ignore stale requests older than 2 minutes.
            if Date().timeIntervalSince(request.createdAt) < 120 {
                return request
            }
        }

        let defaults = UserDefaults(suiteName: AuraConstants.appGroupID)
        guard let data = defaults?.data(forKey: pendingKey),
              let request = decodeRequest(from: data)
        else { return nil }
        defaults?.removeObject(forKey: pendingKey)
        if Date().timeIntervalSince(request.createdAt) < 120 {
            return request
        }
        return nil
    }

    private static func decodeRequest(from data: Data) -> Request? {
        if let request = try? decoder.decode(Request.self, from: data) {
            return request
        }
        // Fallback for default Date encoding (seconds since reference date).
        let legacy = JSONDecoder()
        return try? legacy.decode(Request.self, from: data)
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

    public static func pendingFileURL() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AuraConstants.appGroupID)?
            .appendingPathComponent(pendingFileName)
    }
}
