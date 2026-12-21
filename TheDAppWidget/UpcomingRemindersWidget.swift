//
//  UpcomingRemindersWidget.swift
//  TheDAppWidget
//
//  Two home-screen widgets in the style of the Weather widget:
//    - Reminders  (open reminders of the Reminder module, see RMShared)
//    - To Do      (open to-dos of the To Do List module, see TodoShared)
//
//  Put one on top of the other on the home screen to make a stack. Swiping up or down on
//  the stack switches between Reminders and To Do, and iOS draws the page dots on the right.
//
//  Small:  title, big "today" count, the next item.
//  Medium: the same on the left, the next four items on the right.
//  Large:  counts and a longer list.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Data

struct WidgetRow: Identifiable {
    enum Kind { case reminder, todo }

    let id: String
    let kind: Kind
    let title: String
    let due: Date?
    let hasTime: Bool
    let isOverdue: Bool
    let priority: TDPriority
    var subtasks: [TDSubtask] = []

    var pendingSubtasks: [TDSubtask] { subtasks.filter { !$0.isDone } }
}

struct UpcomingEntry: TimelineEntry {
    let date: Date
    /// Each list is ordered: overdue first, then by time, then undated to-dos by priority.
    let reminders: [WidgetRow]
    let todos: [WidgetRow]
    let remindersToday: Int
    /// Overdue to-dos plus to-dos due today.
    let todosToday: Int
    let overdueCount: Int
    var problem: String? = nil           // a setup problem that explains empty Reminders
    var todoProblem: String? = nil       // why there are no to-dos to show
    var page: WidgetPage = .reminders    // page shown by the tap-to-switch widget
}

enum WidgetPage: String {
    case reminders, todo

    var other: WidgetPage { self == .reminders ? .todo : .reminders }

    var title: String { self == .reminders ? "Reminders" : "To Do" }
    var icon: String { self == .reminders ? "bell.fill" : "checklist" }
}

// MARK: - Provider (shared by both widgets)

struct UpcomingProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpcomingEntry {
        let now = Date()
        let reminder = WidgetRow(id: "a", kind: .reminder, title: "Team meeting",
                                 due: now.addingTimeInterval(3600), hasTime: true, isOverdue: false, priority: .none)
        let todo = WidgetRow(id: "b", kind: .todo, title: "Buy groceries",
                             due: now.addingTimeInterval(7200), hasTime: true, isOverdue: false, priority: .medium)
        let late = WidgetRow(id: "c", kind: .todo, title: "Pay electricity bill",
                             due: now.addingTimeInterval(-86400), hasTime: false, isOverdue: true, priority: .high)
        return UpcomingEntry(date: now, reminders: [reminder], todos: [late, todo],
                             remindersToday: 1, todosToday: 2, overdueCount: 1)
    }

    func getSnapshot(in context: Context, completion: @escaping (UpcomingEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : makeEntries(now: Date()).first!)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingEntry>) -> Void) {
        let now = Date()
        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: makeEntries(now: now), policy: .after(refresh)))
    }

    // MARK: Sources

    private struct Sources {
        let reminders: [RMItem]
        let todos: [TDItem]
        let problem: String?
        let todoProblem: String?
    }

    private func loadSources() -> Sources {
        var reminders: [RMItem] = []
        var problem: String?

        switch RMFile.status() {
        case .ok(let payload):
            if payload.showOnWidget {
                reminders = payload.items.filter { !$0.isDone && $0.dueMoment != nil }
            } else {
                problem = "Turned off. Switch on \"Show on home-screen widget\" in the Reminder menu."
            }
        case .noGroup:    problem = "Can't reach the app's shared folder. Add the App Group to both targets."
        case .noFile:     problem = "No reminders yet. Open Reminder in the app and add one."
        case .unreadable: problem = "Can't read the saved reminders. Open Reminder in the app once."
        }

        var todos: [TDItem] = []
        var todoProblem: String?

        switch TDFile.status() {
        case .ok(let payload):
            if payload.showOnWidget {
                todos = payload.items.filter { !$0.isDone }
            } else {
                todoProblem = "Turned off. Switch on \"Show on home-screen widget\" in the To Do List menu."
            }
        case .noGroup:    todoProblem = "Can't reach the app's shared folder. Add the App Group to both targets."
        case .noFile:     todoProblem = "No to-dos saved yet. Open To Do List in the app and add one."
        case .unreadable: todoProblem = "Can't read the saved to-dos. Open the To Do List in the app once."
        }

        return Sources(reminders: reminders, todos: todos, problem: problem, todoProblem: todoProblem)
    }

    // MARK: Entries

    /// One entry now, and one at each moment the content changes
    /// (a reminder passes, a to-do becomes overdue), so the widget moves on by itself.
    private func makeEntries(now: Date) -> [UpcomingEntry] {
        let sources = loadSources()
        let calendar = Calendar.current

        var moments: [Date] = sources.reminders.compactMap(\.dueMoment).filter { $0 > now }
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

        return ([now] + times).map { entry(at: $0, sources: sources, isNow: $0 == now) }
    }

    private func entry(at date: Date, sources: Sources, isNow: Bool) -> UpcomingEntry {
        let calendar = Calendar.current

        let reminderRows = sources.reminders.map { item in
            WidgetRow(id: "r\(item.id)", kind: .reminder, title: item.title, due: item.dueMoment,
                      hasTime: item.hasTime, isOverdue: item.isOverdue(at: date),
                      priority: Self.widgetPriority(item.priority))
        }

        let todoRows = sources.todos.map {
            WidgetRow(id: "t\($0.id)", kind: .todo, title: $0.title, due: $0.dueDate,
                      hasTime: $0.hasTime, isOverdue: $0.isOverdue(at: date), priority: $0.priority,
                      subtasks: $0.subtasks)
        }

        let remindersToday = reminderRows.filter { row in
            row.isOverdue || (row.due.map { calendar.isDate($0, inSameDayAs: date) } ?? false)
        }.count
        let todosToday = todoRows.filter { row in
            row.isOverdue || (row.due.map { calendar.isDate($0, inSameDayAs: date) } ?? false)
        }.count

        return UpcomingEntry(
            date: date,
            reminders: ordered(reminderRows),
            todos: ordered(todoRows),
            remindersToday: remindersToday,
            todosToday: todosToday,
            overdueCount: todoRows.filter { $0.isOverdue }.count,
            problem: sources.problem,
            todoProblem: sources.todoProblem,
            page: PagerState.current
        )
    }

    private static func widgetPriority(_ p: RMPriority) -> TDPriority {
        switch p {
        case .none:   return .none
        case .low:    return .low
        case .medium: return .medium
        case .high:   return .high
        }
    }

    private func ordered(_ rows: [WidgetRow]) -> [WidgetRow] {
        func rank(_ row: WidgetRow) -> Int { row.isOverdue ? 0 : (row.due != nil ? 1 : 2) }
        return rows.sorted { (a: WidgetRow, b: WidgetRow) -> Bool in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            if let x = a.due, let y = b.due, x != y { return x < y }
            return a.priority.rawValue > b.priority.rawValue
        }
    }
}

