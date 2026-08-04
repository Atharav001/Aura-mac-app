import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct AuraSharedPayload: Codable, Equatable, Sendable {
    public var lists: [TodoList]
    public var pomodoro: PomodoroSnapshot
    public var schemaVersion: Int

    public init(
        lists: [TodoList] = [],
        pomodoro: PomodoroSnapshot = PomodoroSnapshot(),
        schemaVersion: Int = 4
    ) {
        self.lists = lists
        self.pomodoro = pomodoro
        self.schemaVersion = schemaVersion
    }

    public static var `default`: AuraSharedPayload {
        let work = TodoList(name: "Work", colorHex: "5B8CFF", sortOrder: 0, isPinnedVisible: true)
        let personal = TodoList(name: "Personal", colorHex: "34D399", sortOrder: 1, isPinnedVisible: true)
        return AuraSharedPayload(lists: [work, personal], pomodoro: PomodoroSnapshot(), schemaVersion: 3)
    }
}

/// Cross-process store for the main app, floating overlays, and WidgetKit.
public final class SharedDataStore: @unchecked Sendable {
    public static let shared = SharedDataStore()

    private let lock = NSLock()
    private var payload: AuraSharedPayload
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private init() {
        payload = .default
        load()
    }

    public var lists: [TodoList] {
        get { lock.withLock { payload.lists.sorted { $0.sortOrder < $1.sortOrder } } }
        set {
            lock.withLock { payload.lists = newValue }
            persistAndNotify(todos: true, pomodoro: false)
        }
    }

    public var visibleLists: [TodoList] {
        lists.filter(\.isPinnedVisible)
    }

    public var pomodoro: PomodoroSnapshot {
        get { lock.withLock { payload.pomodoro } }
        set {
            lock.withLock {
                var next = newValue
                next.updatedAt = Date()
                payload.pomodoro = next
            }
            persistAndNotify(todos: false, pomodoro: true)
        }
    }

    public func updateLists(_ transform: (inout [TodoList]) -> Void) {
        lock.withLock {
            transform(&payload.lists)
        }
        persistAndNotify(todos: true, pomodoro: false)
    }

    public func updatePomodoro(_ transform: (inout PomodoroSnapshot) -> Void) {
        lock.withLock {
            transform(&payload.pomodoro)
            payload.pomodoro.updatedAt = Date()
        }
        persistAndNotify(todos: false, pomodoro: true)
    }

    public func replace(payload newPayload: AuraSharedPayload) {
        lock.withLock { payload = newPayload }
        persistAndNotify(todos: true, pomodoro: true)
    }

