import SwiftUI
import AuraShared

struct TodoWidget: View {
    @State private var viewModel = TodoViewModel()
    @State private var hoveredRowID: UUID?
    @State private var hoveredDeleteID: UUID?
    @State private var showListManager = false
    @State private var settingsTick = 0
    @State private var selectedTabListID: UUID?
    @FocusState private var mainTextFieldFocused: Bool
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

    private var activeList: TodoList? {
        if let selectedTabListID, let found = viewModel.lists.first(where: { $0.id == selectedTabListID }) {
            return found
        }
        return columnLists.first ?? viewModel.lists.first
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            
            if showListManager {
                listManagerSheet
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if columnLists.count <= 1 {
                if let list = activeList {
                    singleListBoard(list)
                } else {
                    emptyStateView
                }
            } else {
                columnsBoard
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: showListManager)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: columnLists.map(\.id))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: selectedTabListID)
        .onAppear {
            ensurePinnedColumns()
            publishColumnCount()
            if selectedTabListID == nil {
                selectedTabListID = columnLists.first?.id ?? viewModel.lists.first?.id
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                mainTextFieldFocused = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .settingsDidChange)) { _ in
            settingsTick += 1
            publishColumnCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: .auraFocusTodoList)) { note in
            if let id = note.userInfo?["listID"] as? UUID {
                viewModel.activeComposeListID = id
                selectedTabListID = id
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

    // MARK: - Premium Structured Header

    private var header: some View {
        HStack(spacing: 8) {
            // List tabs / title
            if viewModel.lists.count > 1 && columnLists.count <= 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.lists) { list in
                            let isSelected = (selectedTabListID ?? activeList?.id) == list.id
                            Button {
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                                    selectedTabListID = list.id
                                    viewModel.activeComposeListID = list.id
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(list.accentColor)
                                        .frame(width: 7, height: 7)

                                    Text(list.name)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium, design: .rounded))
                                        .foregroundStyle(isSelected ? LiquidGlass.primaryText : LiquidGlass.secondaryText)
                                    
                                    if list.incompleteCount > 0 {
                                        Text("\(list.incompleteCount)")
                                            .font(.system(size: 10, weight: .bold, design: .rounded))
                                            .foregroundStyle(isSelected ? list.accentColor : LiquidGlass.tertiaryText)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(
                                                Capsule()
                                                    .fill(list.accentColor.opacity(isSelected ? 0.22 : 0.08))
                                            )
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? LiquidGlass.fillStrong : LiquidGlass.fillSoft)
                                        .overlay(
                                            Capsule()
                                                .stroke(isSelected ? list.accentColor.opacity(0.45) : LiquidGlass.hairline, lineWidth: 0.8)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                HStack(spacing: 7) {
                    Image(systemName: "checklist")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(activeList?.accentColor ?? Color(red: 0.32, green: 0.55, blue: 1.0))

                    Text("Tasks")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(LiquidGlass.primaryText)
                    
                    if let active = activeList {
                        Text("•  \(active.name)")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(LiquidGlass.secondaryText)
                    }
                }
            }

            Spacer(minLength: 4)

            // Completion statistics pill
            if let active = activeList {
                let total = active.items.count
                let completed = active.items.filter(\.isCompleted).count
                if total > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(active.accentColor.opacity(0.9))
                        Text("\(completed)/\(total)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(LiquidGlass.secondaryText)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(LiquidGlass.fillSoft)
                            .overlay(Capsule().stroke(LiquidGlass.hairline, lineWidth: 0.6))
                    )
                }
            }

            // Glass action button for managing lists
            glassIconButton(
                systemName: showListManager ? "slider.horizontal.3" : "slider.horizontal.3",
                active: showListManager
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    showListManager.toggle()
                }
            }
            .help("Manage lists and columns")
        }
    }

    // MARK: - Single List Board Structure

    private func singleListBoard(_ list: TodoList) -> some View {
        let items = list.sortedItems(showCompleted: showCompleted)
        let totalItems = list.items.count
        let completedCount = list.items.filter(\.isCompleted).count
        let progress = totalItems > 0 ? Double(completedCount) / Double(totalItems) : 0.0

        return VStack(spacing: 10) {
            // Ultra-Clean Unified Task Input Field
            HStack(spacing: 8) {
                Circle()
                    .fill(list.accentColor)
                    .frame(width: 8, height: 8)
                    .padding(.leading, 12)

                TextField("Add a task to \(list.name)…", text: $viewModel.newItemTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(LiquidGlass.primaryText)
                    .focused($mainTextFieldFocused)
                    .onSubmit {
                        viewModel.activeComposeListID = list.id
                        viewModel.addItem(to: list.id)
                    }

                if !viewModel.newItemTitle.isEmpty {
                    Button(action: {
                        viewModel.activeComposeListID = list.id
                        viewModel.addItem(to: list.id)
                    }) {
                        HStack(spacing: 3) {
                            Text("Add")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                            Image(systemName: "arrow.up")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(list.accentColor)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 6)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.70))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                mainTextFieldFocused
                                    ? list.accentColor.opacity(0.65)
                                    : LiquidGlass.hairline,
                                lineWidth: mainTextFieldFocused ? 1.2 : 0.8
                            )
                    )
            )
            .shadow(color: mainTextFieldFocused ? list.accentColor.opacity(0.15) : Color.black.opacity(0.03), radius: 6, y: 2)

            // Structured Thin Progress Meter
            if totalItems > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(LiquidGlass.fillSoft)
                            .frame(height: 3)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [list.accentColor, list.accentColor.opacity(0.7)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, geo.size.width * CGFloat(progress)), height: 3)
                            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: progress)
                    }
                }
                .frame(height: 3)
                .padding(.horizontal, 2)
            }

            // Structured Task Container Card
            if items.isEmpty {
                emptyListContent
            } else {
                ScrollView {
                    LazyVStack(spacing: compactRows ? 3 : 5) {
                        ForEach(items) { item in
                            todoRow(item, accent: list.accentColor)
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.horizontal, 2)
                }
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
    }

    // MARK: - Multi Column Board Structure

    @ViewBuilder
    private var columnsBoard: some View {
        if columnLists.isEmpty {
            emptyStateView
        } else {
            HStack(alignment: .top, spacing: 10) {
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

        return VStack(alignment: .leading, spacing: 8) {
            // Column header
            HStack(spacing: 6) {
                Circle()
                    .fill(list.accentColor)
                    .frame(width: 8, height: 8)

                if viewModel.editingListID == list.id {
                    TextField("List name", text: $viewModel.editingListName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .focused($listNameFocused)
                        .onSubmit { viewModel.commitRenameList() }
                        .onExitCommand { viewModel.cancelRenameList() }
                        .onAppear { listNameFocused = true }
                } else {
                    Text(list.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .lineLimit(1)
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.beginRenameList(list) }
                        .help("Click to rename")
                }

                Spacer(minLength: 0)

                Text("\(list.incompleteCount)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(list.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(list.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.14)))
            }
            .padding(.horizontal, 4)

            // Column task input field
            HStack(spacing: 6) {
                TextField(
                    "Add to \(list.name)…",
                    text: Binding(
                        get: { viewModel.draftBindingValue(for: list.id) },
                        set: { viewModel.setDraft($0, for: list.id) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .regular))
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
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(list.accentColor)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(LiquidGlass.hairline, lineWidth: 0.8)
                    )
            )

            if items.isEmpty {
                emptyListContent
            } else {
                ScrollView {
                    LazyVStack(spacing: compactRows ? 3 : 5) {
                        ForEach(items) { item in
                            todoRow(item, accent: list.accentColor)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.white.opacity(0.30))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(LiquidGlass.hairline, lineWidth: 0.7)
                )
        )
    }

    // MARK: - Task Row (Ultra Premium & Structured)

    private func todoRow(_ item: TodoItem, accent: Color) -> some View {
        let isHovered = hoveredRowID == item.id

        return HStack(spacing: 10) {
            // Interactive Custom Checkbox Circle
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                    viewModel.toggleItem(item)
                }
            } label: {
                ZStack {
                    Circle()
                        .stroke(
                            item.isCompleted ? accent : LiquidGlass.tertiaryText.opacity(0.6),
                            lineWidth: item.isCompleted ? 0 : 1.3
                        )
                        .frame(width: 17, height: 17)

                    if item.isCompleted {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [accent, accent.opacity(0.85)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 17, height: 17)

                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .scaleEffect(item.isCompleted ? 1.06 : 1.0)
            }
            .buttonStyle(.plain)

            // Star Favorite Button
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                    viewModel.toggleStar(item)
                }
            } label: {
                Image(systemName: item.isStarred ? "star.fill" : "star")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(item.isStarred ? Color(red: 1.0, green: 0.76, blue: 0.15) : LiquidGlass.tertiaryText.opacity(isHovered ? 0.6 : 0.25))
            }
            .buttonStyle(.plain)
            .help(item.isStarred ? "Unstar task" : "Star task")

            // Task Title Text / Inline Editor
            if viewModel.editingItemID == item.id {
                TextField("Task title", text: $viewModel.editingItemTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(LiquidGlass.primaryText)
                    .focused($editingFocused)
                    .onSubmit { viewModel.commitEdit() }
                    .onExitCommand { viewModel.cancelEdit() }
                    .onAppear { editingFocused = true }
            } else {
                Text(item.title)
                    .font(.system(size: compactRows ? 12 : 13, weight: item.isStarred ? .medium : .regular))
                    .foregroundStyle(
                        item.isCompleted
                            ? LiquidGlass.tertiaryText
                            : LiquidGlass.primaryText
                    )
                    .strikethrough(item.isCompleted, color: LiquidGlass.tertiaryText.opacity(0.7))
                    .lineLimit(compactRows ? 1 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        viewModel.beginEdit(item)
                    }
            }

            // Hover-Only Action Controls (Clean & Distraction Free)
            if isHovered && viewModel.editingItemID != item.id {
                HStack(spacing: 4) {
                    Button {
                        viewModel.beginEdit(item)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(LiquidGlass.secondaryText)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(LiquidGlass.fillSoft))
                    }
                    .buttonStyle(.plain)
                    .help("Edit task")

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            viewModel.deleteItem(item)
                        }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.red.opacity(hoveredDeleteID == item.id ? 0.95 : 0.65))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(LiquidGlass.fillSoft))
                    }
                    .buttonStyle(.plain)
                    .help("Delete task")
                    .onHover { hoveredDeleteID = $0 ? item.id : nil }
                }
                .transition(.opacity)
            }
        }
        .contextMenu {
            Button("Edit") { viewModel.beginEdit(item) }
            Button(item.isStarred ? "Unstar" : "Star") { viewModel.toggleStar(item) }
            Button(item.isCompleted ? "Mark incomplete" : "Mark complete") { viewModel.toggleItem(item) }
            Divider()
            Button("Delete", role: .destructive) { viewModel.deleteItem(item) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compactRows ? 5 : 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(isHovered ? 0.09 : (item.isCompleted ? 0.02 : 0.04))
                        : Color.white.opacity(isHovered ? 0.80 : (item.isCompleted ? 0.25 : 0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            isHovered ? LiquidGlass.hairline.opacity(0.8) : Color.clear,
                            lineWidth: 0.8
                        )
                )
        )
        .onHover { hoveredRowID = $0 ? item.id : nil }
    }

    // MARK: - Empty States

    private var emptyListContent: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "checkmark.circle")
                .font(.system(size: 24, weight: .thin))
                .foregroundStyle(LiquidGlass.tertiaryText)
            Text("All clear! No tasks in this list")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(LiquidGlass.tertiaryText)
            Text("Type above and press Enter to add")
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(LiquidGlass.tertiaryText.opacity(0.7))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 20)
    }

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            Spacer()
            Text("No lists pinned for view")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(LiquidGlass.secondaryText)
            Button("Manage Lists") {
                withAnimation { showListManager = true }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color(red: 0.32, green: 0.55, blue: 1.0))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Structured List Manager Sheet

    private var listManagerSheet: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LIST MANAGEMENT")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(LiquidGlass.tertiaryText)
                Spacer()
                Text("Visible columns: \(columnLists.count)/\(maxColumns)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(LiquidGlass.secondaryText)
            }

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(viewModel.lists) { list in
                        let visibleCount = viewModel.visibleLists.count
                        let canShowMore = visibleCount < maxColumns || list.isPinnedVisible

                        HStack(spacing: 8) {
                            Button {
                                if list.isPinnedVisible || canShowMore {
                                    viewModel.toggleListVisibility(list)
                                }
                            } label: {
                                Image(systemName: list.isPinnedVisible ? "eye.fill" : "eye.slash")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(
                                        list.isPinnedVisible
                                            ? list.accentColor
                                            : LiquidGlass.tertiaryText
                                    )
                                    .frame(width: 20, height: 20)
                            }
                            .buttonStyle(.plain)
                            .help(list.isPinnedVisible ? "Hide column" : "Show column")

                            Circle()
                                .fill(list.accentColor)
                                .frame(width: 8, height: 8)

                            Text(list.name)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(LiquidGlass.primaryText)

                            Spacer(minLength: 0)

                            Text("\(list.incompleteCount) open")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(LiquidGlass.tertiaryText)

                            if viewModel.lists.count > 1 {
                                Button {
                                    viewModel.deleteList(list)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.red.opacity(0.65))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(list.isPinnedVisible ? LiquidGlass.fillSoft : Color.clear)
                        )
                    }
                }
            }
            .frame(maxHeight: 110)

            Divider().overlay(LiquidGlass.hairline)

            if viewModel.isCreatingList {
                HStack(spacing: 6) {
                    TextField("New list name…", text: $viewModel.newListName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(LiquidGlass.primaryText)
                        .focused($listNameFocused)
                        .onSubmit { viewModel.createList() }
                    Button("Create") { viewModel.createList() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(red: 0.32, green: 0.55, blue: 1.0))
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LiquidGlass.fillSoft)
                )
                .onAppear { listNameFocused = true }
            } else {
                Button {
                    viewModel.isCreatingList = true
                } label: {
                    Label("Create new list", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.32, green: 0.55, blue: 1.0))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.5) : Color.white.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(LiquidGlass.hairline, lineWidth: 0.8)
                )
        )
        .shadow(color: Color.black.opacity(0.18), radius: 12, y: 4)
    }

    // MARK: - Helpers

    private func glassIconButton(systemName: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? LiquidGlass.primaryText : LiquidGlass.secondaryText)
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(active ? LiquidGlass.fillStrong : LiquidGlass.fillSoft)
                        .overlay(Circle().stroke(LiquidGlass.hairline, lineWidth: 0.6))
                )
        }
        .buttonStyle(.plain)
    }
}

extension Notification.Name {
    static let todoWidgetColumnCountDidChange = Notification.Name("com.aura.todoWidgetColumnCountDidChange")
}
