import SwiftUI
import AppKit
import AuraShared
import WidgetKit

struct MenuBarView: View {
    let viewModel: MenuBarViewModel
    @State private var hoveredButton: String?
    @State private var quickTask = ""
    @State private var quickListID: UUID?
    @State private var justAdded = false
    @FocusState private var quickFocused: Bool

    private var lists: [TodoList] { SharedDataStore.shared.lists }

    var body: some View {
        // No forced min-height / ScrollView shell — size exactly to content so
        // AppKit's NSPopover isn't padded by empty chrome or clipping rows.
        VStack(spacing: 0) {
            headerSection
            Divider().padding(.horizontal, 16)

            quickAddSection
            Divider().padding(.horizontal, 16)

            commandCenterSection
            Divider().padding(.horizontal, 16)

            settingsRow
            Divider().padding(.horizontal, 16)
            footerSection
        }
        .frame(width: MenuBarManager.popoverWidth)
        .fixedSize(horizontal: true, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onAppear {
            SharedDataStore.shared.reloadFromDisk()
            clampQuickListSelection()
        }
        .onChange(of: lists.map(\.id)) { _, _ in
            clampQuickListSelection()
        }
    }

    // MARK: - Quick Add

    private var quickAddSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel("NEW TASK")
                Spacer()
                if justAdded {
                    Text("Added ✓")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(red: 0.20, green: 0.72, blue: 0.48))
                }
            }

            if lists.count > 1 {
                Picker("List", selection: Binding(
                    get: { resolvedQuickListID },
                    set: { quickListID = $0 }
                )) {
                    ForEach(lists) { list in
                        Text(list.name).tag(list.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            HStack(spacing: 8) {
                TextField("Type a task and press Enter…", text: $quickTask)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, weight: .medium))
                    .focused($quickFocused)
                    .onSubmit(submitQuickTask)

                Button(action: submitQuickTask) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color(red: 0.32, green: 0.55, blue: 1.0))
                }
                .buttonStyle(.plain)
            }

            Button {
                let listID = quickListID
                MenuBarManager.shared.runAfterClosingPopover {
                    AuraURLRouter.openTodoEditor(focusListID: listID)
                }
            } label: {
                Label("Open To-Do overlay", systemImage: "macwindow")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var resolvedQuickListID: UUID {
        if let quickListID, lists.contains(where: { $0.id == quickListID }) {
            return quickListID
        }
        return SharedDataStore.shared.visibleLists.first?.id
            ?? lists.first?.id
            ?? UUID()
    }

    private func clampQuickListSelection() {
        if let quickListID, lists.contains(where: { $0.id == quickListID }) {
            return
        }
        quickListID = SharedDataStore.shared.visibleLists.first?.id
            ?? lists.first?.id
    }

    private func submitQuickTask() {
        let trimmed = quickTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let targetListID = resolvedQuickListID
        guard lists.contains(where: { $0.id == targetListID }) else { return }

        let added = SharedDataStore.shared.addItem(title: trimmed, toListID: targetListID)
        guard added else { return }

        WidgetCenter.shared.reloadTimelines(ofKind: AuraConstants.todoWidgetKind)
        WidgetCenter.shared.reloadAllTimelines()
        quickTask = ""
        justAdded = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            justAdded = false
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(red: 0.32, green: 0.55, blue: 1.0).opacity(0.85))
                    .frame(width: 34, height: 34)
                Image(nsImage: MenuBarIconFactory.makeIcon(size: 16))
                    .renderingMode(.template)
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Aura")
                    .font(.system(size: 15, weight: .semibold))
                Text("Command Center")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    // MARK: - Actions

    private var commandCenterSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("QUICK ACTIONS")

            actionRow(id: "pomodoro", icon: "timer", title: "Pomodoro Timer", subtitle: "Start focus overlay") {
                MenuBarManager.shared.runAfterClosingPopover {
                    NotificationCenter.default.post(name: .startPomodoro, object: nil)
                }
            }

            actionRow(id: "deepwork", icon: "brain.head.profile", title: "Start Deep Work", subtitle: "50-minute focus") {
                MenuBarManager.shared.runAfterClosingPopover {
                    NotificationCenter.default.post(name: .startDeepWork, object: nil)
                }
            }

            actionRow(id: "stopwatch", icon: "stopwatch", title: "Stopwatch", subtitle: "Floating timer") {
                MenuBarManager.shared.runAfterClosingPopover {
                    PanelManager.shared.spawnStopwatchWidget()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var settingsRow: some View {
        actionRow(id: "settings", icon: "gearshape", title: "Settings", subtitle: "Notch, media, modules") {
            MenuBarManager.shared.runAfterClosingPopover {
                PanelManager.shared.openSettingsWindow()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var footerSection: some View {
        HStack {
            Button("Quit Aura") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .font(.system(size: 11))
            Spacer()
            Text("v1.5.2")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.1)
            .foregroundStyle(.tertiary)
            .padding(.leading, 4)
    }

    private func actionRow(
        id: String,
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hoveredButton == id ? Color.primary.opacity(0.10) : Color.primary.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
        .onHover { hoveredButton = $0 ? id : nil }
    }
}

extension Notification.Name {
    static let startPomodoro = Notification.Name("com.aura.startPomodoro")
    static let startDeepWork = Notification.Name("com.aura.startDeepWork")
}