    public func reloadFromDisk() {
        load()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: AuraConstants.NotificationName.sharedStoreDidChange, object: nil)
            NotificationCenter.default.post(name: AuraConstants.NotificationName.todoDataDidChange, object: nil)
            NotificationCenter.default.post(name: AuraConstants.NotificationName.pomodoroDataDidChange, object: nil)
        }
    }

    /// Reads the freshest payload from every shared location (for WidgetKit timelines).
    public static func readFreshPayload() -> AuraSharedPayload {
        shared.reloadFromDisk()
        return AuraSharedPayload(lists: shared.lists, pomodoro: shared.pomodoro)
    }

    // MARK: - Persistence

    private func persistAndNotify(todos: Bool, pomodoro: Bool) {
        save()
        postDarwinNotification()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: AuraConstants.NotificationName.sharedStoreDidChange, object: nil)
            if todos {
                NotificationCenter.default.post(name: AuraConstants.NotificationName.todoDataDidChange, object: nil)
            }
            if pomodoro {
                NotificationCenter.default.post(name: AuraConstants.NotificationName.pomodoroDataDidChange, object: nil)
            }
        }
        reloadWidgets()
    }

    private func save() {
        let data: Data?
        lock.lock()
        data = try? encoder.encode(payload)
        lock.unlock()
        guard let data else { return }

        if appGroupURL() == nil {
            #if DEBUG
            print("[SharedDataStore] App Group container unavailable — WidgetKit may not see updates.")
            #endif
        }

        for url in writeURLs() {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: url, options: .atomic)
            } catch {
                #if DEBUG
                print("[SharedDataStore] Failed to write \(url.path): \(error.localizedDescription)")
                #endif
            }
        }

        if let defaults = UserDefaults(suiteName: AuraConstants.appGroupID) {
            defaults.set(data, forKey: "payload")
            defaults.synchronize()
        }
    }

    private var isWidgetExtension: Bool {
        if Bundle.main.bundleURL.pathExtension == "appex" { return true }
        // SharedDataStore lives in AuraShared.framework; Bundle.main is the framework, not the appex.
        return Bundle.allBundles.contains { $0.bundleURL.pathExtension == "appex" }
            || Bundle.main.bundleIdentifier?.contains(".widgets") == true
    }

    /// True only for the main Aura app sandbox — never the widget's isolated container.
    private var isMainAppApplicationSupport: Bool {
        let path = applicationSupportURL().path
        return path.contains("/com.aura.macos/Data/") && !path.contains("com.aura.macos.widgets")
    }

    private func payloadFreshness(_ decoded: AuraSharedPayload) -> TimeInterval {
        let itemCount = decoded.lists.reduce(0) { $0 + $1.items.count }
        let latestItem = decoded.lists.flatMap(\.items).map(\.createdAt).max()?.timeIntervalSince1970 ?? 0
        let pomodoro = decoded.pomodoro.updatedAt.timeIntervalSince1970
        // Prefer payloads with more tasks; tie-break with newest edit time.
        return TimeInterval(itemCount) * 1_000_000_000 + max(latestItem, pomodoro)
    }

    private func decodePayload(at url: URL) -> AuraSharedPayload? {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? decoder.decode(AuraSharedPayload.self, from: data),
              isValidPayload(decoded)
        else { return nil }
        return decoded
    }

    private func decodePayload(from defaults: UserDefaults) -> AuraSharedPayload? {
        guard let data = defaults.data(forKey: "payload"),
              let decoded = try? decoder.decode(AuraSharedPayload.self, from: data),
              isValidPayload(decoded)
        else { return nil }
        return decoded
    }

    private func applyLoadedPayload(_ decoded: AuraSharedPayload) {
        let before = decoded.schemaVersion
        lock.withLock { payload = normalized(decoded) }
        if payload.schemaVersion != before { save() }
    }

    private func load() {
        var best: AuraSharedPayload?
        var bestScore: TimeInterval = -1

        func consider(_ decoded: AuraSharedPayload) {
            let score = payloadFreshness(decoded)
            if score > bestScore {
                bestScore = score
                best = decoded
            }
        }

        // App Group JSON — try API path plus explicit group-container path (WidgetKit/ad-hoc).
        for url in appGroupDataURLs() {
            if let decoded = decodePayload(at: url) { consider(decoded) }
        }

        // App Group UserDefaults mirror written on every save.
        if let defaults = UserDefaults(suiteName: AuraConstants.appGroupID),
           let decoded = decodePayload(from: defaults) {
            consider(decoded)
        }

        // Main-app sandbox backup only — never the widget's stale local copy.
        if isMainAppApplicationSupport,
           let decoded = decodePayload(at: applicationSupportURL()) {
            consider(decoded)
        }

        if let best { applyLoadedPayload(best) }
    }

    private func isValidPayload(_ decoded: AuraSharedPayload) -> Bool {
        !decoded.lists.isEmpty || decoded.schemaVersion >= 2
    }

    private func normalized(_ decoded: AuraSharedPayload) -> AuraSharedPayload {
        var next = decoded
        if next.lists.isEmpty {
            next.lists = AuraSharedPayload.default.lists
        }
        // Migrate single “Inbox” installs to two named columns (Work + Personal).
        if next.schemaVersion < 3, next.lists.count == 1, next.lists[0].name == "Inbox" {
            next.lists[0].name = "Work"
            next.lists[0].isPinnedVisible = true
            next.lists.append(
                TodoList(name: "Personal", colorHex: "34D399", sortOrder: 1, isPinnedVisible: true)
            )
            next.schemaVersion = 3
        } else if next.schemaVersion < 3 {
            next.schemaVersion = 3
        }

        // Rename generic list titles and ensure two pinned columns for the desktop widget.
        if next.schemaVersion < 4 {
            let generic = Set(["General", "Inbox", "List", "Tasks", "Todo"])
            let sorted = next.lists.sorted { $0.sortOrder < $1.sortOrder }
            if sorted.count == 1, generic.contains(sorted[0].name) {
                if let i = next.lists.firstIndex(where: { $0.id == sorted[0].id }) {
                    next.lists[i].name = "Work"
                    next.lists[i].isPinnedVisible = true
                }
                next.lists.append(
                    TodoList(name: "Personal", colorHex: "34D399", sortOrder: 1, isPinnedVisible: true)
                )
            } else {
                for (offset, list) in sorted.enumerated() {
                    guard generic.contains(list.name),
                          let i = next.lists.firstIndex(where: { $0.id == list.id })
                    else { continue }
                    next.lists[i].name = offset == 0 ? "Work" : "Personal"
                    next.lists[i].isPinnedVisible = true
                }
            }
            next.schemaVersion = 4
        }

        // Ensure at least one list is visible for multi-list widgets.
        if !next.lists.contains(where: \.isPinnedVisible) {
            next.lists[0].isPinnedVisible = true
        }
        // Medium desktop widget needs two pinned columns when two+ lists exist.
        let pinned = next.lists.filter(\.isPinnedVisible).count
        if next.lists.count >= 2, pinned < 2 {
            for index in next.lists.indices where !next.lists[index].isPinnedVisible {
                next.lists[index].isPinnedVisible = true
                if next.lists.filter(\.isPinnedVisible).count >= 2 { break }
            }
        }
        return next
    }

    private func appGroupURL() -> URL? {
        appGroupDataURLs().first
    }

    /// All plausible on-disk locations for the shared JSON payload.
    private func appGroupDataURLs() -> [URL] {
        var urls: [URL] = []
        if let api = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AuraConstants.appGroupID)?
            .appendingPathComponent(AuraConstants.dataFileName) {
            urls.append(api)
        }

        // Sandbox `$HOME` often points at an appex container; app-group storage lives under
        // the real user Library regardless, and the entitlement grants access there.
        let userRoot = URL(fileURLWithPath: "/Users/\(NSUserName())", isDirectory: true)
        let groupFile = userRoot
            .appendingPathComponent("Library/Group Containers/\(AuraConstants.appGroupID)/\(AuraConstants.dataFileName)")
        if !urls.contains(groupFile) { urls.append(groupFile) }

        let homeRoot = FileManager.default.homeDirectoryForCurrentUser
        let homeGroupFile = homeRoot
            .appendingPathComponent("Library/Group Containers/\(AuraConstants.appGroupID)/\(AuraConstants.dataFileName)")
        if !urls.contains(homeGroupFile) { urls.append(homeGroupFile) }

        return urls
    }

    private func applicationSupportURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Aura", isDirectory: true)
        return dir.appendingPathComponent(AuraConstants.dataFileName)
    }

    private func writeURLs() -> [URL] {
        var urls = appGroupDataURLs()
        if isMainAppApplicationSupport {
            urls.append(applicationSupportURL())
        }
        return urls
    }

    private func postDarwinNotification() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(AuraConstants.darwinNotifyName),
            nil,
            nil,
            true
        )
    }

    private func reloadWidgets() {
        #if canImport(WidgetKit)
        if #available(macOS 14.0, *) {
            WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
            WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.pomodoroWidgetKind)
            // Also bounce older kind IDs so stale desktop widgets refresh.
            WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo")
            WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v2")
            WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v3")
            WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v4")
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }
}

