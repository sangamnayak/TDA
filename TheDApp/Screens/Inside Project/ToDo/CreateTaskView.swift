//
//  CreateTaskView.swift
//  TheDApp
//
//  Task creation: title -> description -> priority dot -> Create.
//

import SwiftUI

struct CreateTaskView: View {
    let list: DayList
    let todo: ToDoDataStore

    @Environment(\.dismiss) private var dismiss

    private enum Step: Int { case title, details, priority }

    @State private var step: Step = .title
    @State private var title = ""
    @State private var details = ""
    @State private var priority: TaskPriority?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header

            content

            Spacer()

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button(action: next) {
                Text(step == .priority ? "Create" : "Next")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            Button {
                errorMessage = nil
                if let previous = Step(rawValue: step.rawValue - 1) {
                    step = previous
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: step == .title ? "xmark" : "chevron.left")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Text("Task · Step \(step.rawValue + 1) of 3")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .title:
            question("Task title", subtitle: "What needs to be done?") {
                TextField("Title", text: $title).itemInputStyle()
            }

        case .details:
            question("Add a description", subtitle: "A few words about this task.") {
                TextField("Description", text: $details, axis: .vertical)
                    .lineLimit(3...6)
                    .itemInputStyle()
            }

        case .priority:
            question("How important is it?", subtitle: "Red is highly important. Green is very less important.") {
                PriorityPicker(selection: $priority)
            }
        }
    }

    private func question<Fields: View>(_ title: String, subtitle: String,
                                        @ViewBuilder fields: () -> Fields) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            fields()
        }
    }

    // MARK: - Navigation & validation

    private func next() {
        errorMessage = nil

        switch step {
        case .title:
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please enter a title."; return
            }
            step = .details

        case .details:
            guard !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please add a short description."; return
            }
            step = .priority

        case .priority:
            guard let priority else {
                errorMessage = "Please tap a coloured dot to set the priority."; return
            }
            do {
                try todo.addTask(in: list,
                                 title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                 details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                                 priority: priority)
                Haptics.adding()
                dismiss()
            } catch {
                Haptics.wrong()
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Four coloured dots: red, orange, yellow, green.
struct PriorityPicker: View {
    @Binding var selection: TaskPriority?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 20) {
                ForEach(TaskPriority.allCases) { priority in
                    Button { selection = priority } label: {
                        Circle()
                            .fill(priority.color)
                            .frame(width: 40, height: 40)
                            .overlay {
                                if selection == priority {
                                    Circle()
                                        .stroke(Color.primary, lineWidth: 3)
                                        .padding(-6)
                                }
                            }
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(priority.title)
                    .accessibilityAddTraits(selection == priority ? .isSelected : [])
                }
            }

            Text(selection?.title ?? "Tap a dot to choose")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
