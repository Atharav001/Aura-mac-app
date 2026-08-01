import WidgetKit
import SwiftUI
import AuraShared

struct TodoDesktopEntry: TimelineEntry {
    let date: Date
    let lists: [TodoList]
}

struct TodoDesktopProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodoDesktopEntry {
        TodoDesktopEntry(date: Date(), lists: [
            TodoList(name: "Work", colorHex: "5B8CFF", items: [TodoItem(title: "Sample task")], isPinnedVisible: true),
            TodoList(name: "Personal", colorHex: "34D399", items: [TodoItem(title: "Sample")], sortOrder: 1, isPinnedVisible: true)
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (TodoDesktopEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoDesktopEntry>) -> Void) {
        completion(Timeline(entries: [makeEntry()], policy: .after(Date().addingTimeInterval(12))))
    }

    private func makeEntry() -> TodoDesktopEntry {
        SharedDataStore.shared.reloadFromDisk()
        var lists = SharedDataStore.shared.visibleLists
        if lists.isEmpty { lists = SharedDataStore.shared.lists }
        return TodoDesktopEntry(date: Date(), lists: Array(lists.prefix(2)))
    }
}

struct TodoDesktopWidget: Widget {
    let kind = AuraConstants.todoWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodoDesktopProvider()) { entry in
            TodoDesktopWidgetView(entry: entry)
                // CRITICAL: WidgetKit cannot host a TextField. Any click opens Aura’s
                // floating To-Do editor where you can type for real.
                .widgetURL(WidgetDeepLink.openTodoPanel())
                .containerBackground(for: .widget) {
                    WidgetGlassBackground()
                }
        }
        .configurationDisplayName("Aura To-Do")
        .description("Click the widget to open Aura’s To-Do editor and type tasks. macOS does not allow typing inside WidgetKit itself.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

/// Desktop widget is a live preview. Typing happens in Aura (widgetURL / menu bar).
struct TodoDesktopWidgetView: View {
    let entry: TodoDesktopEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var lists: [TodoList] {
        Array(entry.lists.prefix(2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if lists.isEmpty {
                Text("Click to create lists & type tasks")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tertiaryText)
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
                                .padding(.vertical, 4)
                                .padding(.horizontal, 8)
                        }
                    }
                }
            }

            // Explicit CTA — whole widget is clickable via widgetURL
            HStack(spacing: 6) {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text("Click anywhere to type tasks in Aura")
                    .font(.system(size: 11, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.forward.app")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(accentBlue)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accentBlue.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(accentBlue.opacity(0.45), lineWidth: 1)
                    )
            )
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
            Text("Live")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(secondaryText)
        }
    }

    private var maxItems: Int {
        family == .systemMedium ? 4 : 7
    }

    private func listColumn(_ list: TodoList) -> some View {
        let items = Array(list.items.prefix(maxItems))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Capsule()
                    .fill(list.accentColor)
                    .frame(width: 4, height: 16)
                Text(list.name)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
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

            // Looks like a field — entire widget click opens real editor
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(list.accentColor)
                Text("Add to \(list.name)…")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tertiaryText)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(fieldFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(list.accentColor.opacity(0.4), lineWidth: 1)
                    )
            )

            if items.isEmpty {
                Text("No tasks yet")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tertiaryText)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 6) {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 12))
                            .foregroundStyle(item.isCompleted ? list.accentColor : tertiaryText)
                        Text(item.title)
                            .font(.system(size: 11))
                            .foregroundStyle(item.isCompleted ? tertiaryText : primaryText)
                            .strikethrough(item.isCompleted)
                            .lineLimit(2)
                    }
                    .padding(.vertical, 2)
                }
            }
            Spacer(minLength: 0)
        }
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
