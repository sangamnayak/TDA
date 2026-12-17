//
//  RMModels.swift
//  TheDApp
//
//  The Reminder module's data. These are everyday reminders (take medicine, pay the bill,
//  call mum), separate from the reminders that live inside a project.
//  Stored on this phone, not encrypted, like the To Do List module.
//
//  Shared by the app AND the widget extension (tick both targets in Target Membership).
//

import Foundation
import SwiftUI

// MARK: - Small types

enum RMPriority: Int, Codable, CaseIterable, Identifiable {
    case none = 0, low, medium, high

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none:   return "None"
        case .low:    return "Low"
        case .medium: return "Medium"
        case .high:   return "High"
        }
    }

    var marks: String {
        switch self {
        case .none:   return ""
        case .low:    return "!"
        case .medium: return "!!"
        case .high:   return "!!!"
        }
    }

    var color: Color {
        switch self {
        case .none:   return .secondary
        case .low:    return .blue
        case .medium: return .orange
        case .high:   return .red
        }
    }
}

enum RMRepeat: String, Codable, CaseIterable, Identifiable {
    case none, daily, weekdays, weekly, monthly, yearly, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none:     return "Never"
        case .daily:    return "Every day"
        case .weekdays: return "Weekdays (Mon to Fri)"
        case .weekly:   return "Every week"
        case .monthly:  return "Every month"
        case .yearly:   return "Every year"
        case .custom:   return "Choose days"
        }
    }

    var shortTitle: String {
        switch self {
        case .none:     return ""
        case .daily:    return "Daily"
        case .weekdays: return "Weekdays"
        case .weekly:   return "Weekly"
        case .monthly:  return "Monthly"
        case .yearly:   return "Yearly"
        case .custom:   return "Custom"
        }
    }
}

/// How long before the time to give an extra early alert.
enum RMEarly {
    static let options: [(minutes: Int, title: String)] = [
        (0, "None"), (5, "5 minutes before"), (15, "15 minutes before"),
        (30, "30 minutes before"), (60, "1 hour before"), (1440, "1 day before")
    ]
    static func title(_ minutes: Int) -> String {
        options.first { $0.minutes == minutes }?.title ?? "None"
    }
}

struct RMList: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var colorName: String = "blue"

    static let inboxID = UUID(uuidString: "00000000-0000-0000-0000-0000000000B1")!
    static let inbox = RMList(id: inboxID, name: "Reminders", colorName: "blue")

    static let colorNames = ["blue", "red", "orange", "green", "purple", "pink", "teal", "indigo"]

    static func color(named name: String) -> Color {
        switch name {
        case "red":    return .red
        case "orange": return .orange
        case "green":  return .green
        case "purple": return .purple
        case "pink":   return .pink
        case "teal":   return .teal
        case "indigo": return .indigo
        default:       return .blue
        }
    }

    var color: Color { Self.color(named: colorName) }
}

// MARK: - Reminder

struct RMItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var notes: String = ""
    var listID: UUID = RMList.inboxID
    var priority: RMPriority = .none
    var date: Date? = nil                 // nil = no date
    var hasTime = true                    // false = just a day (reminds at 9:00)
    var repeatRule: RMRepeat = .none
    var customDays: [Int] = []            // 1 = Sunday ... 7 = Saturday, for .custom
    var earlyMinutes = 0
    var isFlagged = false
    var isDone = false
    var completedAt: Date? = nil
    var snoozedUntil: Date? = nil
    var createdAt = Date()

    static let allDayHour = 9

    /// The moment this reminder is due (a day without a time counts as 9:00).
    var dueMoment: Date? {
        guard let date else { return nil }
        if hasTime { return date }
        return Calendar.current.date(bySettingHour: Self.allDayHour, minute: 0, second: 0, of: date) ?? date
    }

    var snoozeActive: Bool {
        if let s = snoozedUntil { return s > Date() }
        return false
    }

    func isOverdue(at now: Date = Date()) -> Bool {
        guard !isDone, let date else { return false }
        if snoozeActive { return false }
        if hasTime { return date < now }
        return Calendar.current.startOfDay(for: date) < Calendar.current.startOfDay(for: now)
    }

    func isDueToday(at now: Date = Date()) -> Bool {
        guard !isDone, let date else { return false }
        return Calendar.current.isDate(date, inSameDayAs: now)
    }

    // MARK: Repeating

    /// The next date after `reference` for a repeating reminder.
    func nextDate(after reference: Date) -> Date? {
        guard let date, repeatRule != .none else { return nil }
        var next = date
        var guardCount = 0
        repeat {
            guard let n = step(next) else { return nil }
            next = n
            guardCount += 1
        } while next <= reference && guardCount < 2000
        return next
    }

    private func step(_ d: Date) -> Date? {
        let cal = Calendar.current
        switch repeatRule {
        case .none:    return nil
        case .daily:   return cal.date(byAdding: .day, value: 1, to: d)
        case .weekly:  return cal.date(byAdding: .day, value: 7, to: d)
        case .monthly: return cal.date(byAdding: .month, value: 1, to: d)
        case .yearly:  return cal.date(byAdding: .year, value: 1, to: d)
        case .weekdays:
            return nextDay(from: d) { (2...6).contains($0) }
        case .custom:
            let days = Set(customDays)
            return days.isEmpty ? cal.date(byAdding: .day, value: 1, to: d) : nextDay(from: d) { days.contains($0) }
        }
    }

    private func nextDay(from d: Date, matching ok: (Int) -> Bool) -> Date? {
        let cal = Calendar.current
        var candidate = d
        for _ in 0..<8 {
            guard let n = cal.date(byAdding: .day, value: 1, to: candidate) else { return nil }
            candidate = n
            if ok(cal.component(.weekday, from: candidate)) { return candidate }
        }
        return nil
    }

    /// A short description such as "Every Mon, Wed".
    var repeatSummary: String {
        guard repeatRule != .none else { return "" }
        if repeatRule == .custom, !customDays.isEmpty {
            let names = Calendar.current.shortWeekdaySymbols
            return customDays.sorted().compactMap { (1...7).contains($0) ? names[$0 - 1] : nil }.joined(separator: ", ")
        }
        return repeatRule.shortTitle
    }
}

