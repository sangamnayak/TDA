//
//  WidgetRow.swift
//  TheDApp
//
//  Created by sangam nayak on 13/12/26.
//


//
//  UpcomingRemindersWidget.swift
//  TheDAppWidget
//
//  Home-screen widget: what's coming up, from two places in one list:
//    - reminders the user allowed the app to share (see WidgetShare), and
//    - open to-dos from the To Do List module (see TodoShared).
//  Small shows the next one; medium shows the next three.
//

import WidgetKit
import SwiftUI

// MARK: - One line in the widget

struct WidgetRow: Identifiable {
    enum Kind { case reminder, todo }

    let id: String
    let kind: Kind
    let title: String
    let due: Date?
    let hasTime: Bool
    let isOverdue: Bool
    let priority: TDPriority
}

struct UpcomingEntry: TimelineEntry {
    let date: Date
    let rows: [WidgetRow]
    var problem: String? = nil           // a setup problem that explains an empty widget
}

// MARK: - Provider

struct UpcomingProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpcomingEntry {
        UpcomingEntry(date: Date(), rows: [
            WidgetRow(id: "a", kind: .reminder, title: "Team meeting",
                      due: Date().addingTimeInterval(3600), hasTime: true, isOverdue: false, priority: .none),
            WidgetRow(id: "b", kind: .todo, title: "Buy groceries",
                      due: Date().addingTimeInterval(7200), hasTime: true, isOverdue: false, priority: .medium)
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (UpcomingEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : makeEntries(now: Date()).first!)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingEntry>) -> Void) {
        let now = Date()
        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: makeEntries(now: now), policy: .after(refresh)))
    }

    // MARK: Building entries

    private struct Sources {
        let reminders: [WidgetReminder]
        let todos: [TDItem]
        let problem: String?
    }

    private func loadSources() -> Sources {
        var reminders: [WidgetReminder] = []
        var problem: String?

        switch WidgetShare.status() {
        case .ok(let list): reminders = list
        case .noGroup:      problem = "Can't reach the app's shared folder. Add the App Group to the widget target."
        case .noKey:        problem = "Can't read the key. Add Keychain Sharing to both targets."
        case .unreadable:   problem = "Shared data can't be read. Turn the switch off and on again in the app."
        case .noData:       break      // nothing shared yet is normal when only to-dos are used
        }

        let payload = TDFile.load()
        let todos = payload.showOnWidget ? payload.items.filter { !$0.isDone } : []
        return Sources(reminders: reminders, todos: todos, problem: problem)
    }

    /// One entry now, and one at each moment the list changes (a reminder passes, a to-do becomes overdue).
    private func makeEntries(now: Date) -> [UpcomingEntry] {
        let sources = loadSources()

        var moments: [Date] = sources.reminders.map(\.due).filter { $0 > now }
        let calendar = Calendar.current
        for todo in sources.todos {
            guard let due = todo.dueDate else { continue }
            if todo.hasTime, due > now {
                moments.append(due)
            } else if !todo.hasTime,
                      let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due)),
                      midnight > now {
                moments.append(midnight)
            }
        }
        let times = Array(Set(moments)).sorted().prefix(12)

        return ([now] + times).map { moment in
            UpcomingEntry(date: moment, rows: rows(at: moment, sources: sources),
                          problem: moment == now ? sources.problem : nil)
        }
    }

    /// Overdue to-dos first, then everything by due time (reminders and to-dos mixed),
    /// then to-dos without a date by priority.
    private func rows(at date: Date, sources: Sources) -> [WidgetRow] {
        var dated: [WidgetRow] = sources.reminders
            .filter { $0.due > date }
            .map { WidgetRow(id: "r\($0.id)", kind: .reminder, title: $0.title, due: $0.due,
                             hasTime: true, isOverdue: false, priority: .none) }

        var undated: [TDItem] = []
        for todo in sources.todos {
            if let due = todo.dueDate {
                dated.append(WidgetRow(id: "t\(todo.id)", kind: .todo, title: todo.title, due: due,
                                       hasTime: todo.hasTime, isOverdue: todo.isOverdue(at: date),
                                       priority: todo.priority))
            } else {
                undated.append(todo)
            }
        }

        dated.sort { a, b in
            if a.isOverdue != b.isOverdue { return a.isOverdue }
            return (a.due ?? .distantFuture) < (b.due ?? .distantFuture)
        }

        let loose = undated
            .sorted { $0.priority.rawValue != $1.priority.rawValue
                ? $0.priority.rawValue > $1.priority.rawValue : $0.createdAt < $1.createdAt }
            .map { WidgetRow(id: "t\($0.id)", kind: .todo, title: $0.title, due: nil,
                             hasTime: false, isOverdue: false, priority: $0.priority) }

        return Array((dated + loose).prefix(8))
    }
}

// MARK: - Views

struct UpcomingWidgetView: View {
    let entry: UpcomingEntry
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
            if let next = entry.rows.first {
                Text(next.title)
                    .font(.headline)
                    .lineLimit(3)
                Spacer(minLength: 0)
                timeLabel(next)
                    .font(.caption.weight(.semibold))
                if entry.rows.count > 1 {
                    Text("+\(entry.rows.count - 1) more")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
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
            if entry.rows.isEmpty {
                emptyState
            } else {
                ForEach(entry.rows.prefix(3)) { row in
                    HStack(spacing: 8) {
                        icon(for: row)
                        Text(row.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        timeLabel(row)
                            .font(.caption)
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

    @ViewBuilder
    private func icon(for row: WidgetRow) -> some View {
        switch row.kind {
        case .reminder:
            Image(systemName: "bell.fill").font(.caption).foregroundStyle(Color.accentColor)
        case .todo:
            Image(systemName: "checkmark.circle").font(.caption).foregroundStyle(priorityColor(row.priority))
        }
    }

    private func priorityColor(_ priority: TDPriority) -> Color {
        switch priority {
        case .none:   return .secondary
        case .low:    return .green
        case .medium: return .orange
        case .high:   return .red
        }
    }

    @ViewBuilder
    private func timeLabel(_ row: WidgetRow) -> some View {
        if row.isOverdue {
            Text("Overdue").foregroundStyle(.red)
        } else if let due = row.due {
            if row.hasTime {
                Text(due, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .foregroundStyle(.secondary)
            } else {
                Text(due, format: .dateTime.day().month(.abbreviated))
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("No date").foregroundStyle(.secondary)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text(entry.problem == nil ? "Nothing coming up" : "Widget not ready")
                .font(.subheadline.weight(.semibold))
            Text(entry.problem ?? "Add reminders or to-dos in the app.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

struct UpcomingRemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShare.widgetKind, provider: UpcomingProvider()) { entry in
            UpcomingWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Up next")
        .description("Your next reminders and to-dos.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
