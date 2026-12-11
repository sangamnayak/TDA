//
//  UpcomingRemindersWidget.swift
//  TheDAppWidget
//
//  Home-screen widget: the next reminder (small) or the next three (medium).
//  Reads only what the user allowed the app to share (see WidgetShare).
//

import WidgetKit
import SwiftUI

struct ReminderEntry: TimelineEntry {
    let date: Date
    let reminders: [WidgetReminder]      // upcoming as of `date`, nearest first
    var problem: String? = nil           // why there is nothing to show, when it is a setup problem
}

struct ReminderProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReminderEntry {
        ReminderEntry(date: Date(), reminders: [
            WidgetReminder(id: UUID(), projectID: UUID(), title: "Team meeting",
                           due: Date().addingTimeInterval(3600))
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (ReminderEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReminderEntry>) -> Void) {
        let now = Date()
        let (all, problem) = loadShared()
        let upcoming = all.filter { $0.due > now }.sorted { $0.due < $1.due }

        // One entry now, and one right after each reminder passes, so the widget moves on by itself.
        var entries = [ReminderEntry(date: now, reminders: upcoming, problem: problem)]
        for reminder in upcoming.prefix(10) {
            entries.append(ReminderEntry(date: reminder.due,
                                         reminders: upcoming.filter { $0.due > reminder.due }))
        }

        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }

    private func currentEntry() -> ReminderEntry {
        let now = Date()
        let (all, problem) = loadShared()
        let upcoming = all.filter { $0.due > now }.sorted { $0.due < $1.due }
        return ReminderEntry(date: now, reminders: upcoming, problem: problem)
    }

    /// The shared reminders, or a short reason why there are none.
    private func loadShared() -> ([WidgetReminder], String?) {
        switch WidgetShare.status() {
        case .ok(let list): return (list, nil)
        case .noGroup:      return ([], "Can't reach the app's shared folder. Add the App Group to the widget target.")
        case .noKey:        return ([], "Can't read the key. Add Keychain Sharing to both targets.")
        case .unreadable:   return ([], "Shared data can't be read. Turn the switch off and on again in the app.")
        case .noData:       return ([], "Nothing shared yet. Turn the widget on in a Reminders tab and add a future reminder.")
        }
    }
}

struct ReminderWidgetView: View {
    let entry: ReminderEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium: medium
        default:            small
        }
    }

    // MARK: Small

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if let next = entry.reminders.first {
                Text(next.title)
                    .font(.headline)
                    .lineLimit(3)
                Spacer(minLength: 0)
                Text(next.due, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(next.due, style: .relative)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            } else {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Medium

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if entry.reminders.isEmpty {
                emptyState
            } else {
                ForEach(entry.reminders.prefix(3)) { reminder in
                    HStack(alignment: .firstTextBaseline) {
                        Text(reminder.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(reminder.due, format: .dateTime.day().month(.abbreviated).hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Pieces

    private var header: some View {
        Label("Up next", systemImage: "bell.badge")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text(entry.problem == nil ? "No upcoming reminders" : "Widget not ready")
                .font(.subheadline.weight(.semibold))
            Text(entry.problem ?? "Allow the widget from a project's Reminders tab.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

@main
struct UpcomingRemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShare.widgetKind, provider: ReminderProvider()) { entry in
            ReminderWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Upcoming reminders")
        .description("Your next reminders, from the projects you allow.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