struct RMPayload: Codable {
    var lists: [RMList] = [RMList.inbox]
    var items: [RMItem] = []
    /// Whether the home-screen widget may show these reminders (titles and times).
    var showOnWidget = true

    init() {}

    // Files saved before showOnWidget existed still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lists = try c.decodeIfPresent([RMList].self, forKey: .lists) ?? [RMList.inbox]
        items = try c.decodeIfPresent([RMItem].self, forKey: .items) ?? []
        showOnWidget = try c.decodeIfPresent(Bool.self, forKey: .showOnWidget) ?? true
    }
}

// MARK: - Filters, sections, sorting

enum RMFilter: String, CaseIterable, Identifiable {
    case today, overdue, scheduled, flagged, all, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today:     return "Today"
        case .overdue:   return "Overdue"
        case .scheduled: return "Scheduled"
        case .all:       return "All"
        case .flagged:   return "Flagged"
        case .done:      return "Completed"
        }
    }

    var icon: String {
        switch self {
        case .today:     return "sun.max.fill"
        case .overdue:   return "exclamationmark.circle.fill"
        case .scheduled: return "calendar"
        case .all:       return "tray.full.fill"
        case .flagged:   return "flag.fill"
        case .done:      return "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .today:     return .blue
        case .overdue:   return .red
        case .scheduled: return .purple
        case .all:       return .gray
        case .flagged:   return .orange
        case .done:      return .green
        }
    }

    /// Today also shows what is overdue, as in most reminder apps.
    func matches(_ item: RMItem, now: Date = Date()) -> Bool {
        switch self {
        case .today:     return !item.isDone && (item.isDueToday(at: now) || item.isOverdue(at: now))
        case .overdue:   return item.isOverdue(at: now)
        case .scheduled: return !item.isDone && item.date != nil
        case .all:       return !item.isDone
        case .flagged:   return !item.isDone && item.isFlagged
        case .done:      return item.isDone
        }
    }
}

enum RMSection: Int, CaseIterable, Identifiable {
    case overdue, today, tomorrow, later, noDate, done

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .overdue:  return "Overdue"
        case .today:    return "Today"
        case .tomorrow: return "Tomorrow"
        case .later:    return "Later"
        case .noDate:   return "No date"
        case .done:     return "Completed"
        }
    }

    static func of(_ item: RMItem, now: Date = Date()) -> RMSection {
        if item.isDone { return .done }
        guard let date = item.date else { return .noDate }
        if item.isOverdue(at: now) { return .overdue }
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) { return .today }
        if cal.isDateInTomorrow(date) { return .tomorrow }
        return .later
    }
}

enum RMSort: String, CaseIterable, Identifiable {
    case date, priority, title, newest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .date:     return "Date"
        case .priority: return "Priority"
        case .title:    return "Title"
        case .newest:   return "Newest"
        }
    }

    func areInOrder(_ a: RMItem, _ b: RMItem) -> Bool {
        switch self {
        case .date:
            if let x = a.dueMoment, let y = b.dueMoment, x != y { return x < y }
            if (a.dueMoment == nil) != (b.dueMoment == nil) { return a.dueMoment != nil }
            return a.createdAt < b.createdAt
        case .priority:
            if a.priority != b.priority { return a.priority.rawValue > b.priority.rawValue }
            return RMSort.date.areInOrder(a, b)
        case .title:
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        case .newest:
            return a.createdAt > b.createdAt
        }
    }
}

// MARK: - Date text

enum RMFormat {
    /// "Today, 9:30 AM", "Tomorrow", "Mon 15 Dec, 6:00 PM".
    static func when(_ item: RMItem) -> String {
        guard let date = item.date else { return "No date" }
        let cal = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        let day: String
        if cal.isDateInToday(date) { day = "Today" }
        else if cal.isDateInTomorrow(date) { day = "Tomorrow" }
        else if cal.isDateInYesterday(date) { day = "Yesterday" }
        else { day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
        return item.hasTime ? "\(day), \(time)" : day
    }
}
