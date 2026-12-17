//
//  UpcomingReminderCard.swift
//  TheDApp
//
//  The "Up next" widget shown at the top of the Reminders tab: the next few
//  reminders that haven't happened yet, nearest first.
//

import SwiftUI

struct UpcomingReminderCard: View {
    let reminders: [ProjectItem]          // already sorted, upcoming only
    let onSelect: (ProjectItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Up next", systemImage: "bell.badge")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

            if let next = reminders.first {
                Button { onSelect(next) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(next.content.title)
                            .font(.title3.weight(.bold))
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
//                        Text(next.reminderDate.reminderLabel)
//                            .font(.subheadline)
//                        Label(ReminderStatus(due: next.reminderDate, now: Date()).text,
//                              systemImage: "clock")
//                            .font(.caption.weight(.medium))
//                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                let later = Array(reminders.dropFirst().prefix(2))
                if !later.isEmpty {
                    Divider()
                    ForEach(later) { item in
                        Button { onSelect(item) } label: {
                            HStack {
                                Text(item.content.title)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
//                                Text(item.reminderDate.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
//                                    .font(.caption)
//                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text("No upcoming reminders")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor.opacity(0.18), Color.accentColor.opacity(0.06)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }
}
