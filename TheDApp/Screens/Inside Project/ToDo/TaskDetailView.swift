//
//  TaskDetailView.swift
//  TheDApp
//
//  Opens when a task is tapped: the complete title, description and details.
//

import SwiftUI

struct TaskDetailView: View {
    let task: TaskItem

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Title
                    Text(task.title)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .strikethrough(task.isDone)
                        .textSelection(.enabled)

                    // Priority and status
                    HStack(spacing: 10) {
                        chip(task.priority.title, color: task.priority.color, dot: true)
                        chip(task.isDone ? "Done" : "Pending",
                             color: task.isDone ? .green : .secondary,
                             systemImage: task.isDone ? "checkmark.circle.fill" : "circle")
                    }

                    if task.isPre {
                        Label("Carried over from an earlier day", systemImage: "clock.arrow.circlepath")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }

                    // Full description
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Description")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(task.details)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                    // Created
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Created")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(task.createdAt.formatted(
                            .dateTime.weekday(.wide).day().month(.wide).year().hour().minute()))
                            .font(.subheadline)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Task Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func chip(_ text: String, color: Color, dot: Bool = false, systemImage: String? = nil) -> some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(color).frame(width: 10, height: 10)
            } else if let systemImage {
                Image(systemName: systemImage).foregroundStyle(color)
            }
            Text(text).font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }
}
