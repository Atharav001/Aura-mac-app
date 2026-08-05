import SwiftUI
import AuraShared

struct TodoWidget: View {
    @State private var viewModel = TodoViewModel()
    @State private var hoveredDelete: UUID?
    @State private var showListManager = false
    @State private var settingsTick = 0
    @FocusState private var textFieldFocused: Bool
    @FocusState private var focusedComposeListID: UUID?
    @FocusState private var listNameFocused: Bool
    @FocusState private var editingFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var maxColumns: Int {
        _ = settingsTick
        let stored = Int(DataStore.shared.double(for: .todoMaxColumns, default: 3))
        return min(3, max(2, stored))
    }

    private var showCompleted: Bool {
        _ = settingsTick
        return DataStore.shared.bool(for: .todoShowCompleted, default: true)
    }

    private var compactRows: Bool {
        _ = settingsTick
        return DataStore.shared.bool(for: .todoCompactRows, default: false)
    }

    /// Lists shown as columns (capped at settings max).
    private var columnLists: [TodoList] {
        Array(viewModel.visibleLists.prefix(maxColumns))
    }

    var body: some View {
        VStack(spacing: 6) {
            header
            // Single-list mode keeps one top field; multi-column uses per-list fields only.
            if columnLists.count <= 1 {
                composeRow
            }
            if showListManager {
                listManager
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            columnsBoard
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: showListManager)
        .animation(.spring(response: 0.4, dampingFraction: 0.88), value: columnLists.map(\.id))
        .onAppear {
            // Keep at least two pinned columns when multiple lists exist.
            ensurePinnedColumns()
            publishColumnCount()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                if columnLists.count <= 1 {
                    textFieldFocused = true
                } else if let first = columnLists.first {
                    focusedComposeListID = first.id
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .settingsDidChange)) { _ in
            settingsTick += 1
            publishColumnCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: .auraFocusTodoList)) { note in
            if let id = note.userInfo?["listID"] as? UUID {
                viewModel.activeComposeListID = id
                focusedComposeListID = id
            }
        }
        .onChange(of: columnLists.count) { _, _ in
            publishColumnCount()
        }
    }

    private func publishColumnCount() {
        NotificationCenter.default.post(
            name: .todoWidgetColumnCountDidChange,
            object: nil,
            userInfo: ["count": max(1, columnLists.count)]
        )
    }

