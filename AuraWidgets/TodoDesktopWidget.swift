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
        TodoDesktopEntry(date: Date(), lists: AuraSharedPayload.default.lists)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodoDesktopEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoDesktopEntry>) -> Void) {
        let entry = makeEntry()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(60))))
    }

    private func makeEntry() -> TodoDesktopEntry {
        SharedDataStore.shared.reloadFromDisk()
        let lists = SharedDataStore.shared.visibleLists
        return TodoDesktopEntry(
            date: Date(),
            lists: lists.isEmpty ? SharedDataStore.shared.lists : lists
        )
    }
}

struct TodoDesktopWidget: Widget {
    let kind = AuraConstants.todoWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodoDesktopProvider()) { entry in
            TodoDesktopWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        Color.black.opacity(0.22)
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.10),
                                Color(red: 0.25, green: 0.45, blue: 0.85).opacity(0.18),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
        }
        .configurationDisplayName("Aura To-Do")
        .description("Glass to-do lists with multi-list view, add, complete, and delete — synced with Aura overlays.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct TodoDesktopWidgetView: View {
    let entry: TodoDesktopEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Aura To-Do", systemImage: "checklist")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Button(intent: CreateTodoListIntent()) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                Button(intent: AddTodoIntent(listID: entry.lists.first?.id)) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.7, blue: 1.0))
                }
                .buttonStyle(.plain)
            }

            if entry.lists.isEmpty {
                Text("Open Aura to create your first list")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
            } else if family == .systemSmall {
                listBlock(displayedLists[0])
                Spacer(minLength: 0)
            } else {
                // Side-by-side columns for medium / large / extra large
                HStack(alignment: .top, spacing: 8) {
                    ForEach(displayedLists) { list in
                        listBlock(list)
                            .frame(maxWidth: .infinity, alignment: .top)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
    }

    private var displayedLists: [TodoList] {
        switch family {
        case .systemSmall: return Array(entry.lists.prefix(1))
        case .systemMedium: return Array(entry.lists.prefix(2))
        default: return Array(entry.lists.prefix(3))
        }
    }

    private var maxItemsPerList: Int {
        switch family {
        case .systemSmall: return 3
        case .systemMedium: return 3
        case .systemLarge: return 5
        default: return 7
        }
    }

    private func listBlock(_ list: TodoList) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Capsule().fill(list.accentColor).frame(width: 3, height: 11)
                Text(list.name)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                Spacer()
                Text("\(list.incompleteCount)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
                Button(intent: ToggleListVisibilityIntent(listID: list.id)) {
                    Image(systemName: list.isPinnedVisible ? "eye.fill" : "eye.slash")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.35))
                }
                .buttonStyle(.plain)
            }

            let items = Array(list.items.prefix(maxItemsPerList))
            if items.isEmpty {
                Text("No tasks — tap + to add")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
                    .padding(.leading, 8)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 8) {
                        Button(intent: ToggleTodoIntent(taskID: item.id)) {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(item.isCompleted ? list.accentColor.opacity(0.9) : .white.opacity(0.35))
                        }
                        .buttonStyle(.plain)

                        Text(item.title)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(item.isCompleted ? 0.35 : 0.88))
                            .strikethrough(item.isCompleted)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        Button(intent: DeleteTodoIntent(taskID: item.id)) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.28))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }
}
