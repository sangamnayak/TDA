//
//  RMEditorView.swift
//  TheDApp
//
//  Create or edit a reminder: title, notes, date and time, repeat, early alert,
//  list, priority and flag.
//

import SwiftUI

struct RMEditorView: View {
    let store: RMStore
    var existing: RMItem? = nil
    var defaultListID: UUID = RMList.inboxID

    @Environment(\.dismiss) private var dismiss
    @State private var item: RMItem
    @State private var hasDate: Bool
    @State private var dateValue: Date
    @State private var showDelete = false
    @FocusState private var titleFocused: Bool

    init(store: RMStore, existing: RMItem? = nil, defaultListID: UUID = RMList.inboxID) {
        self.store = store
        self.existing = existing
        self.defaultListID = defaultListID
        _item = State(initialValue: existing ?? RMItem(title: "", listID: defaultListID))
        _hasDate = State(initialValue: existing == nil ? true : existing?.date != nil)
        _dateValue = State(initialValue: existing?.date ?? Self.nextHour())
    }

    private var trimmedTitle: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $item.title, axis: .vertical)
                        .focused($titleFocused)
                    TextField("Notes", text: $item.notes, axis: .vertical)
                        .lineLimit(2...6)
                }

                whenSection
                repeatSection

                Section("Details") {
                    Picker("List", selection: $item.listID) {
                        ForEach(store.lists) { list in
                            Label {
                                Text(list.name)
                            } icon: {
                                Image(systemName: "circle.fill").foregroundStyle(list.color)
                            }
                            .tag(list.id)
                        }
                    }
                    Picker("Priority", selection: $item.priority) {
                        ForEach(RMPriority.allCases) { p in Text(p.title).tag(p) }
                    }
                    Toggle("Flag", isOn: $item.isFlagged)
                }

                if existing != nil {
                    Section {
                        Button("Delete Reminder", role: .destructive) { showDelete = true }
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Reminder" : "Edit Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(trimmedTitle.isEmpty)
                }
            }
            .alert("Delete this reminder?", isPresented: $showDelete) {
                Button("Delete", role: .destructive) {
                    if let existing { store.delete(existing) }
                    Haptics.unchecked()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear { if existing == nil { titleFocused = true } }
        }
    }

    // MARK: Sections

    private var whenSection: some View {
        Section {
            Toggle("Date", isOn: $hasDate.animation())

            if hasDate {
                DatePicker("Day", selection: $dateValue, displayedComponents: .date)
                Toggle("Time", isOn: $item.hasTime.animation())
                if item.hasTime {
                    DatePicker("At", selection: $dateValue, displayedComponents: .hourAndMinute)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        quick("In 1 hour") { Self.inOneHour() }
                        quick("Tonight") { Self.tonight() }
                        quick("Tomorrow") { Self.tomorrowMorning() }
                        quick("Next week") { Self.nextWeek() }
                    }
                }

                Picker("Early alert", selection: $item.earlyMinutes) {
                    ForEach(RMEarly.options, id: \.minutes) { Text($0.title).tag($0.minutes) }
                }
            }
        } header: {
            Text("When")
        } footer: {
            if hasDate, !item.hasTime {
                Text("Without a time, you are reminded at 9:00 AM that day.")
            }
        }
    }

    @ViewBuilder
    private var repeatSection: some View {
        if hasDate {
            Section("Repeat") {
                Picker("Repeat", selection: $item.repeatRule.animation()) {
                    ForEach(RMRepeat.allCases) { r in Text(r.title).tag(r) }
                }
                if item.repeatRule == .custom {
                    weekdayPicker
                }
            }
        }
    }

    private var weekdayPicker: some View {
        let cal = Calendar.current
        let order = (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }       // 1 = Sunday
        let names = cal.veryShortWeekdaySymbols
        return HStack(spacing: 6) {
            ForEach(order, id: \.self) { day in
                let on = item.customDays.contains(day)
                Button {
                    Haptics.selection()
                    if on { item.customDays.removeAll { $0 == day } } else { item.customDays.append(day) }
                } label: {
                    Text(names[day - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
    }

    private func quick(_ title: String, _ date: @escaping () -> Date) -> some View {
        Button {
            Haptics.selection()
            withAnimation {
                dateValue = date()
                item.hasTime = true
            }
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Save

    private func save() {
        var result = item
        result.title = trimmedTitle
        if hasDate {
            result.date = result.hasTime ? dateValue : Calendar.current.startOfDay(for: dateValue)
            if result.repeatRule == .custom, result.customDays.isEmpty {
                result.customDays = [Calendar.current.component(.weekday, from: dateValue)]
            }
        } else {
            result.date = nil
            result.repeatRule = .none
            result.earlyMinutes = 0
        }
        // A changed date cancels an old snooze.
        if existing?.date != result.date { result.snoozedUntil = nil }
        result.customDays.sort()

        if existing == nil { store.add(result) } else { store.update(result) }
        if result.date != nil { RMNotifier.requestAuthorization() }
        Haptics.adding()
        dismiss()
    }

    // MARK: Dates

    private static func nextHour() -> Date {
        let cal = Calendar.current
        let next = cal.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        return cal.date(bySettingHour: cal.component(.hour, from: next), minute: 0, second: 0, of: next) ?? next
    }

    private static func inOneHour() -> Date {
        let t = Date().addingTimeInterval(3600)
        return Calendar.current.date(bySetting: .second, value: 0, of: t) ?? t
    }

    private static func tonight() -> Date {
        let cal = Calendar.current
        let eight = cal.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
        return eight > Date() ? eight : (cal.date(byAdding: .day, value: 1, to: eight) ?? eight)
    }

    private static func tomorrowMorning() -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private static func nextWeek() -> Date {
        let cal = Calendar.current
        let week = cal.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: week) ?? week
    }
}

// MARK: - List editor

/// Create or edit a list: a name and a color.
struct RMListEditorView: View {
    let store: RMStore
    var existing: RMList? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var colorName: String
    @State private var showDelete = false

    init(store: RMStore, existing: RMList? = nil) {
        self.store = store
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _colorName = State(initialValue: existing?.colorName ?? "blue")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("List name", text: $name)
                }
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                        ForEach(RMList.colorNames, id: \.self) { c in
                            Button {
                                Haptics.selection()
                                colorName = c
                            } label: {
                                Circle()
                                    .fill(RMList.color(named: c))
                                    .frame(width: 38, height: 38)
                                    .overlay {
                                        if c == colorName {
                                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if let existing, existing.id != RMList.inboxID {
                    Section {
                        Button("Delete List", role: .destructive) { showDelete = true }
                    } footer: {
                        Text("Its reminders move to “Reminders”.")
                    }
                }
            }
            .navigationTitle(existing == nil ? "New List" : "Edit List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let existing { store.updateList(existing, name: name, colorName: colorName) }
                        else { store.addList(name: name, colorName: colorName) }
                        Haptics.adding()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert("Delete this list?", isPresented: $showDelete) {
                Button("Delete", role: .destructive) {
                    if let existing { store.deleteList(existing) }
                    Haptics.unchecked()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium])
    }
}
