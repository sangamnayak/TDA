//
//  ReminderDetailView.swift
//  TheDApp
//
//  Opens when a reminder is tapped: the complete title, description, when it is due
//  and when it was added.
//

import SwiftUI

struct ReminderDetailView: View {
    let item: ProjectItem

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.content.symbol)
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 48, height: 48)
                            .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

                        Text(item.content.title)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .textSelection(.enabled)
                    }

                    // Re-evaluated every minute so "In 5 minutes" turns into "Passed" on its own.
//                    TimelineView(.everyMinute) { context in
//                        let status = ReminderStatus(due: item.reminderDate, now: context.date)
//                        VStack(alignment: .leading, spacing: 6) {
//                            Text("Remind at")
//                                .font(.footnote.weight(.semibold))
//                                .foregroundStyle(.secondary)
//                            Text(item.reminderDate.reminderLabel)
//                                .font(.title3.weight(.semibold))
//                            Label(status.text, systemImage: status.icon)
//                                .font(.subheadline.weight(.medium))
//                                .foregroundStyle(status.color)
//                        }
//                        .frame(maxWidth: .infinity, alignment: .leading)
//                        .padding(16)
//                        .background(status.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
//                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Description")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.content.details)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Added")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.content.createdAt.reminderLabel)
                            .font(.subheadline)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Shared helpers for the Reminders screens

extension Date {
    /// "Thursday, 10 Dec 2026 at 9:30 PM"
    var reminderLabel: String {
        formatted(.dateTime.weekday(.wide).day().month(.abbreviated).year().hour().minute())
    }
}

/// How far away a reminder is, in words, with a colour.
struct ReminderStatus {
    let text: String
    let icon: String
    let color: Color

    init(due: Date, now: Date) {
        if due >= now {
            text = "Due " + due.formatted(.relative(presentation: .named, unitsStyle: .wide))
            icon = "bell"
            color = .accentColor
        } else {
            text = "Passed " + due.formatted(.relative(presentation: .named, unitsStyle: .wide))
            icon = "bell.slash"
            color = .secondary
        }
    }
}
