//
//  EditTaskView.swift
//  TheDApp
//
//  Tick what to change (title, description, priority) and save.
//

import SwiftUI

struct EditTaskView: View {
    let todo: ToDoDataStore
    let task: TaskItem

    @Environment(\.dismiss) private var dismiss

    @State private var editTitle = false
    @State private var editDetails = false
    @State private var editPriority = false

    @State private var title: String
    @State private var details: String
    @State private var priority: TaskPriority

    @State private var errorMessage: String?

    init(todo: ToDoDataStore, task: TaskItem) {
        self.todo = todo
        self.task = task
        _title = State(initialValue: task.title)
        _details = State(initialValue: task.details)
        _priority = State(initialValue: task.priority)
    }

    private var anySelected: Bool { editTitle || editDetails || editPriority }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select what you want to change") {
                    CheckRow(title: "Title", isOn: $editTitle)
                    if editTitle {
                        TextField("Task title", text: $title)
                    }

                    CheckRow(title: "Description", isOn: $editDetails)
                    if editDetails {
                        TextField("Description", text: $details, axis: .vertical)
                            .lineLimit(3...6)
                    }

                    CheckRow(title: "Priority", isOn: $editPriority)
                    if editPriority {
                        PriorityPicker(selection: Binding<TaskPriority?>(
                            get: { priority },
                            set: { priority = $0 ?? priority }
                        ))
                        .padding(.vertical, 4)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .animation(.default, value: [editTitle, editDetails, editPriority])
            .navigationTitle("Edit Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!anySelected)
                }
            }
        }
    }

    private func save() {
        errorMessage = nil

        if editTitle, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please enter a title."; return
        }
        if editDetails, details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please add a short description."; return
        }

        do {
            try todo.updateTask(
                task,
                title: editTitle ? title.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                details: editDetails ? details.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                priority: editPriority ? priority : nil
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
