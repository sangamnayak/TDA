//
//  TDFilter.swift
//  TheDApp
//
//  Created by sangam nayak on 13/12/26.
//


//
//  TDStore.swift
//  TheDApp
//
//  The To Do List module's data: lists, to-dos, filters, sorting, repeating to-dos
//  and due-time notifications.
//

import Foundation
import UserNotifications

enum TDFilter: String, CaseIterable, Identifiable {
    case all, today, upcoming, overdue, flagged, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:      return "All"
        case .today:    return "Today"
        case .upcoming: return "Upcoming"
        case .overdue:  return "Overdue"
        case .flagged:  return "Flagged"
        case .done:     return "Done"
        }
    }

    var icon: String {
        switch self {
        case .all:      return "tray.full"
        case .today:    return "sun.max"
        case .upcoming: return "calendar"
        case .overdue:  return "exclamationmark.circle"
        case .flagged:  return "flag"
        case .done:     return "checkmark.circle"
        }
    }

    func matches(_ item: TDItem, now: Date = Date()) -> Bool {
        switch self {
        case .all:      return !item.isDone
        case .today:    return !item.isDone && item.isDueToday(at: now)
        case .upcoming:
            guard !item.isDone, let due = item.dueDate else { return false }
            return !item.isOverdue(at: now) && !item.isDueToday(at: now) && due > now
        case .overdue:  return item.isOverdue(at: now)
        case .flagged:  return !item.isDone && item.isFlagged
        case .done:     return item.isDone
        }
    }
}

enum TDSort: String, CaseIterable, Identifiable {
    case dueDate, priority, newest, title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dueDate:  return "Due date"
        case .priority: return "Priority"
        case .newest:   return "Newest first"
        case .title:    return "Title (A to Z)"
        }
    }

    func apply(to items: [TDItem]) -> [TDItem] {
        switch self {
        case .dueDate:
            // Dated first (earliest on top), then undated, newest first.
            return items.sorted { a, b in
                switch (a.dueDate, b.dueDate) {
                case let (x?, y?): return x != y ? x < y : a.createdAt > b.createdAt
                case (_?, nil):    return true
                case (nil, _?):    return false
                case (nil, nil):   return a.createdAt > b.createdAt
                }
            }
        case .priority:
            return items.sorted { a, b in
                a.priority != b.priority ? a.priority.rawValue > b.priority.rawValue : a.createdAt > b.createdAt
            }
        case .newest:
            return items.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }
}

@Observable
final class TDStore {
    private(set) var payload: TDPayload

    init() {
        var loaded = TDFile.load()
        if !loaded.lists.contains(where: { $0.id == TDList.inboxID }) {
            loaded.lists.insert(TDList(id: TDList.inboxID, name: "Inbox"), at: 0)
        }
        payload = loaded
    }

    var lists: [TDList] { payload.lists }
    var items: [TDItem] { payload.items }

    var showOnWidget: Bool {
        get { payload.showOnWidget }
        set { mutate { $0.showOnWidget = newValue } }
    }

    // MARK: Queries

    func listName(_ id: UUID) -> String {
        payload.lists.first { $0.id == id }?.name ?? "Inbox"
    }

