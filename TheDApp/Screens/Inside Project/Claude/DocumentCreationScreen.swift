//
//  DocumentCreationScreen.swift
//  TheDApp
//
//  UI for creating a document from selected project items.
//  Tabs: Status, To Do, Note, Reminders. Status and To Do are expandable: you pick the
//  items inside them. Items can be ticked in several tabs at once.
//  "Start" opens a sheet with everything selected. "Continue" there asks for a document
//  name, then opens Claude (see ClaudeChatFlow.swift) with the data in the message box.
//

import SwiftUI

// MARK: - Shared selection model

/// One selected thing, ready to show in the sheet.
private struct DocSelectedRow: Identifiable {
    let id: UUID
    let kind: ItemKind
    let icon: String
    let title: String
    let details: String
    let context: String
    var points: [String] = []     // bullet points of a status item
    var isDone: Bool? = nil       // to-do tasks only
}

/// Turns the set of selected ids into rows. Works for notes, reminders,
/// status items (entries) and to-do tasks.
private enum DocSelection {
    static func rows(data: ProjectDataStore, todo: ToDoDataStore, status: StatusDataStore,
                     selected: Set<UUID>) -> [DocSelectedRow] {
        var result: [DocSelectedRow] = []

        // Status items
        for entry in status.entries where selected.contains(entry.id) {
            let parent = data.items.first { $0.id == entry.statusID }?.content.title ?? ""
            result.append(DocSelectedRow(id: entry.id, kind: .status, icon: "flag",
                                         title: entry.title, details: entry.details, context: parent,
                                         points: entry.points))
        }

        // To Do tasks
        for task in todo.tasks where selected.contains(task.id) {
            guard let list = todo.lists.first(where: { $0.id == task.dayListID }) else { continue }
            let parent = data.items.first { $0.id == list.todoID }?.content.title ?? ""
            let day = list.createdAt.formatted(date: .abbreviated, time: .omitted)
            result.append(DocSelectedRow(id: task.id, kind: .todo,
                                         icon: task.isDone ? "checkmark.circle.fill" : "circle",
                                         title: task.title, details: task.details,
                                         context: "\(parent) · \(day)", isDone: task.isDone))
        }

        // Notes and reminders
        for item in data.items where (item.kind == .note || item.kind == .reminder) && selected.contains(item.id) {
            result.append(DocSelectedRow(id: item.id, kind: item.kind, icon: item.content.symbol,
                                         title: item.content.title, details: item.content.details,
                                         context: item.kind == .reminder ? item.reminderDate.reminderLabel : ""))
        }

        let order = ItemKind.allCases
        return result.sorted {
            (order.firstIndex(of: $0.kind) ?? 0) < (order.firstIndex(of: $1.kind) ?? 0)
        }
    }
}

/// The message the Claude chat starts with.
private enum DocComposer {
    static let instruction = "create Document for this given data, let me tell you about this :"

    static func message(name: String, rows: [DocSelectedRow]) -> String {
        var out = "\(instruction)\n\nDocument name: \(name)\n"
        for kind in ItemKind.allCases {
            let group = rows.filter { $0.kind == kind }
            guard !group.isEmpty else { continue }
            out += "\n## \(kind.title)\n"
            for row in group {
                var line = "- "
                if let done = row.isDone { line += done ? "[x] " : "[ ] " }
                line += row.title
                if !row.context.isEmpty { line += " (\(row.context))" }
                out += line + "\n"
                if !row.details.isEmpty { out += "  \(row.details)\n" }
                for point in row.points { out += "  • \(point)\n" }
            }
        }
        return out
    }
}

// MARK: - Screen

struct DocumentCreationScreen: View {
    let data: ProjectDataStore
    let todo: ToDoDataStore
    let status: StatusDataStore

    @Environment(\.dismiss) private var dismiss

    @State private var tab: ItemKind = .status
    @State private var search = ""
    @State private var selected: Set<UUID> = []
    @State private var expanded: Set<UUID> = []
    @State private var showSelection = false
    @FocusState private var searchFocused: Bool

    // MARK: Models for the list

    private struct ChildRow: Identifiable {
        let id: UUID
        let icon: String
        let title: String
        let details: String
        let haystack: [String]
    }

    private struct ChildGroup: Identifiable {
        let id: UUID
        let heading: String?
        var rows: [ChildRow]
    }

    private struct ParentEntry: Identifiable {
        let item: ProjectItem
        let groups: [ChildGroup]
        var id: UUID { item.id }
        var childIDs: [UUID] { groups.flatMap { $0.rows.map(\.id) } }
    }

    // MARK: Search

