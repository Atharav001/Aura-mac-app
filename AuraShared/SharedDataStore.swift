import Foundation
import os.log
#if canImport(AppKit)
import AppKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

private let sharedDataStoreLog = OSLog(subsystem: "com.aura.macos", category: "SharedDataStore")

private func auraWidgetSyncLog(_ message: String) {
    os_log("%{public}@", log: sharedDataStoreLog, type: .default, "[AuraWidgetSync] \(message)")
    print("[AuraWidgetSync] \(message)")
}

public struct AuraSharedPayload: Codable, Equatable, Sendable {
    public var lists: [TodoList]
    public var pomodoro: PomodoroSnapshot
    public var schemaVersion: Int
    /// Bumped on every save so deletes/edits win over stale higher item-count copies.
    public var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case lists, pomodoro, schemaVersion, updatedAt
    }

    public init(
        lists: [TodoList] = [],
        pomodoro: PomodoroSnapshot = PomodoroSnapshot(),
        schemaVersion: Int = 4,
        updatedAt: Date = Date()
    ) {
        self.lists = lists
        self.pomodoro = pomodoro
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lists = try container.decodeIfPresent([TodoList].self, forKey: .lists) ?? []
        pomodoro = try container.decodeIfPresent(PomodoroSnapshot.self, forKey: .pomodoro) ?? PomodoroSnapshot()
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
    }

    public static var `default`: AuraSharedPayload {
        let work = TodoList(name: "Work", colorHex: "5B8CFF", sortOrder: 0, isPinnedVisible: true)
        let personal = TodoList(name: "Personal", colorHex: "34D399", sortOrder: 1, isPinnedVisible: true)
        return AuraSharedPayload(lists: [work, personal], pomodoro: PomodoroSnapshot(), schemaVersion: 4)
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
        return shared.lock.withLock { shared.payload }
    }

    // MARK: - Persistence

    private func persistAndNotify(todos: Bool, pomodoro: Bool) {
        // 1) Flush all shared storage first (App Group JSON + suite UserDefaults).
        save()
        postDarwinNotification()
        // 2) Notify in-process UI, then defer WidgetKit reload one runloop tick
        //    so the extension never races an incomplete disk/UD flush.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: AuraConstants.NotificationName.sharedStoreDidChange, object: nil)
            if todos {
                NotificationCenter.default.post(name: AuraConstants.NotificationName.todoDataDidChange, object: nil)
            }
            if pomodoro {
                NotificationCenter.default.post(name: AuraConstants.NotificationName.pomodoroDataDidChange, object: nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.reloadWidgets()
            }
        }
    }

    private func save() {
        let data: Data?
        let listSummary: String
        lock.lock()
        payload.updatedAt = Date()
        listSummary = payload.lists.map { "\($0.name):\($0.items.count)" }.joined(separator: ", ")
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
            // Extra flush so the widget extension sees the suite write immediately.
            CFPreferencesAppSynchronize(AuraConstants.appGroupID as CFString)
        }

        let jsonPaths = writeURLs().map(\.path).joined(separator: " | ")
        auraWidgetSyncLog("save lists=[\(listSummary)] jsonPaths=[\(jsonPaths)]")

        if let defaults = UserDefaults(suiteName: AuraConstants.appGroupID),
           let udData = defaults.data(forKey: "payload"),
           let decoded = try? decoder.decode(AuraSharedPayload.self, from: udData) {
            let udSummary = decoded.lists.map { "\($0.name):\($0.items.count)" }.joined(separator: ", ")
            auraWidgetSyncLog("save UserDefaults suite=\(AuraConstants.appGroupID) lists=[\(udSummary)]")
        } else {
            auraWidgetSyncLog("save UserDefaults suite=\(AuraConstants.appGroupID) payload=unavailable")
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
        // Prefer newest save timestamp so deletes win over stale higher-count copies.
        if decoded.updatedAt > .distantPast {
            return decoded.updatedAt.timeIntervalSince1970
        }
        let latestItem = decoded.lists.flatMap(\.items).map(\.createdAt).max()?.timeIntervalSince1970 ?? 0
        let pomodoro = decoded.pomodoro.updatedAt.timeIntervalSince1970
        return max(latestItem, pomodoro)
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

        // Widget extensions: prefer App Group UserDefaults first — containerURL can
        // fail under ad-hoc signing while suite defaults still resolve.
        if isWidgetExtension,
           let defaults = UserDefaults(suiteName: AuraConstants.appGroupID),
           let decoded = decodePayload(from: defaults) {
            consider(decoded)
        }

        // App Group JSON — API path + explicit /Users/$USER group-container path.
        for url in appGroupDataURLs() {
            if let decoded = decodePayload(at: url) { consider(decoded) }
        }

        // App Group UserDefaults mirror (main app + fallback if widget order skipped).
        if let defaults = UserDefaults(suiteName: AuraConstants.appGroupID),
           let decoded = decodePayload(from: defaults) {
            consider(decoded)
        }

        // Preferences plist written by the suite (readable even when suiteName is flaky).
        for url in appGroupPreferencesPayloadURLs() {
            if let decoded = decodePayloadFromPreferencesPlist(at: url) {
                consider(decoded)
            }
        }

        // Main-app sandbox backup only — never the widget's stale local copy.
        if isMainAppApplicationSupport,
           let decoded = decodePayload(at: applicationSupportURL()) {
            consider(decoded)
        }

        if let best {
            let currentUpdated = lock.withLock { payload.updatedAt }
            // Never replace in-memory state with an older on-disk snapshot (delete resurrection).
            if best.updatedAt.timeIntervalSince1970 < currentUpdated.timeIntervalSince1970,
               currentUpdated.timeIntervalSince1970 > Date.distantPast.timeIntervalSince1970 {
                auraWidgetSyncLog("load skipped older disk payload disk=\(best.updatedAt) memory=\(currentUpdated)")
                return
            }
            applyLoadedPayload(best)
            let summary = best.lists.map { "\($0.name):\($0.items.count)" }.joined(separator: ", ")
            auraWidgetSyncLog("load chose lists=[\(summary)] widgetExt=\(isWidgetExtension)")
        } else {
            auraWidgetSyncLog("load found no valid payload widgetExt=\(isWidgetExtension)")
        }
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

    /// Suite preferences plists that mirror UserDefaults(suiteName:) on disk.
    private func appGroupPreferencesPayloadURLs() -> [URL] {
        let userRoot = URL(fileURLWithPath: "/Users/\(NSUserName())", isDirectory: true)
        let fromUser = userRoot.appendingPathComponent(
            "Library/Group Containers/\(AuraConstants.appGroupID)/Library/Preferences/\(AuraConstants.appGroupID).plist"
        )
        var urls = [fromUser]
        if let api = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AuraConstants.appGroupID)?
            .appendingPathComponent("Library/Preferences/\(AuraConstants.appGroupID).plist") {
            if !urls.contains(api) { urls.insert(api, at: 0) }
        }
        return urls
    }

    private func decodePayloadFromPreferencesPlist(at url: URL) -> AuraSharedPayload? {
        guard let plist = NSDictionary(contentsOf: url),
              let data = plist["payload"] as? Data
        else { return nil }
        guard let decoded = try? decoder.decode(AuraSharedPayload.self, from: data),
              isValidPayload(decoded)
        else { return nil }
        return decoded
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
            // Menu-bar (LSUIElement) apps need a brief activation so WidgetKit
            // treats reloads as foreground / unbudgeted when possible.
            #if canImport(AppKit)
            if !isWidgetExtension, NSApp != nil {
                NSApp.activate(ignoringOtherApps: false)
            }
            #endif

            auraWidgetSyncLog("reloadWidgets requested")

            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let configs):
                    let kinds = Array(Set(configs.map(\.kind))).sorted()
                    auraWidgetSyncLog("reloadWidgets getCurrentConfigurations kinds=[\(kinds.joined(separator: ", "))] count=\(configs.count)")
                    for kind in kinds {
                        WidgetCenter.shared.reloadTimelines(ofKind: kind)
                    }
                case .failure(let error):
                    auraWidgetSyncLog("reloadWidgets getCurrentConfigurations failed: \(error.localizedDescription)")
                }

                // Always bounce the known kinds + all timelines as a safety net.
                WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
                WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.pomodoroWidgetKind)
                WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v2")
                WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v3")
                WidgetCenter.shared.reloadTimelines(ofKind: "com.aura.macos.widgets.todo.v4")
                WidgetCenter.shared.reloadAllTimelines()
                auraWidgetSyncLog("reloadWidgets fired kind reloads + reloadAllTimelines")
            }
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
