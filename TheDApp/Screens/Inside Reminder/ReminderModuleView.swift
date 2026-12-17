//
//  ReminderModuleView.swift
//  TheDApp
//
//  The Reminder module: everyday reminders with dates, times, repeats, lists and
//  notifications that have Done and Snooze buttons.
//

import SwiftUI

struct ReminderModuleView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var store = RMStore()
    @State private var filter: RMFilter = .today
    @State private var selectedList: UUID?
    @State private var search = ""
    @AppStorage("rmSort") private var sortRaw = RMSort.date.rawValue

    @State private var showNew = false
    @State private var itemToEdit: RMItem?
    @State private var snoozeTarget: RMItem?
    @State private var listSheet: ListSheet?
    @State private var showClearAlert = false
    @FocusState private var searchFocused: Bool

    private struct ListSheet: Identifiable {
        let id = UUID()
        let list: RMList?
    }

    private var sort: RMSort { RMSort(rawValue: sortRaw) ?? .date }

    private var visibleItems: [RMItem] {
        store.items(filter: filter, listID: selectedList, search: search, sort: sort)
    }

    var body: some View {
        // Refreshes every minute so "Overdue" stays correct.
        TimelineView(.everyMinute) { _ in
            VStack(spacing: 0) {
                header
                top
                content
                addButton
            }
        }
        .sheet(isPresented: $showNew) {
            RMEditorView(store: store, defaultListID: selectedList ?? RMList.inboxID)
        }
        .sheet(item: $itemToEdit) { RMEditorView(store: store, existing: $0) }
        .sheet(item: $listSheet) { RMListEditorView(store: store, existing: $0.list) }
        .confirmationDialog("Snooze", isPresented: Binding(get: { snoozeTarget != nil },
                                                           set: { if !$0 { snoozeTarget = nil } }),
                            presenting: snoozeTarget) { item in
            Button("10 minutes") { snooze(item, minutes: 10) }
            Button("1 hour") { snooze(item, minutes: 60) }
            Button("Tomorrow morning") { snooze(item, minutes: Self.minutesUntilTomorrowMorning()) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.title)
        }
        .alert("Clear completed reminders?", isPresented: $showClearAlert) {
            Button("Clear", role: .destructive) {
                store.clearCompleted()
                Haptics.unchecked()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(store.completedCount) completed reminder\(store.completedCount == 1 ? "" : "s") will be deleted.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back to dashboard")

            Image(systemName: AppModule.reminders.icon)
                .foregroundStyle(AppModule.reminders.color)

            Text("Reminder")
                .font(.title3.weight(.semibold))

            Spacer()

            Menu {
                Picker("Sort by", selection: $sortRaw) {
                    ForEach(RMSort.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle(isOn: Binding(get: { store.showOnWidget }, set: { store.showOnWidget = $0 })) {
                    Label("Show on home-screen widget", systemImage: "rectangle.on.rectangle")
                }
                Divider()
                Button("New List", systemImage: "folder.badge.plus") { listSheet = ListSheet(list: nil) }
                Button("Clear completed", systemImage: "trash", role: .destructive) { showClearAlert = true }
                    .disabled(store.completedCount == 0)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    // MARK: Search, tiles, lists

    private var top: some View {
        VStack(spacing: 12) {
            searchField
            // While typing in the search box, give the room to the results.
            if !searchFocused {
                tiles
                listChips
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search reminders", text: $search)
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
                Button("Done") { searchFocused = false }.fontWeight(.semibold)
            }
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(RMFilter.allCases) { f in
                let selected = filter == f
                Button {
                    if filter != f { Haptics.selection() }
                    filter = f
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: f.icon)
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(f.color, in: Circle())
                        Text(f.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Text("\(store.count(f))")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(f == .overdue && store.count(f) > 0 ? .red : .primary)
                    }
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(selected ? f.color : .clear, lineWidth: 2)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var listChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All lists", color: .accentColor, selected: selectedList == nil) { selectedList = nil }

                ForEach(store.lists) { list in
                    chip(list.name, color: list.color, selected: selectedList == list.id, count: store.openCount(in: list)) {
                        selectedList = (selectedList == list.id) ? nil : list.id
                    }
                    .contextMenu {
                        Button("Edit list", systemImage: "pencil") { listSheet = ListSheet(list: list) }
                    }
                }

                Button { listSheet = ListSheet(list: nil) } label: {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.bold))
                        .padding(8)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New list")
            }
        }
    }

    private func chip(_ title: String, color: Color, selected: Bool, count: Int? = nil,
                      action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(selected ? Color.white : color).frame(width: 8, height: 8)
                Text(title).font(.footnote.weight(.semibold))
                if let count, count > 0 {
                    Text("\(count)").font(.caption2.weight(.bold)).opacity(0.7)
                }
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? color : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: List

    @ViewBuilder
    private var content: some View {
        let items = visibleItems
        if items.isEmpty {
            emptyState
        } else {
            List {
                ForEach(RMSection.allCases) { section in
                    let rows = items.filter { RMSection.of($0) == section }
                    if !rows.isEmpty {
                        Section {
                            ForEach(rows) { item in row(item) }
                        } header: {
                            Text(section.title)
                                .foregroundStyle(section == .overdue ? Color.red : Color.secondary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func row(_ item: RMItem) -> some View {
        RMRow(item: item,
              list: store.list(for: item.listID),
              onToggle: { toggle(item) })
            .contentShape(Rectangle())
            .onTapGesture { itemToEdit = item }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    store.delete(item)
                    Haptics.unchecked()
                } label: { Label("Delete", systemImage: "trash") }

                if !item.isDone {
                    Button { snoozeTarget = item } label: { Label("Snooze", systemImage: "moon.zzz") }
                        .tint(.indigo)
                }
            }
            .swipeActions(edge: .leading) {
                Button {
                    Haptics.selection()
                    store.toggleFlag(item)
                } label: { Label(item.isFlagged ? "Unflag" : "Flag", systemImage: "flag") }
                    .tint(.orange)
            }
    }

    private var emptyState: some View {
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(spacing: 12) {
            Spacer()
            Image(systemName: searching ? "magnifyingglass" : filter.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(searching ? "No matches" : emptyTitle)
                .font(.title3.weight(.semibold))
            Text(searching ? "Try a different word." : "Tap New Reminder to add one.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }

    private var emptyTitle: String {
        switch filter {
        case .today:     return "Nothing due today"
        case .overdue:   return "Nothing overdue"
        case .scheduled: return "No scheduled reminders"
        case .flagged:   return "No flagged reminders"
        case .all:       return "No reminders yet"
        case .done:      return "Nothing completed yet"
        }
    }

    private var addButton: some View {
        Button {
            Haptics.selection()
            showNew = true
        } label: {
            Label("New Reminder", systemImage: "plus")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding()
        .background(.bar)
    }

    // MARK: Actions

    private func toggle(_ item: RMItem) {
        if item.isDone { Haptics.unchecked() } else { Haptics.completed() }
        store.toggleDone(item)
    }

    private func snooze(_ item: RMItem, minutes: Int) {
        Haptics.selection()
        store.snooze(item, minutes: minutes)
        RMNotifier.requestAuthorization()
    }

    private static func minutesUntilTomorrowMorning() -> Int {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        return max(1, Int(nine.timeIntervalSinceNow / 60))
    }
}

// MARK: - Row

private struct RMRow: View {
    let item: RMItem
    let list: RMList
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.isDone ? Color.green : item.priority == .none ? Color.secondary : item.priority.color)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isDone ? "Mark as not done" : "Mark as done")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if item.priority != .none {
                        Text(item.priority.marks)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(item.priority.color)
                    }
                    Text(item.title)
                        .font(.body)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
                }

                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 8) {
                    if item.date != nil {
                        Label(RMFormat.when(item), systemImage: "clock")
                            .foregroundStyle(item.isOverdue() ? Color.red : Color.secondary)
                    }
                    if item.repeatRule != .none {
                        Label(item.repeatSummary, systemImage: "repeat")
                    }
                    if item.snoozeActive, let until = item.snoozedUntil {
                        Label("Snoozed to \(until.formatted(date: .omitted, time: .shortened))", systemImage: "moon.zzz")
                            .foregroundStyle(.indigo)
                    }
                    if item.isFlagged {
                        Image(systemName: "flag.fill").foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                if list.id != RMList.inboxID {
                    HStack(spacing: 5) {
                        Circle().fill(list.color).frame(width: 7, height: 7)
                        Text(list.name)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }
}
