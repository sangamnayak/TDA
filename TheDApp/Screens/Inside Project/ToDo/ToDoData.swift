//
//  ToDoData.swift
//  TheDApp
//
//  Day lists and tasks inside a To Do. Everything except the record id is
//  encrypted with the project's key before it is saved.
//

import SwiftUI
import CryptoKit

// MARK: - Models

enum TaskPriority: Int, Codable, CaseIterable, Identifiable {
    case red, orange, yellow, green      // red = highly important, green = very less important

    var id: Int { rawValue }

    var color: Color {
        switch self {
        case .red:    return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green:  return .green
        }
    }

    var title: String {
        switch self {
        case .red:    return "Red · Highly important"
        case .orange: return "Orange · Important"
        case .yellow: return "Yellow · Less important"
        case .green:  return "Green · Very less important"
        }
    }
}

enum TaskTab: String, CaseIterable, Identifiable {
    case all, pending, done, pre

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:     return "All"
        case .pending: return "Pending"
        case .done:    return "Done"
        case .pre:     return "Pre"
        }
    }

    var icon: String {
        switch self {
        case .all:     return "list.bullet"
        case .pending: return "circle"
        case .done:    return "checkmark.circle"
        case .pre:     return "clock.arrow.circlepath"
        }
    }

    var emptyMessage: String {
        switch self {
        case .all:     return "No tasks yet. Tap + to add one."
        case .pending: return "Nothing pending."
        case .done:    return "No completed tasks yet."
        case .pre:     return "No carried-over tasks. Tasks not finished by the end of a day show up here the next day."
        }
    }
}

enum TaskSort: String, CaseIterable, Identifiable {
    case date, priority

    var id: String { rawValue }

    var title: String {
        switch self {
        case .date:     return "Creation date & time"
        case .priority: return "Priority"
        }
    }

    var icon: String {
        switch self {
        case .date:     return "calendar.badge.clock"
        case .priority: return "flag.fill"
        }
    }
}

/// One dated list inside a To Do (created by the + button, or automatically at day rollover).
struct DayList: Codable, Identifiable, Equatable {
    let id: UUID
    let todoID: UUID          // the To Do item this list belongs to
    let createdAt: Date
}

struct TaskItem: Codable, Identifiable, Equatable {
    let id: UUID
    var dayListID: UUID
    var title: String
    var details: String
    var priority: TaskPriority
    var isDone: Bool
    let createdAt: Date
    var isPre: Bool           // carried over from an earlier day
}

private struct StoredRecord: Codable {
    let id: UUID
    let blob: Data
}

enum ToDoDataError: LocalizedError {
    case saveFailed

    var errorDescription: String? {
        "Couldn't save your changes. Please try again."
    }
}

// MARK: - Store

@Observable
final class ToDoDataStore {
    private(set) var lists: [DayList] = []
    private(set) var tasks: [TaskItem] = []

    private let projectID: UUID
    private let key: SymmetricKey

    init(projectID: UUID, key: SymmetricKey) {
        self.projectID = projectID
        self.key = key
        lists = read(DayList.self, from: Self.listsKey(projectID))
        tasks = read(TaskItem.self, from: Self.tasksKey(projectID))
    }

    // MARK: Queries

    /// Newest first.
    func lists(for todoID: UUID) -> [DayList] {
        lists.filter { $0.todoID == todoID }.sorted { $0.createdAt > $1.createdAt }
    }

    func tasks(in list: DayList) -> [TaskItem] {
        tasks.filter { $0.dayListID == list.id }
    }

    func progress(of list: DayList) -> (done: Int, total: Int) {
        let own = tasks(in: list)
        return (own.filter(\.isDone).count, own.count)
    }

    // MARK: Day lists

    @discardableResult
    func addList(todoID: UUID) throws -> DayList {
        let list = DayList(id: UUID(), todoID: todoID, createdAt: Date())
        try write(lists + [list], to: Self.listsKey(projectID))
        lists.append(list)
        return list
    }

    func deleteList(_ list: DayList) {
        removeLists(withIDs: [list.id])
    }

    /// Call when a whole To Do is deleted.
    func deleteAll(forTodo todoID: UUID) {
        removeLists(withIDs: Set(lists.filter { $0.todoID == todoID }.map(\.id)))
    }