    /// `listID` nil means every list.
    func items(filter: TDFilter, listID: UUID?, search: String, sort: TDSort) -> [TDItem] {
        let now = Date()
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = payload.items.filter { item in
            guard filter.matches(item, now: now) else { return false }
            if let listID, item.listID != listID { return false }
            if !query.isEmpty {
                return item.title.localizedCaseInsensitiveContains(query)
                    || item.notes.localizedCaseInsensitiveContains(query)
                    || item.subtasks.contains { $0.title.localizedCaseInsensitiveContains(query) }
            }
            return true
        }
        if filter == .done {
            return matching.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
        return sort.apply(to: matching)
    }

    func count(filter: TDFilter, listID: UUID?) -> Int {
        let now = Date()
        return payload.items.filter {
            filter.matches($0, now: now) && (listID == nil || $0.listID == listID)
        }.count
    }

    /// (done, total) of everything in the chosen list, for the progress bar.
    func progress(listID: UUID?) -> (done: Int, total: Int) {
        let scope = payload.items.filter { listID == nil || $0.listID == listID }
        return (scope.filter(\.isDone).count, scope.count)
    }

    // MARK: To-dos

    func add(_ item: TDItem) {
        mutate { $0.items.append(item) }
    }

    func update(_ item: TDItem) {
        mutate {
            guard let index = $0.items.firstIndex(where: { $0.id == item.id }) else { return }
            $0.items[index] = item
        }
    }

    func delete(_ item: TDItem) {
        TDNotifier.cancel(item.id)
        mutate { $0.items.removeAll { $0.id == item.id } }
    }

    /// Completing a repeating to-do also creates the next one.
    func toggleDone(_ item: TDItem) {
        mutate { payload in
            guard let index = payload.items.firstIndex(where: { $0.id == item.id }) else { return }
            let nowDone = !payload.items[index].isDone
            payload.items[index].isDone = nowDone
            payload.items[index].completedAt = nowDone ? Date() : nil

            let finished = payload.items[index]
            if nowDone, finished.repeatRule != .never,
               let due = finished.dueDate, let nextDue = finished.repeatRule.next(after: due) {
                var next = finished
                next.id = UUID()
                next.isDone = false
                next.completedAt = nil
                next.dueDate = nextDue
                next.createdAt = Date()
                next.subtasks = finished.subtasks.map { TDSubtask(title: $0.title) }
                payload.items.append(next)
            }
        }
    }

    func toggleFlag(_ item: TDItem) {
        mutate {
            guard let index = $0.items.firstIndex(where: { $0.id == item.id }) else { return }
            $0.items[index].isFlagged.toggle()
        }
    }

    func toggleSubtask(_ subtaskID: UUID, in item: TDItem) {
        mutate {
            guard let i = $0.items.firstIndex(where: { $0.id == item.id }),
                  let s = $0.items[i].subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
            $0.items[i].subtasks[s].isDone.toggle()
        }
    }

    func clearCompleted() {
        payload.items.filter(\.isDone).forEach { TDNotifier.cancel($0.id) }
        mutate { $0.items.removeAll { $0.isDone } }
    }

    var completedCount: Int { payload.items.filter(\.isDone).count }

    // MARK: Lists

    func addList(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate { $0.lists.append(TDList(name: trimmed)) }
    }

    func renameList(_ list: TDList, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate {
            guard let index = $0.lists.firstIndex(where: { $0.id == list.id }) else { return }
            $0.lists[index].name = trimmed
        }
    }

    /// The to-dos of a deleted list move to Inbox. Inbox itself can't be deleted.
    func deleteList(_ list: TDList) {
        guard list.id != TDList.inboxID else { return }
        mutate {
            for index in $0.items.indices where $0.items[index].listID == list.id {
                $0.items[index].listID = TDList.inboxID
            }
            $0.lists.removeAll { $0.id == list.id }
        }
    }

    // MARK: Saving

    private func mutate(_ change: (inout TDPayload) -> Void) {
        var updated = payload
        change(&updated)
        guard TDFile.save(updated) else { return }
        payload = updated
        TDNotifier.sync(updated.items)
    }
}

// MARK: - Notifications

/// A notification at the due time of every open to-do that has a time.
enum TDNotifier {
    private static func identifier(_ id: UUID) -> String { "todo.\(id.uuidString)" }

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func cancel(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(id)])
    }

    static func sync(_ items: [TDItem]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: items.map { identifier($0.id) })

        let now = Date()
        // iOS keeps at most 64 pending notifications: schedule the soonest ones.
        let upcoming = items
            .filter { !$0.isDone && $0.hasTime && ($0.dueDate ?? .distantPast) > now }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(40)

        for item in upcoming {
            guard let due = item.dueDate else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.notes.isEmpty ? "This to-do is due now." : item.notes
            content.sound = .default

            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: identifier(item.id), content: content, trigger: trigger))
        }
    }
}