import SwiftUI
import AuraShared

struct TodoWidget: View {
    @State private var viewModel = TodoViewModel()
    @State private var hoveredDelete: UUID?
    @State private var showListManager = false
    @FocusState private var textFieldFocused: Bool
    @FocusState private var listNameFocused: Bool
    @FocusState private var editingFocused: Bool

    var body: some View {
        VStack(spacing: 12) {
            header
            composeRow
            if showListManager {
                listManager
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            listsContent
        }
        .padding(16)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: showListManager)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: viewModel.visibleLists.map(\.id))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                textFieldFocused = true
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("To-Do")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
            }
            Spacer()
            Button {
                withAnimation { showListManager.toggle() }
            } label: {
                Image(systemName: showListManager ? "rectangle.stack.fill" : "rectangle.stack")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(.white.opacity(showListManager ? 0.16 : 0.08)))
            }
            .buttonStyle(.plain)
            .help("Manage lists · show multiple at once")
        }
    }

    private var subtitle: String {
        let visible = viewModel.visibleLists.count
        let open = viewModel.visibleLists.reduce(0) { $0 + $1.incompleteCount }
        return "\(visible) list\(visible == 1 ? "" : "s") · \(open) open"
    }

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
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(.white.opacity(0.06))
                        )
                }
                .menuStyle(.borderlessButton)
                .frame(width: 32, height: 32)
                .help("Add to list")
            }

            TextField("Add a task…", text: $viewModel.newItemTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(.white)
                .focused($textFieldFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(.white.opacity(0.06), lineWidth: 1)
                        )
                )
                .onSubmit { viewModel.addItem() }

            Button(action: { viewModel.addItem() }) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.35, green: 0.55, blue: 1.0).opacity(0.55),
                                        Color(red: 0.22, green: 0.75, blue: 0.85).opacity(0.4)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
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

    private var listManager: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("VISIBLE LISTS")
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(.white.opacity(0.35))

            ForEach(viewModel.lists) { list in
                HStack(spacing: 8) {
                    Button {
                        viewModel.toggleListVisibility(list)
                    } label: {
                        Image(systemName: list.isPinnedVisible ? "eye.fill" : "eye.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(list.isPinnedVisible ? list.accentColor : .white.opacity(0.3))
                    }
                    .buttonStyle(.plain)
                    .help(list.isPinnedVisible ? "Hide from widget" : "Show alongside other lists")

                    Circle()
                        .fill(list.accentColor)
                        .frame(width: 8, height: 8)

                    Text(list.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)

                    Spacer()

                    Text("\(list.incompleteCount)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.3))

                    if viewModel.lists.count > 1 {
                        Button {
                            viewModel.deleteList(list)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.red.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(list.isPinnedVisible ? 0.06 : 0.03))
                )
            }

            if viewModel.isCreatingList {
                HStack(spacing: 8) {
                    TextField("List name", text: $viewModel.newListName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.white)
                        .focused($listNameFocused)
                        .onSubmit { viewModel.createList() }
                    Button("Add") { viewModel.createList() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.75, blue: 1.0))
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.05))
                )
                .onAppear { listNameFocused = true }
            } else {
                Button {
                    viewModel.isCreatingList = true
                } label: {
                    Label("New list", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(.white.opacity(0.06), lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var listsContent: some View {
        if viewModel.visibleLists.isEmpty {
            Spacer()
            Text("No lists yet")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.3))
            Spacer()
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(viewModel.visibleLists) { list in
                        listSection(list)
                    }
                }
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

    private func listSection(_ list: TodoList) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Capsule()
                    .fill(list.accentColor.opacity(0.9))
                    .frame(width: 3, height: 12)
                Text(list.name)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("\(list.completedCount)/\(list.items.count)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.28))
            }

            if list.items.isEmpty {
                Text("No tasks")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.25))
                    .padding(.vertical, 6)
                    .padding(.leading, 8)
            } else {
                ForEach(list.items) { item in
                    todoRow(item, accent: list.accentColor)
                }
            }
        }
    }

    private func todoRow(_ item: TodoItem, accent: Color) -> some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) {
                    viewModel.toggleItem(item)
                }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(item.isCompleted ? accent.opacity(0.85) : .white.opacity(0.28))
                    .scaleEffect(item.isCompleted ? 1.08 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: item.isCompleted)
            }
            .buttonStyle(.plain)

            if viewModel.editingItemID == item.id {
                TextField("Task", text: $viewModel.editingItemTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .focused($editingFocused)
                    .onSubmit { viewModel.commitEdit() }
                    .onExitCommand { viewModel.cancelEdit() }
                    .onAppear { editingFocused = true }
            } else {
                Text(item.title)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(item.isCompleted ? 0.32 : 0.88))
                    .strikethrough(item.isCompleted, color: .white.opacity(0.25))
                    .lineLimit(2)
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
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.red.opacity(hoveredDelete == item.id ? 0.75 : 0.3))
            }
            .buttonStyle(.plain)
            .help("Delete task")
            .onHover { hoveredDelete = $0 ? item.id : nil }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(item.isCompleted ? 0.025 : 0.055))
        )
    }
}