// MARK: - Tap-to-switch page (one widget, two pages)

enum PagerState {
    static let kind = "TheDAppPagerWidget"
    private static let key = "widget.pager.page"

    static var current: WidgetPage {
        let raw = UserDefaults(suiteName: WidgetShare.appGroup)?.string(forKey: key)
        return raw.flatMap(WidgetPage.init(rawValue:)) ?? .reminders
    }

    static func set(_ page: WidgetPage) {
        UserDefaults(suiteName: WidgetShare.appGroup)?.set(page.rawValue, forKey: key)
    }
}

struct SwitchPageIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch page"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        PagerState.set(PagerState.current.other)
        WidgetCenter.shared.reloadTimelines(ofKind: PagerState.kind)
        return .result()
    }
}

// MARK: - Look

private enum Look {
    static let dim = Color.white.opacity(0.72)
    static let alert = Color(red: 1.0, green: 0.62, blue: 0.56)

    /// Reminders: calm blue. To Do: teal. A to-do that is overdue turns the page a warm red.
    static func background(_ page: WidgetPage, overdue: Bool) -> LinearGradient {
        let colors: [Color]
        if page == .todo && overdue {
            colors = [Color(red: 0.31, green: 0.12, blue: 0.15), Color(red: 0.52, green: 0.24, blue: 0.22)]
        } else if page == .todo {
            colors = [Color(red: 0.07, green: 0.23, blue: 0.26), Color(red: 0.15, green: 0.42, blue: 0.40)]
        } else {
            colors = [Color(red: 0.15, green: 0.17, blue: 0.30), Color(red: 0.24, green: 0.31, blue: 0.50)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    static func priorityColor(_ priority: TDPriority) -> Color {
        switch priority {
        case .none:   return .white
        case .low:    return Color(red: 0.55, green: 0.90, blue: 0.60)
        case .medium: return Color(red: 1.0, green: 0.75, blue: 0.40)
        case .high:   return Color(red: 1.0, green: 0.50, blue: 0.48)
        }
    }
}

// MARK: - View (one design, two pages)

struct PageWidgetView: View {
    let page: WidgetPage
    let entry: UpcomingEntry
    var pager = false
    @Environment(\.widgetFamily) private var family

    private var rows: [WidgetRow] { page == .reminders ? entry.reminders : entry.todos }
    private var todayCount: Int { page == .reminders ? entry.remindersToday : entry.todosToday }

    var body: some View {
        Group {
            if pager {
                pagerBody
            } else {
                switch family {
                case .systemMedium: medium
                case .systemLarge:  large
                default:            small
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Pager (one widget, tap to switch)

    private var pagerBody: some View {
        Button(intent: SwitchPageIntent()) {
            HStack(alignment: .center, spacing: 6) {
                Group {
                    if family == .systemSmall {
                        small
                    } else {
                        listPage(limit: family == .systemLarge ? 6 : 3)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                // Page dots on the right, like a widget stack.
                VStack(spacing: 5) {
                    Circle().fill(.white.opacity(page == .reminders ? 1 : 0.35)).frame(width: 5, height: 5)
                    Circle().fill(.white.opacity(page == .todo ? 1 : 0.35)).frame(width: 5, height: 5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func listPage(limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label(page.title, systemImage: page.icon)
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Text("\(todayCount) today")
                    .font(.caption)
                    .foregroundStyle(Look.dim)
            }
            if rows.isEmpty {
                Text(emptyMessage(page)).font(.footnote).foregroundStyle(Look.dim).lineLimit(3)
            } else {
                ForEach(rows.prefix(limit)) { row in rowView(row, subtaskLimit: 2) }
            }
            Spacer(minLength: 0)
            Text("Tap to switch to \(page.other.title)")
                .font(.system(size: 10))
                .foregroundStyle(Look.dim.opacity(0.7))
        }
    }

    // MARK: Small

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleLabel
            bigCount
            Spacer(minLength: 4)
            if let next = rows.first {
                nextBlock(next)
            } else {
                emptyBlock
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Medium

    /// Medium shows both: Reminders on the left, To Do on the right.
    private var medium: some View {
        HStack(alignment: .top, spacing: 12) {
            column(.reminders, limit: 3)

            Rectangle()
                .fill(Look.dim.opacity(0.3))
                .frame(width: 1)

            column(.todo, limit: 3)
        }
    }

    private func column(_ side: WidgetPage, limit: Int) -> some View {
        let list = side == .reminders ? entry.reminders : entry.todos
        let count = side == .reminders ? entry.remindersToday : entry.todosToday
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(side.title, systemImage: side.icon)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(count)")
                    .font(.footnote.weight(.bold))
            }

            if list.isEmpty {
                Text(emptyMessage(side))
                    .font(.caption2)
                    .foregroundStyle(Look.dim)
                    .lineLimit(4)
            } else {
                ForEach(list.prefix(limit)) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            icon(row)
                            Text(row.title)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        timeLabel(row)
                            .font(.caption2)
                        subtaskLines(row, limit: 1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: Large

    /// Large shows both: a Reminders section and a To Do section.
    private var large: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date, format: .dateTime.weekday(.wide).day().month(.abbreviated))
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                if entry.overdueCount > 0 {
                    Label("\(entry.overdueCount) overdue", systemImage: "exclamationmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Look.alert)
                }
            }

            section(.reminders, limit: 3)
            section(.todo, limit: 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func section(_ side: WidgetPage, limit: Int) -> some View {
        let list = side == .reminders ? entry.reminders : entry.todos
        let count = side == .reminders ? entry.remindersToday : entry.todosToday
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(side.title, systemImage: side.icon)
                    .font(.footnote.weight(.bold))
                Spacer()
                Text("\(count) today")
                    .font(.caption)
                    .foregroundStyle(Look.dim)
            }

            if list.isEmpty {
                Text(emptyMessage(side))
                    .font(.footnote)
                    .foregroundStyle(Look.dim)
                    .lineLimit(2)
            } else {
                ForEach(list.prefix(limit)) { row in
                    rowView(row, subtaskLimit: 2)
                }
            }
        }
    }

    private func emptyMessage(_ side: WidgetPage) -> String {
        if side == .reminders {
            return entry.problem ?? "No upcoming reminders."
        }
        return entry.todoProblem ?? "No open to-dos."
    }

    // MARK: Pieces

    private var titleLabel: some View {
        Label(page.title, systemImage: page.icon)
            .font(.system(size: 17, weight: .semibold))
            .lineLimit(1)
    }

    private var bigCount: some View {
        HStack(alignment: .lastTextBaseline, spacing: 5) {
            Text("\(todayCount)")
                .font(.system(size: 54, weight: .thin))
                .minimumScaleFactor(0.6)
            Text("today")
                .font(.caption.weight(.medium))
                .foregroundStyle(Look.dim)
        }
    }

    /// Small: the next item, like the weather widget's condition and high/low lines.
    private func nextBlock(_ row: WidgetRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                icon(row)
                Text(row.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                timeLabel(row)
                if page == .todo && entry.overdueCount > 0 && !row.isOverdue {
                    Text("· \(entry.overdueCount) overdue")
                        .foregroundStyle(Look.alert)
                } else if rows.count > 1 {
                    Text("· \(rows.count - 1) more")
                        .foregroundStyle(Look.dim)
                }
            }
            .font(.caption)
            subtaskLines(row, limit: 1)
        }
    }

    private func rowView(_ row: WidgetRow, subtaskLimit: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                icon(row)
                Text(row.title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                timeLabel(row)
                    .font(.caption2)
            }
            subtaskLines(row, limit: subtaskLimit)
        }
    }

    /// Unfinished subtasks under a to-do: "☐ title", then "+N more subtasks".
    @ViewBuilder
    private func subtaskLines(_ row: WidgetRow, limit: Int) -> some View {
        let pending = row.pendingSubtasks
        if limit > 0, !pending.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(pending.prefix(limit)) { sub in
                    HStack(spacing: 4) {
                        Image(systemName: "square").font(.system(size: 8))
                        Text(sub.title).lineLimit(1)
                    }
                }
                if pending.count > limit {
                    Text("+\(pending.count - limit) more subtasks")
                }
            }
            .font(.caption2)
            .foregroundStyle(Look.dim)
            .padding(.leading, 14)
        }
    }

    @ViewBuilder
    private func icon(_ row: WidgetRow) -> some View {
        switch row.kind {
        case .reminder:
            Image(systemName: "bell.fill").font(.caption2)
        case .todo:
            Image(systemName: "circle")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Look.priorityColor(row.priority))
        }
    }

    @ViewBuilder
    private func timeLabel(_ row: WidgetRow) -> some View {
        if row.isOverdue {
            Text("Overdue").foregroundStyle(Look.alert)
        } else if let due = row.due {
            if row.hasTime {
                Text(due, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .foregroundStyle(Look.dim)
            } else {
                Text(due, format: .dateTime.day().month(.abbreviated))
                    .foregroundStyle(Look.dim)
            }
        } else {
            Text("No date").foregroundStyle(Look.dim)
        }
    }

    /// Small: nothing to show on this page, and why.
    private var emptyBlock: some View {
        let problem = page == .reminders ? entry.problem : entry.todoProblem
        return VStack(alignment: .leading, spacing: 3) {
            Image(systemName: problem == nil ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.title3)
            Text(problem == nil ? (page == .reminders ? "No reminders" : "All clear") : "Nothing to show")
                .font(.subheadline.weight(.semibold))
            Text(problem ?? (page == .reminders ? "Nothing coming up." : "No open to-dos."))
                .font(.caption2)
                .foregroundStyle(Look.dim)
                .lineLimit(4)
        }
    }
}

// MARK: - Widgets

struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: RMFile.widgetKind, provider: UpcomingProvider()) { entry in
            PageWidgetView(page: .reminders, entry: entry)
                .containerBackground(for: .widget) {
                    Look.background(.reminders, overdue: false)
                }
        }
        .configurationDisplayName("Reminders")
        .description("Your reminders from the Reminder module. Stack it with the To Do widget and swipe up to switch.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TodoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TDFile.widgetKind, provider: UpcomingProvider()) { entry in
            PageWidgetView(page: .todo, entry: entry)
                .containerBackground(for: .widget) {
                    Look.background(.todo, overdue: entry.overdueCount > 0)
                }
        }
        .configurationDisplayName("To Do")
        .description("Your open to-dos. Stack it with the Reminders widget and swipe up to switch.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct PagerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PagerState.kind, provider: UpcomingProvider()) { entry in
            PageWidgetView(page: entry.page, entry: entry, pager: true)
                .containerBackground(for: .widget) {
                    Look.background(entry.page, overdue: entry.overdueCount > 0)
                }
        }
        .configurationDisplayName("Reminders & To Do")
        .description("One widget with both. Tap it to switch between Reminders and To Do.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct TheDAppWidgets: WidgetBundle {
    var body: some Widget {
        PagerWidget()
        RemindersWidget()
        TodoWidget()
        BookReaderWidget()
    }
}