    private var words: [String] {
        search.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private func matches(_ fields: [String]) -> Bool {
        let hay = fields.joined(separator: "\n")
        return words.allSatisfy { hay.localizedStandardContains($0) }
    }

    // MARK: Data for the current tab

    /// All children of a Status or To Do, before searching.
    private func allGroups(for item: ProjectItem) -> [ChildGroup] {
        switch item.kind {
        case .status:
            let rows = status.entries(for: item.id).map {
                ChildRow(id: $0.id, icon: "flag", title: $0.title, details: $0.details,
                         haystack: [$0.title, $0.details] + $0.points)
            }
            return rows.isEmpty ? [] : [ChildGroup(id: item.id, heading: nil, rows: rows)]

        case .todo:
            return todo.lists(for: item.id).compactMap { list in
                let rows = todo.tasks(in: list).map {
                    ChildRow(id: $0.id, icon: $0.isDone ? "checkmark.circle.fill" : "circle",
                             title: $0.title, details: $0.details, haystack: [$0.title, $0.details])
                }
                guard !rows.isEmpty else { return nil }
                let heading = list.createdAt.formatted(
                    .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                return ChildGroup(id: list.id, heading: heading, rows: rows)
            }

        default:
            return []
        }
    }

    /// Status / To Do cards for the current tab, with children narrowed by the search.
    private var parentEntries: [ParentEntry] {
        data.items(of: tab).compactMap { item in
            let groups = allGroups(for: item)
            guard !words.isEmpty else { return ParentEntry(item: item, groups: groups) }

            if matches([item.content.title, item.content.details]) {
                return ParentEntry(item: item, groups: groups)       // parent matches: keep all children
            }
            let narrowed = groups.compactMap { group -> ChildGroup? in
                let rows = group.rows.filter { matches($0.haystack) }
                return rows.isEmpty ? nil : ChildGroup(id: group.id, heading: group.heading, rows: rows)
            }
            return narrowed.isEmpty ? nil : ParentEntry(item: item, groups: narrowed)
        }
    }

    /// Notes / Reminders for the current tab.
    private var flatItems: [ProjectItem] {
        var list = data.items(of: tab)
        if tab == .reminder { list = list.sortedByReminder() }
        guard !words.isEmpty else { return list }
        return list.filter { matches([$0.content.title, $0.content.details]) }
    }

    private var isGroupedTab: Bool { tab == .status || tab == .todo }

    private var isEmptyList: Bool {
        isGroupedTab ? parentEntries.isEmpty : flatItems.isEmpty
    }

    // MARK: Counts

    private var selectedRows: [DocSelectedRow] {
        DocSelection.rows(data: data, todo: todo, status: status, selected: selected)
    }

    private func count(in kind: ItemKind) -> Int {
        selectedRows.filter { $0.kind == kind }.count
    }

    // MARK: Body

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar

            if isEmptyList {
                emptyState
            } else {
                itemScroll
            }

            searchField
            startButton
        }
        .sheet(isPresented: $showSelection) {
            SelectedItemsSheet(data: data, todo: todo, status: status, selected: $selected)
        }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text("Document Creation")
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var tabBar: some View {
        let rows = selectedRows
        return HStack(spacing: 0) {
            ForEach(ItemKind.allCases) { kind in
                let badge = rows.filter { $0.kind == kind }.count
                Button {
                    if tab != kind { Haptics.selection() }
                    tab = kind
                } label: {
                    VStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Text(kind.title)
                                .font(.subheadline.weight(tab == kind ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if badge > 0 {
                                Text("\(badge)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor, in: Capsule())
                            }
                        }
                        Rectangle()
                            .fill(tab == kind ? Color.accentColor : .clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tab == kind ? Color.accentColor : Color.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .background(.bar)
    }

    private var itemScroll: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if isGroupedTab {
                    ForEach(parentEntries) { entry in
                        parentCard(entry)
                    }
                } else {
                    ForEach(flatItems) { item in
                        FlatItemRow(item: item, isSelected: selected.contains(item.id))
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                            .onTapGesture { toggle(item.id) }
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Status / To Do card

    private enum CheckState { case none, some, all }

    private func checkState(_ ids: [UUID]) -> CheckState {
        let chosen = ids.filter { selected.contains($0) }.count
        if chosen == 0 { return .none }
        return chosen == ids.count ? .all : .some
    }

    private func parentCard(_ entry: ParentEntry) -> some View {
        let ids = entry.childIDs
        let state = checkState(ids)
        let isOpen = !words.isEmpty || expanded.contains(entry.id)
        let chosen = ids.filter { selected.contains($0) }.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: entry.item.content.symbol)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.item.content.title).font(.headline)
                    Text(entry.item.content.details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Text(ids.isEmpty
                         ? "Nothing inside yet"
                         : "\(chosen) of \(ids.count) selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if !ids.isEmpty {
                    Button { toggleAll(ids, state: state) } label: {
                        Image(systemName: state == .all ? "checkmark.square.fill"
                                          : state == .some ? "minus.square.fill" : "square")
                            .font(.title2)
                            .foregroundStyle(state == .none ? Color.secondary : Color.accentColor)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Select all items in \(entry.item.content.title)")

                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard !ids.isEmpty, words.isEmpty else { return }
                Haptics.selection()
                withAnimation(.easeInOut(duration: 0.2)) {
                    if expanded.contains(entry.id) { expanded.remove(entry.id) } else { expanded.insert(entry.id) }
                }
            }

            if isOpen && !ids.isEmpty {
                Divider()
                ForEach(entry.groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        if let heading = group.heading {
                            Text(heading)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(group.rows) { row in
                            childRow(row)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(state == .none ? .clear : Color.accentColor, lineWidth: 2)
        }
    }

    private func childRow(_ row: ChildRow) -> some View {
        let isOn = selected.contains(row.id)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: row.icon)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.subheadline.weight(.semibold))
                if !row.details.isEmpty {
                    Text(row.details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: isOn ? "checkmark.square.fill" : "square")
                .font(.title3)
                .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture { toggle(row.id) }
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Empty / search / start

    private var emptyState: some View {
        let searching = !words.isEmpty
        return VStack(spacing: 14) {
            Spacer()
            Image(systemName: searching ? "magnifyingglass" : tab.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(searching ? "No matches" : "No \(tab.title.lowercased()) yet")
                .font(.title3.weight(.semibold))
            Text(searching ? "Try a different keyword." : "Add some in this project, then come back to select them.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search in \(tab.title)", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searchFocused)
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

            if searchFocused {
                Button("Done") { searchFocused = false }
                    .fontWeight(.semibold)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: searchFocused)
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var startButton: some View {
        let total = selectedRows.count
        return Button {
            searchFocused = false
            Haptics.selection()
            showSelection = true
        } label: {
            Text(total == 0 ? "Start" : "Start (\(total) selected)")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(total == 0)
        .padding()
    }

    // MARK: Actions

    private func toggle(_ id: UUID) {
        if selected.contains(id) {
            selected.remove(id)
            Haptics.unchecked()
        } else {
            selected.insert(id)
            Haptics.completed()
        }
    }

    /// If everything is ticked, clear it; otherwise tick everything.
    private func toggleAll(_ ids: [UUID], state: CheckState) {
        if state == .all {
            ids.forEach { selected.remove($0) }
            Haptics.unchecked()
        } else {
            ids.forEach { selected.insert($0) }
            Haptics.completed()
        }
    }
}

// MARK: - Note / Reminder row

private struct FlatItemRow: View {
    let item: ProjectItem
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.content.symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
                .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                if item.kind == .reminder {
                    Label(item.reminderDate.reminderLabel, systemImage: "bell")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.content.title).font(.headline)
                Text(item.content.details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Spacer(minLength: 8)

            Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(isSelected ? Color.accentColor : .clear, lineWidth: 2)
        }
    }
}

// MARK: - Selected items sheet

private struct SelectedItemsSheet: View {
    let data: ProjectDataStore
    let todo: ToDoDataStore
    let status: StatusDataStore
    @Binding var selected: Set<UUID>

    @Environment(\.dismiss) private var dismiss
    @State private var showForm = false

    private var rows: [DocSelectedRow] {
        DocSelection.rows(data: data, todo: todo, status: status, selected: selected)
    }

    var body: some View {
        let all = rows
        NavigationStack {
            VStack(spacing: 0) {
                List {
                    ForEach(ItemKind.allCases) { kind in
                        let group = all.filter { $0.kind == kind }
                        if !group.isEmpty {
                            Section("\(kind.title) (\(group.count))") {
                                ForEach(group) { row in
                                    HStack(spacing: 12) {
                                        Image(systemName: row.icon)
                                            .foregroundStyle(Color.accentColor)
                                            .frame(width: 28)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.title).font(.headline)
                                            if !row.details.isEmpty {
                                                Text(row.details)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                            if !row.context.isEmpty {
                                                Text(row.context)
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                        Button { remove(row) } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.red)
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel("Remove \(row.title)")
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) { remove(row) } label: {
                                            Label("Remove", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)

                Button {
                    Haptics.selection()
                    showForm = true
                } label: {
                    Text("Continue")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
            }
            .navigationTitle("Selected (\(all.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showForm) {
                DocumentNameForm(itemCount: all.count) { name in
                    DocComposer.message(name: name, rows: rows)
                }
            }
            .onChange(of: all.count) { _, new in
                if new == 0 { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func remove(_ row: DocSelectedRow) {
        Haptics.unchecked()
        selected.remove(row.id)
    }
}
