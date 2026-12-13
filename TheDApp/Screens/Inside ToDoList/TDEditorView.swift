//
//  TDEditorView.swift
//  TheDApp
//
//  Created by sangam nayak on 13/12/26.
//


//
//  TDEditorView.swift
//  TheDApp
//
//  Create or edit one to-do: title, notes, list, due date and time, priority,
//  repeat, flag and subtasks.
//

import SwiftUI

extension TDPriority {
    var color: Color {
        switch self {
        case .none:   return .secondary
        case .low:    return .green
        case .medium: return .orange
        case .high:   return .red
        }
    }
}

struct TDEditorView: View {
    let store: TDStore
    /// nil when creating.
    let existing: TDItem?
    let defaultListID: UUID

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var notes = ""
    @State private var listID: UUID
    @State private var priority: TDPriority = .none
    @State private var hasDue = false
    @State private var due = TDEditorView.defaultDue()
    @State private var hasTime = false
    @State private var repeatRule: TDRepeat = .never
    @State private var flagged = false
    @State private var subtasks: [TDSubtask] = []
    @State private var newSubtask = ""

    @State private var errorMessage: String?
    @State private var showDeleteAlert = false

    init(store: TDStore, existing: TDItem? = nil, defaultListID: UUID = TDList.inboxID) {
        self.store = store
        self.existing = existing
        self.defaultListID = defaultListID

        let item = existing
        _title = State(initialValue: item?.title ?? "")
        _notes = State(initialValue: item?.notes ?? "")
        _listID = State(initialValue: item?.listID ?? defaultListID)
        _priority = State(initialValue: item?.priority ?? .none)
        _hasDue = State(initialValue: item?.dueDate != nil)
        _due = State(initialValue: item?.dueDate ?? TDEditorView.defaultDue())
        _hasTime = State(initialValue: item?.hasTime ?? false)
        _repeatRule = State(initialValue: item?.repeatRule ?? .never)
        _flagged = State(initialValue: item?.isFlagged ?? false)
        _subtasks = State(initialValue: item?.subtasks ?? [])
    }

    /// One hour from now, on a whole minute.
    private static func defaultDue() -> Date {
        let soon = Date().addingTimeInterval(3600)
        return soon.addingTimeInterval(-TimeInterval(Calendar.current.component(.second, from: soon)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }

                Section {
                    Picker("List", selection: $listID) {
                        ForEach(store.lists) { list in
                            Text(list.name).tag(list.id)
                        }
                    }
                    Toggle("Flag", isOn: $flagged)
                }

                Section("Priority") {
                    Picker("Priority", selection: $priority) {
                        ForEach(TDPriority.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Due") {
                    Toggle("Due date", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Date", selection: $due,
                                   displayedComponents: hasTime ? [.date, .hourAndMinute] : [.date])
                        Toggle("Set a time (adds a notification)", isOn: $hasTime.animation())
                        Picker("Repeat", selection: $repeatRule) {
                            ForEach(TDRepeat.allCases) { rule in
                                Text(rule.title).tag(rule)
                            }
                        }
                    }
                }

                Section("Subtasks") {
                    ForEach($subtasks) { $subtask in
                        HStack {
                            Button {
                                subtask.isDone.toggle()
                            } label: {
                                Image(systemName: subtask.isDone ? "checkmark.circle.fill" : "circle")
                            }
                            .buttonStyle(.borderless)
                            TextField("Subtask", text: $subtask.title)
                        }
                    }
                    .onDelete { subtasks.remove(atOffsets: $0) }

                    HStack {
                        TextField("Add a subtask", text: $newSubtask)
                            .onSubmit(addSubtask)
                        Button(action: addSubtask) {
                            Image(systemName: "plus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .disabled(newSubtask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if existing != nil {
                    Section {
                        Button("Delete To Do", role: .destructive) { showDeleteAlert = true }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(existing == nil ? "New To Do" : "Edit To Do")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .alert("Delete this to-do?", isPresented: $showDeleteAlert) {
                Button("Delete", role: .destructive) {
                    if let existing { store.delete(existing) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It will be permanently deleted. This can't be undone.")
            }
        }
    }

    private func addSubtask() {
        let text = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        subtasks.append(TDSubtask(title: text))
        newSubtask = ""
        Haptics.selection()
    }

    private func save() {
        errorMessage = nil
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { errorMessage = "Please enter a title."; return }

        addSubtask()    // include a subtask that was typed but not added yet

        var item = existing ?? TDItem(title: cleanTitle)
        item.title = cleanTitle
        item.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        item.listID = listID
        item.priority = priority
        item.isFlagged = flagged
        item.subtasks = subtasks.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        item.hasTime = hasDue && hasTime
        item.dueDate = hasDue ? (hasTime ? due : Calendar.current.startOfDay(for: due)) : nil
        item.repeatRule = hasDue ? repeatRule : .never

        if item.hasTime { TDNotifier.requestAuthorization() }

        if existing == nil {
            store.add(item)
            Haptics.adding()
        } else {
            store.update(item)
            Haptics.right()
        }
        dismiss()
    }
}