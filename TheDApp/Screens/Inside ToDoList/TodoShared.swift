//
//  TodoShared.swift
//  TheDApp
//
//  Models and file storage of the To Do List module.
//  Shared by the app AND the widget extension (tick both targets in Target Membership).
//
//  The To Do List is stored as plain JSON (no encryption, by choice) in the App Group
//  folder, so the widget can read it directly. If the App Group isn't available the file
//  falls back to the app's own folder and the module still works, only the widget can't see it.
//

import Foundation
import WidgetKit

// MARK: - Models

enum TDPriority: Int, Codable, CaseIterable, Identifiable {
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
}

enum TDRepeat: String, Codable, CaseIterable, Identifiable {
    case never, daily, weekly, monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .never:   return "Never"
        case .daily:   return "Every day"
        case .weekly:  return "Every week"
        case .monthly: return "Every month"
        }
    }

    func next(after date: Date) -> Date? {
        let calendar = Calendar.current
        switch self {
        case .never:   return nil
        case .daily:   return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly:  return calendar.date(byAdding: .weekOfYear, value: 1, to: date)
        case .monthly: return calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}

struct TDSubtask: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var isDone = false
}

struct TDList: Codable, Identifiable, Equatable {
    /// The list every new to-do lands in, and where items go when their list is deleted.
    static let inboxID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var id = UUID()
    var name: String
}

struct TDItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var notes = ""
    var listID: UUID = TDList.inboxID
    var priority: TDPriority = .none
    var dueDate: Date?
    /// False: only the day matters. True: the exact time matters (and a notification is scheduled).
    var hasTime = false
    var repeatRule: TDRepeat = .never
    var isFlagged = false
    var isDone = false
    var completedAt: Date?
    var subtasks: [TDSubtask] = []
    var createdAt = Date()

    func isOverdue(at now: Date = Date()) -> Bool {
        guard !isDone, let dueDate else { return false }
        if hasTime { return dueDate < now }
        let calendar = Calendar.current
        return calendar.startOfDay(for: dueDate) < calendar.startOfDay(for: now)
    }

    func isDueToday(at now: Date = Date()) -> Bool {
        guard let dueDate else { return false }
        return Calendar.current.isDate(dueDate, inSameDayAs: now)
    }

    var subtaskProgress: (done: Int, total: Int) {
        (subtasks.filter(\.isDone).count, subtasks.count)
    }
}

struct TDPayload: Codable {
    var lists: [TDList] = [TDList(id: TDList.inboxID, name: "Inbox")]
    var items: [TDItem] = []
    /// Whether the home-screen widget may show these to-dos.
    var showOnWidget = true
}

// MARK: - File

enum TDFile {
    /// The To Do widget. (The Reminders widget uses RMFile.widgetKind.)
    static let widgetKind = "TodoListWidget"

    private static let fileName = "todolist.json"

    private static var url: URL {
        if let shared = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: WidgetShare.appGroup) {
            return shared.appendingPathComponent(fileName)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        return support.appendingPathComponent(fileName)
    }

    /// Where the to-dos file is. Used by the full backup.
    static var storageURL: URL { url }

    /// Why the widget has (or hasn't) got to-dos. Lets the widget say what is wrong instead of just "empty".
    enum Status {
        case ok(TDPayload)
        case noGroup        // App Group missing on this target (or name mismatch)
        case noFile         // nothing saved yet
        case unreadable     // file exists but can't be decoded
    }

    /// False means the file lives in the app's private folder, which the widget can't read.
    static var isSharedWithWidget: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetShare.appGroup) != nil
    }

    static func status() -> Status {
        guard isSharedWithWidget else { return .noGroup }
        guard let data = try? Data(contentsOf: url) else { return .noFile }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(TDPayload.self, from: data) else { return .unreadable }
        return .ok(payload)
    }

    /// The saved file exactly as it is on disk (used by the full backup).
    static func rawData() -> Data? { try? Data(contentsOf: url) }

    /// Puts a file from a backup back, then refreshes the widget.
    static func restoreRaw(_ data: Data) {
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
    }

    static func load() -> TDPayload {
        guard let data = try? Data(contentsOf: url) else { return TDPayload() }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let payload = try? decoder.decode(TDPayload.self, from: data) { return payload }

        // Unreadable: keep a copy instead of silently overwriting it with an empty list.
        try? FileManager.default.copyItem(at: url, to: url.appendingPathExtension("corrupt"))
        return TDPayload()
    }

    @discardableResult
    static func save(_ payload: TDPayload) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return false }
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            return false
        }
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
        return true
    }
}