// MARK: - Todo mutations used by App Intents + UI

public extension SharedDataStore {
    @discardableResult
    func addItem(title: String, toListID listID: UUID?) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var didAdd = false
        updateLists { lists in
            guard !lists.isEmpty else { return }
            let targetID = listID ?? lists.first(where: \.isPinnedVisible)?.id ?? lists[0].id
            guard let index = lists.firstIndex(where: { $0.id == targetID }) else { return }
            if !lists[index].isPinnedVisible {
                lists[index].isPinnedVisible = true
            }
            var item = TodoItem(title: trimmed, listID: targetID)
            item.listID = targetID
            lists[index].items.insert(item, at: 0)
            didAdd = true
        }
        return didAdd
    }

    func toggleItem(id: UUID) {
        updateLists { lists in
            for listIndex in lists.indices {
                if let itemIndex = lists[listIndex].items.firstIndex(where: { $0.id == id }) {
                    lists[listIndex].items[itemIndex].isCompleted.toggle()
                    return
                }
            }
        }
    }

    func deleteItem(id: UUID) {
        updateLists { lists in
            for listIndex in lists.indices {
                lists[listIndex].items.removeAll { $0.id == id }
            }
        }
    }

    func renameItem(id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updateLists { lists in
            for listIndex in lists.indices {
                if let itemIndex = lists[listIndex].items.firstIndex(where: { $0.id == id }) {
                    lists[listIndex].items[itemIndex].title = trimmed
                    return
                }
            }
        }
    }

    func toggleStarItem(id: UUID) {
        updateLists { lists in
            for listIndex in lists.indices {
                if let itemIndex = lists[listIndex].items.firstIndex(where: { $0.id == id }) {
                    lists[listIndex].items[itemIndex].isStarred.toggle()
                    return
                }
            }
        }
    }

    func addList(name: String) -> UUID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "List" : trimmed
        var newID = UUID()
        updateLists { lists in
            let list = TodoList(
                name: finalName,
                colorHex: TodoListPalette.nextColor(after: lists),
                sortOrder: (lists.map(\.sortOrder).max() ?? -1) + 1,
                isPinnedVisible: true
            )
            newID = list.id
            lists.append(list)
        }
        return newID
    }

    func deleteList(id: UUID) {
        updateLists { lists in
            guard lists.count > 1 else { return }
            lists.removeAll { $0.id == id }
            if !lists.contains(where: \.isPinnedVisible) {
                lists[0].isPinnedVisible = true
            }
        }
    }

    func renameList(id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updateLists { lists in
            guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
            lists[index].name = trimmed
        }
    }

    func setListVisible(id: UUID, visible: Bool) {
        updateLists { lists in
            guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
            lists[index].isPinnedVisible = visible
            if !lists.contains(where: \.isPinnedVisible) {
                lists[index].isPinnedVisible = true
            }
        }
    }
}
