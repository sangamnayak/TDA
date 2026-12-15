//
//  ToDoModuleView.swift
//  TheDApp
//
//  The To Do List module: lists, smart filters (All, Today, Upcoming, Overdue, Flagged, Done),
//  search, sorting, progress, swipe actions and an editor for every to-do.
//

import SwiftUI

struct ToDoModuleView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var store = TDStore()

    @State private var filter: TDFilter = .all
    @State private var selectedList: UUID?          // nil = every list
    @State private var sort: TDSort = .dueDate
    @State private var search = ""

    @State private var showNew = false
    @State private var itemToEdit: TDItem?

    @State private var showNewListAlert = false
    @State private var newListName = ""
    @State private var listToRename: TDList?
    @State private var renameText = ""
    @State private var listToDelete: TDList?
    @State private var showClearAlert = false

    private var visibleItems: [TDItem] {
        store.items(filter: filter, listID: selectedList, search: search, sort: sort)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            widgetWarning
            searchField
            filterChips
            listChips
            progressBar
            content
            addButton
        }
        .sheet(isPresented: $showNew) {
            TDEditorView(store: store, defaultListID: selectedList ?? TDList.inboxID)
        }
        .sheet(item: $itemToEdit) { item in
            TDEditorView(store: store, existing: item)
        }
        .alert("New List", isPresented: $showNewListAlert) {
            TextField("List name", text: $newListName)
            Button("Add") {
                store.addList(named: newListName)
                Haptics.adding()
                newListName = ""
            }
            Button("Cancel", role: .cancel) { newListName = "" }
        }
        .alert("Rename List", isPresented: renameBinding, presenting: listToRename) { list in
            TextField("List name", text: $renameText)
            Button("Save") { store.renameList(list, to: renameText) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete list?", isPresented: deleteBinding, presenting: listToDelete) { list in
            Button("Delete", role: .destructive) {
                if selectedList == list.id { selectedList = nil }
                store.deleteList(list)
            }
            Button("Cancel", role: .cancel) {}
        } message: { list in
            Text("“\(list.name)” will be deleted. Its to-dos move to Inbox.")
        }
        .alert("Clear completed?", isPresented: $showClearAlert) {
            Button("Clear", role: .destructive) { store.clearCompleted() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All \(store.completedCount) completed to-dos will be permanently deleted.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back to dashboard")

            Image(systemName: AppModule.todoList.icon)
                .foregroundStyle(AppModule.todoList.color)

            Text("To Do List")
                .font(.title3.weight(.semibold))

            Spacer()

            Menu {
                Picker("Sort by", selection: $sort) {
                    ForEach(TDSort.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                Divider()
                Toggle("Show on home-screen widget", isOn: Binding(
                    get: { store.showOnWidget },
                    set: { store.showOnWidget = $0 }
                ))
                Button("Clear completed", systemImage: "trash", role: .destructive) {
                    showClearAlert = true
                }
                .disabled(store.completedCount == 0)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("More options")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    /// Shown when the widget can't possibly see the to-dos (the App Group is missing on the app target).
    @ViewBuilder
    private var widgetWarning: some View {
        if !TDFile.isSharedWithWidget {
            Label("The widget can't see your to-dos. Add the App Group to the app target in Xcode.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.top, 8)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search to-dos", text: $search)
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.top, 10)
    }

    // MARK: Filters and lists

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TDFilter.allCases) { option in
                    let count = store.count(filter: option, listID: selectedList)
                    chip(title: "\(option.title) \(count)", icon: option.icon,
                         selected: filter == option,
                         tint: option == .overdue && count > 0 ? .red : .accentColor) {
                        if filter != option { Haptics.selection() }
                        filter = option
                    }
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
    }

    private var listChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "All lists", icon: "square.grid.2x2", selected: selectedList == nil) {
                    if selectedList != nil { Haptics.selection() }
                    selectedList = nil
                }

                ForEach(store.lists) { list in
                    chip(title: list.name, icon: "list.bullet", selected: selectedList == list.id) {
                        if selectedList != list.id { Haptics.selection() }
                        selectedList = list.id
                    }
                    .contextMenu {
                        if list.id != TDList.inboxID {
                            Button("Rename", systemImage: "pencil") {
                                renameText = list.name
                                listToRename = list
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                listToDelete = list
                            }
                        }
                    }
                }

                Button { showNewListAlert = true } label: {
                    Label("New list", systemImage: "plus")
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .overlay(Capsule().strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [4])))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal)
        }
        .padding(.bottom, 8)
    }

    private func chip(title: String, icon: String, selected: Bool, tint: Color = .accentColor,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? tint : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(selected ? Color.white : (tint == .accentColor ? Color.primary : tint))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var progressBar: some View {
        let progress = store.progress(listID: selectedList)
        if progress.total > 0 {
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: Double(progress.done), total: Double(progress.total))
                Text("\(progress.done) of \(progress.total) done")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 6)
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        let items = visibleItems
        if items.isEmpty {
            emptyState
        } else {
            List {
                ForEach(items) { item in
                    TDRow(item: item,
                          listName: selectedList == nil ? store.listName(item.listID) : nil,
                          onToggle: { toggle(item) },
                          onToggleSubtask: { store.toggleSubtask($0, in: item) })
                        .contentShape(Rectangle())
                        .onTapGesture { itemToEdit = item }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { toggle(item) } label: {
                                Label(item.isDone ? "Undo" : "Done",
                                      systemImage: item.isDone ? "arrow.uturn.backward" : "checkmark")
                            }
                            .tint(item.isDone ? .gray : .green)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { store.delete(item) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button { store.toggleFlag(item) } label: {
                                Label(item.isFlagged ? "Unflag" : "Flag", systemImage: "flag")
                            }
                            .tint(.orange)
                        }
                }
            }
            .listStyle(.plain)
        }
    }

    private var emptyState: some View {
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(spacing: 14) {
            Spacer()
            Image(systemName: searching ? "magnifyingglass" : filter.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(searching ? "No matches" : emptyTitle)
                .font(.title3.weight(.semibold))
            Text(searching ? "Try a different word." : emptyMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var emptyTitle: String {
        switch filter {
        case .all:      return "Nothing to do"
        case .today:    return "Nothing due today"
        case .upcoming: return "Nothing coming up"
        case .overdue:  return "Nothing overdue"
        case .flagged:  return "No flagged to-dos"
        case .done:     return "Nothing done yet"
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .all:      return "Tap New To Do to add your first one."
        case .today:    return "To-dos with today's date show up here."
        case .upcoming: return "To-dos with a later due date show up here."
        case .overdue:  return "You're all caught up."
        case .flagged:  return "Swipe a to-do left and tap Flag to pin it here."
        case .done:     return "Completed to-dos show up here."
        }
    }

    private var addButton: some View {
        Button { showNew = true } label: {
            Label("New To Do", systemImage: "plus")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding()
    }

    // MARK: Actions and bindings

    private func toggle(_ item: TDItem) {
        // Checking feels like a small celebration, unchecking like a letdown.
        if item.isDone { Haptics.unchecked() } else { Haptics.completed() }
        store.toggleDone(item)
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { listToRename != nil }, set: { if !$0 { listToRename = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { listToDelete != nil }, set: { if !$0 { listToDelete = nil } })
    }
}

// MARK: - Row

private struct TDRow: View {
    let item: TDItem
    let listName: String?
    let onToggle: () -> Void
    let onToggleSubtask: (UUID) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.isDone ? Color.green : item.priority.color)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isDone ? "Mark as not done" : "Mark as done")

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if item.priority != .none && !item.isDone {
                        Text(String(repeating: "!", count: item.priority.rawValue))
                            .font(.headline)
                            .foregroundStyle(item.priority.color)
                    }
                    Text(item.title)
                        .font(.headline)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                    if item.isFlagged && !item.isDone {
                        Image(systemName: "flag.fill").font(.caption).foregroundStyle(.orange)
                    }
                }

                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 10) {
                    if let due = item.dueDate {
                        let overdue = item.isOverdue()
                        Label(dueText(due), systemImage: overdue ? "exclamationmark.circle.fill" : "calendar")
                            .foregroundStyle(overdue ? Color.red : Color.secondary)
                    }
                    if item.repeatRule != .never {
                        Image(systemName: "repeat").foregroundStyle(.secondary)
                    }
                    if !item.subtasks.isEmpty {
                        let progress = item.subtaskProgress
                        Label("\(progress.done)/\(progress.total)", systemImage: "checklist")
                            .foregroundStyle(.secondary)
                    }
                    if let listName {
                        Text(listName)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.caption)

                if !item.subtasks.isEmpty {
                    ForEach(item.subtasks) { subtask in
                        Button { onToggleSubtask(subtask.id) } label: {
                            // Checkbox stays at the top-left; long titles wrap beside it, left-aligned.
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: subtask.isDone ? "checkmark.square.fill" : "square")
                                Text(subtask.title)
                                    .strikethrough(subtask.isDone)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .font(.subheadline)
                            .foregroundStyle(subtask.isDone ? .secondary : .primary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func dueText(_ due: Date) -> String {
        item.hasTime
            ? due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
            : due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