    private func ensurePinnedColumns() {
        let lists = SharedDataStore.shared.lists
        guard lists.count >= 2 else { return }
        let pinned = lists.filter(\.isPinnedVisible).count
        guard pinned < 2 else { return }
        for list in lists where !list.isPinnedVisible {
            SharedDataStore.shared.setListVisible(id: list.id, visible: true)
            if SharedDataStore.shared.visibleLists.count >= 2 { break }
        }
        viewModel.reload()
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Aura To-Do")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(LiquidGlass.primaryText)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(LiquidGlass.secondaryText)
            }
            Spacer(minLength: 0)
            glassIconButton(
                systemName: showListManager ? "rectangle.split.3x1.fill" : "rectangle.split.3x1",
                active: showListManager
            ) {
                withAnimation { showListManager.toggle() }
            }
            .help("Manage lists · rename, show/hide columns, create lists")
        }
    }

    private var subtitle: String {
        let cols = columnLists.count
        let open = columnLists.reduce(0) { $0 + $1.incompleteCount }
        if cols <= 1 {
            return "\(open) open · tap list name to rename"
        }
        return "\(cols) lists · \(open) open · tap name to rename"
    }

    // MARK: - Compose

    private var composeRow: some View {
        HStack(spacing: 8) {
            if viewModel.lists.count > 1 {
                Menu {
                    ForEach(viewModel.lists) { list in
                        Button {
                            viewModel.activeComposeListID = list.id
                        } label: {
                            HStack {
                                Text(list.name)
                                if viewModel.activeComposeListID == list.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Circle()
                        .fill(currentComposeColor)
                        .frame(width: 10, height: 10)
                        .padding(9)
                        .background(capsuleFill)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 34, height: 34)
                .help("Add to list")
            }

            TextField("Add a task…", text: $viewModel.newItemTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(LiquidGlass.primaryText)
                .focused($textFieldFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(capsuleFill)
                .onSubmit { viewModel.addItem() }

            Button(action: { viewModel.addItem() }) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.32, green: 0.55, blue: 1.0),
                                        Color(red: 0.28, green: 0.78, blue: 0.88)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .shadow(color: Color(red: 0.3, green: 0.55, blue: 1.0).opacity(0.35), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
            .help("Add task")
        }
    }

    private var currentComposeColor: Color {
        let id = viewModel.activeComposeListID
        return viewModel.lists.first(where: { $0.id == id })?.accentColor
            ?? Color(red: 0.36, green: 0.55, blue: 1.0)
    }

    // MARK: - Columns

    @ViewBuilder
    private var columnsBoard: some View {
        if columnLists.isEmpty {
            Spacer()
            Text("Pin a list to show it as a column")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LiquidGlass.tertiaryText)
            Spacer()
        } else {
            HStack(alignment: .top, spacing: 6) {
                ForEach(columnLists) { list in
                    listColumn(list)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .top) {
                if let completedID = viewModel.completedItemID {
                    ConfettiView()
                        .allowsHitTesting(false)
                        .id(completedID)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                                viewModel.clearConfetti()
                            }
                        }
                }
            }
        }
    }

    private func listColumn(_ list: TodoList) -> some View {
        let items = list.sortedItems(showCompleted: showCompleted)

        return VStack(alignment: .leading, spacing: 5) {
            // Column header — tap name to rename
            HStack(spacing: 5) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [list.accentColor, list.accentColor.opacity(0.55)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 3, height: 12)

                if viewModel.editingListID == list.id {
                    TextField("List name", text: $viewModel.editingListName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .focused($listNameFocused)
                        .onSubmit { viewModel.commitRenameList() }
                        .onExitCommand { viewModel.cancelRenameList() }
                        .onAppear { listNameFocused = true }
                } else {
                    Text(list.name)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .lineLimit(1)
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.beginRenameList(list) }
                        .help("Click to rename")
                }

                Spacer(minLength: 0)

                Text("\(list.incompleteCount)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(list.accentColor.opacity(0.9))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(list.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.14)))
            }

            // Real per-list text field
            HStack(spacing: 5) {
                TextField(
                    "Add to \(list.name)…",
                    text: Binding(
                        get: { viewModel.draftBindingValue(for: list.id) },
                        set: { viewModel.setDraft($0, for: list.id) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(LiquidGlass.primaryText)
                .focused($focusedComposeListID, equals: list.id)
                .onSubmit {
                    viewModel.activeComposeListID = list.id
                    viewModel.addItem(to: list.id)
                }

                Button {
                    viewModel.activeComposeListID = list.id
                    viewModel.addItem(to: list.id)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(list.accentColor)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(list.accentColor.opacity(colorScheme == .dark ? 0.10 : 0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(list.accentColor.opacity(0.35), lineWidth: 1)
                    )
            )

            if items.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "checklist")
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(LiquidGlass.tertiaryText)
                    Text("No tasks")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidGlass.tertiaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: compactRows ? 3 : 4) {
                        ForEach(items) { item in
                            todoRow(item, accent: list.accentColor)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .frostCard(cornerRadius: 12)
    }

    // MARK: - List manager

    private var listManager: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("COLUMNS")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(LiquidGlass.tertiaryText)
                Spacer()
                Text("Show up to \(maxColumns)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(LiquidGlass.secondaryText)
            }

            ScrollView {
                VStack(spacing: 3) {
                    ForEach(viewModel.lists) { list in
                        let visibleCount = viewModel.visibleLists.count
                        let canShowMore = visibleCount < maxColumns || list.isPinnedVisible

                        HStack(spacing: 6) {
                            Button {
                                if list.isPinnedVisible || canShowMore {
                                    viewModel.toggleListVisibility(list)
                                }
                            } label: {
                                Image(systemName: list.isPinnedVisible ? "eye.fill" : "eye.slash")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(
                                        list.isPinnedVisible
                                            ? list.accentColor
                                            : LiquidGlass.tertiaryText
                                    )
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(
                                list.isPinnedVisible
                                    ? "Hide column"
                                    : (canShowMore ? "Show as column" : "Max \(maxColumns) columns — hide another first")
                            )
                            .opacity(canShowMore || list.isPinnedVisible ? 1 : 0.4)

                            Circle()
                                .fill(list.accentColor)
                                .frame(width: 7, height: 7)

                            Text(list.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(LiquidGlass.primaryText)
                                .lineLimit(1)

                            Spacer(minLength: 0)

                            Text("\(list.incompleteCount)")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(LiquidGlass.tertiaryText)

                            if viewModel.lists.count > 1 {
                                Button {
                                    viewModel.deleteList(list)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(.red.opacity(0.55))
                                        .frame(width: 20, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(list.isPinnedVisible ? LiquidGlass.fillSoft : Color.clear)
                        )
                    }
                }
            }
            .frame(maxHeight: 96)

            if viewModel.isCreatingList {
                HStack(spacing: 6) {
                    TextField("List name", text: $viewModel.newListName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .focused($listNameFocused)
                        .onSubmit { viewModel.createList() }
                    Button("Add") { viewModel.createList() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.30, green: 0.55, blue: 1.0))
                }
                .padding(6)
                .background(capsuleFill)
                .onAppear { listNameFocused = true }
            } else {
                Button {
                    viewModel.isCreatingList = true
                } label: {
                    Label("New list", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(LiquidGlass.secondaryText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frostCard(cornerRadius: 12)
    }

    // MARK: - Row

    private func todoRow(_ item: TodoItem, accent: Color) -> some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) {
                    viewModel.toggleItem(item)
                }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: compactRows ? 13 : 14, weight: .medium))
                    .foregroundStyle(item.isCompleted ? accent.opacity(0.9) : LiquidGlass.tertiaryText)
                    .scaleEffect(item.isCompleted ? 1.06 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: item.isCompleted)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                    viewModel.toggleStar(item)
                }
            } label: {
                Image(systemName: item.isStarred ? "star.fill" : "star")
                    .font(.system(size: compactRows ? 10 : 11, weight: .semibold))
                    .foregroundStyle(item.isStarred ? Color(red: 1.0, green: 0.78, blue: 0.2) : LiquidGlass.tertiaryText.opacity(0.55))
            }
            .buttonStyle(.plain)
            .help(item.isStarred ? "Unstar task" : "Star task")

            if viewModel.editingItemID == item.id {
                TextField("Task", text: $viewModel.editingItemTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(LiquidGlass.primaryText)
                    .focused($editingFocused)
                    .onSubmit { viewModel.commitEdit() }
                    .onExitCommand { viewModel.cancelEdit() }
                    .onAppear { editingFocused = true }
            } else {
                Text(item.title)
                    .font(.system(size: compactRows ? 11 : 12, weight: .regular))
                    .foregroundStyle(
                        item.isCompleted
                            ? LiquidGlass.tertiaryText
                            : LiquidGlass.primaryText
                    )
                    .strikethrough(item.isCompleted, color: LiquidGlass.tertiaryText)
                    .lineLimit(compactRows ? 1 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        viewModel.beginEdit(item)
                    }
            }

            Button {
                viewModel.deleteItem(item)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red.opacity(hoveredDelete == item.id ? 0.9 : 0.55))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete task")
            .onHover { hoveredDelete = $0 ? item.id : nil }
        }
        .contextMenu {
            Button("Edit") { viewModel.beginEdit(item) }
            Button(item.isStarred ? "Unstar" : "Star") { viewModel.toggleStar(item) }
            Button(item.isCompleted ? "Mark incomplete" : "Mark complete") { viewModel.toggleItem(item) }
            Divider()
            Button("Delete", role: .destructive) { viewModel.deleteItem(item) }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, compactRows ? 4 : 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(item.isCompleted ? 0.03 : 0.06)
                        : Color.white.opacity(item.isCompleted ? 0.25 : 0.55)
                )
        )
    }

    // MARK: - Shared chrome

    private var capsuleFill: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.55))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(LiquidGlass.hairline, lineWidth: 0.8)
            )
    }

    private func glassIconButton(systemName: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? LiquidGlass.primaryText : LiquidGlass.secondaryText)
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(active ? LiquidGlass.fillStrong : LiquidGlass.fillSoft)
                )
        }
        .buttonStyle(.plain)
    }
}

extension Notification.Name {
    static let todoWidgetColumnCountDidChange = Notification.Name("com.aura.todoWidgetColumnCountDidChange")
}
