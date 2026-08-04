import WidgetKit
import SwiftUI
import AppIntents
import os.log
import AuraShared

private let todoWidgetLog = OSLog(subsystem: "com.aura.macos", category: "TodoWidget")

private func auraWidgetSyncLog(_ message: String) {
    os_log("%{public}@", log: todoWidgetLog, type: .default, "[AuraWidgetSync] \(message)")
    print("[AuraWidgetSync] \(message)")
}

struct TodoDesktopEntry: TimelineEntry {
    let date: Date
    let lists: [TodoList]
}

struct TodoDesktopProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodoDesktopEntry {
        TodoDesktopEntry(date: Date(), lists: [
            TodoList(name: "Work", colorHex: "5B8CFF", items: [
                TodoItem(title: "Ship widgets")
            ], isPinnedVisible: true),
            TodoList(name: "Personal", colorHex: "34D399", items: [
                TodoItem(title: "Groceries")
            ], sortOrder: 1, isPinnedVisible: true)
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (TodoDesktopEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoDesktopEntry>) -> Void) {
        // Short refresh window so desktop widgets catch menu/overlay edits quickly
        // even if a reloadTimelines call is coalesced by WidgetKit.
        // Keep this as a safety net only — primary updates come from reloadTimelines.
        let entry = makeEntry()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(5))))
    }

    private func makeEntry() -> TodoDesktopEntry {
        let payload = SharedDataStore.readFreshPayload()
        let listSummary = payload.lists.map { "\($0.name):\($0.items.count)" }.joined(separator: ", ")
        let itemTotal = payload.lists.reduce(0) { $0 + $1.items.count }
        auraWidgetSyncLog("makeEntry readFreshPayload lists=[\(listSummary)] totalLists=\(payload.lists.count) totalItems=\(itemTotal)")
        var lists = payload.lists.filter(\.isPinnedVisible)
        if lists.isEmpty { lists = payload.lists }
        // Prefer lists that actually have tasks when pins are empty copies.
        if lists.allSatisfy({ $0.items.isEmpty }), payload.lists.contains(where: { !$0.items.isEmpty }) {
            lists = Array(payload.lists.sorted { $0.sortOrder < $1.sortOrder }.prefix(2))
        }
        return TodoDesktopEntry(date: Date(), lists: Array(lists.prefix(2)))
    }
}

struct TodoDesktopWidget: Widget {
    let kind = AuraConstants.todoWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodoDesktopProvider()) { entry in
            TodoDesktopWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetGlassBackground()
                }
        }
        .configurationDisplayName("Aura To-Do")
        .description("Complete or delete tasks here. Add & rename in Aura’s menu bar or floating editor.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct TodoDesktopWidgetView: View {
    let entry: TodoDesktopEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var lists: [TodoList] { Array(entry.lists.prefix(2)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if lists.isEmpty {
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Text("No lists yet")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tertiaryText)
                    Link(destination: WidgetDeepLink.openTodoPanel()) {
                        Text("Open editor")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accentBlue)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                        listColumn(list)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        if index < lists.count - 1 {
                            Rectangle()
                                .fill(dividerColor)
                                .frame(width: 1)
                                .padding(.vertical, 2)
                                .padding(.horizontal, 8)
                        }
                    }
                }
            }
        }
        .padding(12)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accentBlue)
            Text("Aura To-Do")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(primaryText)
            Spacer(minLength: 0)
            Link(destination: WidgetDeepLink.openTodoPanel()) {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Edit")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(accentBlue)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(accentBlue.opacity(0.14)))
            }
        }
    }

    private var maxItems: Int {
        switch family {
        case .systemMedium: return 5
        case .systemLarge: return 8
        default: return 10
        }
    }

    private func listColumn(_ list: TodoList) -> some View {
        let items = Array(list.sortedItems(showCompleted: true).prefix(maxItems))

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Capsule()
                    .fill(list.accentColor)
                    .frame(width: 3, height: 14)
                Text(list.name)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(list.incompleteCount)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(list.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(list.accentColor.opacity(0.16)))
            }

            if items.isEmpty {
                Text("No tasks")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tertiaryText)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(items) { item in
                        taskRow(item, accent: list.accentColor)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func taskRow(_ item: TodoItem, accent: Color) -> some View {
        HStack(spacing: 6) {
            // Complete / uncomplete
            Button(intent: ToggleTodoIntent(taskID: item.id)) {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(item.isCompleted ? accent : tertiaryText)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(intent: StarTodoIntent(taskID: item.id)) {
                Image(systemName: item.isStarred ? "star.fill" : "star")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(item.isStarred ? Color(red: 1.0, green: 0.78, blue: 0.2) : tertiaryText.opacity(0.45))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(item.title)
                .font(.system(size: 11, weight: item.isStarred ? .semibold : .regular))
                .foregroundStyle(item.isCompleted ? tertiaryText : primaryText)
                .strikethrough(item.isCompleted, color: tertiaryText)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Delete
            Button(intent: DeleteTodoIntent(taskID: item.id)) {
                Image(systemName: "trash")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.red.opacity(0.55))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(rowFill)
        )
    }

    private var primaryText: Color {
        colorScheme == .dark ? .white.opacity(0.92) : .black.opacity(0.88)
    }
    private var tertiaryText: Color {
        colorScheme == .dark ? .white.opacity(0.35) : .black.opacity(0.35)
    }
    private var dividerColor: Color {
        colorScheme == .dark ? .white.opacity(0.12) : .black.opacity(0.08)
    }
    private var rowFill: Color {
        colorScheme == .dark ? .white.opacity(0.07) : .white.opacity(0.55)
    }
    private var accentBlue: Color { Color(red: 0.35, green: 0.55, blue: 1.0) }
}

struct WidgetGlassBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if colorScheme == .dark {
                Color.black.opacity(0.28)
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.12),
                        Color(red: 0.30, green: 0.50, blue: 0.95).opacity(0.16),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                Color.white.opacity(0.35)
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.85),
                        Color(red: 0.78, green: 0.88, blue: 1.0).opacity(0.55),
                        Color.white.opacity(0.25)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}