    private func removeLists(withIDs ids: Set<UUID>) {
        let newLists = lists.filter { !ids.contains($0.id) }
        let newTasks = tasks.filter { !ids.contains($0.dayListID) }
        try? write(newLists, to: Self.listsKey(projectID))
        try? write(newTasks, to: Self.tasksKey(projectID))
        lists = newLists
        tasks = newTasks
    }

    // MARK: Tasks

    func addTask(in list: DayList, title: String, details: String, priority: TaskPriority) throws {
        let task = TaskItem(id: UUID(), dayListID: list.id, title: title, details: details,
                            priority: priority, isDone: false, createdAt: Date(), isPre: false)
        let updated = [task] + tasks
        try write(updated, to: Self.tasksKey(projectID))
        tasks = updated
    }

    /// Only non-nil fields are changed.
    func updateTask(_ task: TaskItem, title: String?, details: String?, priority: TaskPriority?) throws {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var updated = tasks
        if let title { updated[index].title = title }
        if let details { updated[index].details = details }
        if let priority { updated[index].priority = priority }
        try write(updated, to: Self.tasksKey(projectID))
        tasks = updated
    }

    func setDone(_ task: TaskItem, done: Bool) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var updated = tasks
        updated[index].isDone = done
        try? write(updated, to: Self.tasksKey(projectID))
        tasks = updated
    }

    func deleteTask(_ task: TaskItem) {
        let updated = tasks.filter { $0.id != task.id }
        try? write(updated, to: Self.tasksKey(projectID))
        tasks = updated
    }

    // MARK: Day rollover

    /// Tasks left unfinished in an earlier day's list move into today's list for the same To Do
    /// (which is created if it doesn't exist yet) and are marked as "Pre".
    func rollOver(now: Date = Date()) {
        let today = Calendar.current.startOfDay(for: now)
        var newLists = lists
        var newTasks = tasks
        var changed = false

        for todoID in Set(lists.map(\.todoID)) {
            let pastIDs = Set(newLists.filter { $0.todoID == todoID && $0.createdAt < today }.map(\.id))
            guard newTasks.contains(where: { pastIDs.contains($0.dayListID) && !$0.isDone }) else { continue }

            let targetID: UUID
            if let existing = newLists
                .filter({ $0.todoID == todoID && $0.createdAt >= today })
                .min(by: { $0.createdAt < $1.createdAt }) {
                targetID = existing.id
            } else {
                let created = DayList(id: UUID(), todoID: todoID, createdAt: now)
                newLists.append(created)
                targetID = created.id
            }

            for index in newTasks.indices
            where pastIDs.contains(newTasks[index].dayListID) && !newTasks[index].isDone {
                newTasks[index].dayListID = targetID
                newTasks[index].isPre = true
            }
            changed = true
        }

        guard changed else { return }
        do {
            try write(newLists, to: Self.listsKey(projectID))
            try write(newTasks, to: Self.tasksKey(projectID))
            lists = newLists
            tasks = newTasks
        } catch {
            // Nothing was committed in memory; it will be retried the next time rollOver runs.
        }
    }

    // MARK: Erase

    static func eraseAll(for projectID: UUID) {
        UserDefaults.standard.removeObject(forKey: listsKey(projectID))
        UserDefaults.standard.removeObject(forKey: tasksKey(projectID))
    }

    // MARK: Encrypted persistence

    private static func listsKey(_ id: UUID) -> String { "projectTodoLists.\(id.uuidString)" }
    private static func tasksKey(_ id: UUID) -> String { "projectTodoTasks.\(id.uuidString)" }

    private func write<T: Encodable & Identifiable>(_ values: [T], to storageKey: String) throws where T.ID == UUID {
        do {
            let records = try values.map { value -> StoredRecord in
                let json = try JSONEncoder().encode(value)
                let blob = try CryptoManager.encrypt(String(decoding: json, as: UTF8.self), with: key)
                return StoredRecord(id: value.id, blob: blob)
            }
            UserDefaults.standard.set(try JSONEncoder().encode(records), forKey: storageKey)
        } catch {
            throw ToDoDataError.saveFailed
        }
    }

    private func read<T: Decodable>(_ type: T.Type, from storageKey: String) -> [T] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let records = try? JSONDecoder().decode([StoredRecord].self, from: data) else { return [] }
        return records.compactMap { record in
            guard let text = try? CryptoManager.decrypt(record.blob, with: key) else { return nil }
            return try? JSONDecoder().decode(T.self, from: Data(text.utf8))
        }
    }
}
