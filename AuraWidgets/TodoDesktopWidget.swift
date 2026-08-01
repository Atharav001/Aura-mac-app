import WidgetKit
import SwiftUI
import AppIntents
import AuraShared

struct TodoDesktopEntry: TimelineEntry {
    let date: Date
    let lists: [TodoList]
}

struct TodoDesktopProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodoDesktopEntry {
        let a = TodoList(name: "Work", colorHex: "5B8CFF", items: [
            TodoItem(title: "Ship Aura widgets"),
            TodoItem(title: "Review PRs")
        ], isPinnedVisible: true)
        let b = TodoList(name: "Personal", colorHex: "34D399", items: [
            TodoItem(title: "Groceries"),
            TodoItem(title: "Call home")
        ], sortOrder: 1, isPinnedVisible: true)
        return TodoDesktopEntry(date: Date(), lists: [a, b])
    }

    func getSnapshot(in context: Context, completion: @escaping (TodoDesktopEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoDesktopEntry>) -> Void) {
        completion(Timeline(entries: [makeEntry()], policy: .after(Date().addingTimeInterval(15))))
    }

    private func makeEntry() -> TodoDesktopEntry {
        SharedDataStore.shared.reloadFromDisk()
        var lists = SharedDataStore.shared.visibleLists
        if lists.isEmpty { lists = SharedDataStore.shared.lists }
        return TodoDesktopEntry(date: Date(), lists: Array(lists.prefix(3)))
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
        .description("Two lists side by side — tap a list name to rename, tap Add to type a task.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct TodoDesktopWidgetView: View {
    let entry: TodoDesktopEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            columns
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
            Spacer()
            Button(intent: CreateTodoListIntent()) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(secondaryText)
            }
            .buttonStyle(.plain)
            .help("New list")
        }
    }

    @ViewBuilder
    private var columns: some View {
        let lists = displayedLists
        if lists.isEmpty {
            Spacer()
            VStack(spacing: 8) {
                Text("No lists yet")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tertiaryText)
                Button(intent: CreateTodoListIntent()) {
                    Label("Create a list", systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentBlue)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            Spacer()
        } else if lists.count == 1 {
            listColumn(lists[0])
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
                            .padding(.horizontal, 7)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var displayedLists: [TodoList] {
        switch family {
        case .systemSmall: return Array(entry.lists.prefix(1))
        case .systemMedium: return Array(entry.lists.prefix(2))
        default: return Array(entry.lists.prefix(3))
        }
    }

    private var maxItems: Int {
        switch family {
        case .systemSmall: return 5
        case .systemMedium: return 5
        case .systemLarge: return 8
        default: return 10
        }
    }

    private func listColumn(_ list: TodoList) -> some View {
        let items = Array(list.items.prefix(maxItems))
        let hasCompleted = list.items.contains(where: \.isCompleted)

        return VStack(alignment: .leading, spacing: 6) {
            // Editable list name
            HStack(spacing: 6) {
                Capsule()
                    .fill(list.accentColor)
                    .frame(width: 3, height: 13)

                Button(intent: RenameTodoListIntent(listID: list.id, currentName: list.name)) {
                    HStack(spacing: 4) {
                        Text(list.name)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Image(systemName: "pencil")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(secondaryText)
                    }
                }
                .buttonStyle(.plain)
                .help("Rename \(list.name)")

                Spacer(minLength: 0)

                Text("\(list.incompleteCount)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(list.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(list.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)))
            }

            // Per-list add field (opens Aura typing panel)
            Button(intent: AddTodoIntent(listID: list.id, listName: list.name)) {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(list.accentColor)
                    Text("Add to \(list.name)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tertiaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(fieldFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(list.accentColor.opacity(0.45), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)

            if items.isEmpty {
                Text("No tasks yet")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tertiaryText)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { item in
                        taskRow(item, accent: list.accentColor)
                    }
                }
                Spacer(minLength: 0)
            }

            if hasCompleted {
                Button(intent: ClearCompletedTodoIntent(listID: list.id)) {
                    Text("Clear done")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(secondaryText)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func taskRow(_ item: TodoItem, accent: Color) -> some View {
        HStack(spacing: 6) {
            Button(intent: ToggleTodoIntent(taskID: item.id)) {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(item.isCompleted ? accent : tertiaryText)
            }
            .buttonStyle(.plain)

            Button(intent: RenameTodoIntent(taskID: item.id, currentTitle: item.title)) {
                Text(item.title)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(item.isCompleted ? tertiaryText : primaryText)
                    .strikethrough(item.isCompleted, color: tertiaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button(intent: DeleteTodoIntent(taskID: item.id)) {
                Image(systemName: "trash")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.red.opacity(0.55))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(rowFill)
        )
    }

    private var primaryText: Color {
        colorScheme == .dark ? .white.opacity(0.92) : .black.opacity(0.88)
    }
    private var secondaryText: Color {
        colorScheme == .dark ? .white.opacity(0.55) : .black.opacity(0.5)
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
    private var fieldFill: Color {
        colorScheme == .dark ? .white.opacity(0.08) : .white.opacity(0.7)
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
