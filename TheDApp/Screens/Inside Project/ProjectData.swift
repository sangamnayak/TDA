//
//  ProjectData.swift
//  TheDApp
//
//  Encrypted per-project data: Status, To Do, Note, Reminders.
//

import SwiftUI
import CryptoKit

// MARK: - Kinds

enum ItemKind: String, Codable, CaseIterable, Identifiable {
    case status, todo, note, reminder

    var id: String { rawValue }

    /// Tab / menu label.
    var title: String {
        switch self {
        case .status:   return "Status"
        case .todo:     return "To Do"
        case .note:     return "Note"
        case .reminder: return "Reminders"
        }
    }

    /// Used inside sentences ("Delete this …").
    var singular: String {
        switch self {
        case .status:   return "status"
        case .todo:     return "to-do list"
        case .note:     return "note"
        case .reminder: return "reminder"
        }
    }

    var icon: String {
        switch self {
        case .status:   return "flag"
        case .todo:     return "checklist"
        case .note:     return "note.text"
        case .reminder: return "bell"
        }
    }

    var createTitleQuestion: String {
        switch self {
        case .status:   return "Add a status title"
        case .todo:     return "Name your list"
        case .note:     return "Title your note"
        case .reminder: return "Reminder title"
        }
    }

    var titleField: String {
        switch self {
        case .status:   return "Status title"
        case .todo:     return "List name"
        case .note:     return "Note title"
        case .reminder: return "Reminder title"
        }
    }

    var blurb: String {
        switch self {
        case .status:   return "Track where something stands."
        case .todo:     return "Create lists of things to get done."
        case .note:     return "Keep written notes for this project."
        case .reminder: return "Pick a date and time, and see what's coming up next."
        }
    }
}

// MARK: - Models

/// Everything inside this struct is encrypted on disk.
struct ItemContent: Codable, Equatable {
    var title: String
    var details: String
    var symbol: String
    let createdAt: Date
    /// Reminders only: when the user wants to be reminded. Optional so items saved before
    /// this field existed still decode.
    var remindAt: Date? = nil
}

/// Decrypted, in-memory item.
struct ProjectItem: Identifiable, Equatable {
    let id: UUID
    let kind: ItemKind
    var content: ItemContent

    /// When a reminder is due. Older reminders (saved without a date) fall back to when they were added.
    var reminderDate: Date { content.remindAt ?? content.createdAt }
}

extension Array where Element == ProjectItem {
    /// Upcoming reminders first, nearest to `now` on top. Reminders that have already
    /// passed follow, the most recently passed first.
    func sortedByReminder(now: Date = Date()) -> [ProjectItem] {
        sorted { a, b in
            let aUpcoming = a.reminderDate >= now, bUpcoming = b.reminderDate >= now
            if aUpcoming != bUpcoming { return aUpcoming }
            return aUpcoming ? a.reminderDate < b.reminderDate : a.reminderDate > b.reminderDate
        }
    }
}

/// What actually sits in UserDefaults: only an id, a kind and an encrypted blob.
private struct StoredItem: Codable {
    let id: UUID
    let kind: ItemKind
    let blob: Data
}

/// A project whose key was typed correctly. Lives in memory only.
struct UnlockedProject: Identifiable {
    let project: Project
    let key: SymmetricKey
    var id: UUID { project.id }
}

enum ProjectDataError: LocalizedError {
    case saveFailed

    var errorDescription: String? {
        "Couldn't save your changes. Please try again."
    }
}

// MARK: - Store

@Observable
final class ProjectDataStore {
    private(set) var items: [ProjectItem] = []

    private let projectID: UUID
    private let key: SymmetricKey

    init(projectID: UUID, key: SymmetricKey) {
        self.projectID = projectID
        self.key = key
        load()
    }

    func items(of kind: ItemKind) -> [ProjectItem] {
        items.filter { $0.kind == kind }
    }

    func add(kind: ItemKind, title: String, details: String, symbol: String, remindAt: Date? = nil) throws {
        let item = ProjectItem(
            id: UUID(),
            kind: kind,
            content: ItemContent(title: title, details: details, symbol: symbol,
                                 createdAt: Date(), remindAt: remindAt)
        )
        var updated = items
        updated.insert(item, at: 0)          // newest first
        try persist(updated)
        items = updated
    }

    /// Only non-nil fields are changed.
    func update(_ item: ProjectItem, title: String?, details: String?, symbol: String?,
                remindAt: Date? = nil) throws {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = items
        if let title { updated[index].content.title = title }
        if let details { updated[index].content.details = details }
        if let symbol { updated[index].content.symbol = symbol }
        if let remindAt { updated[index].content.remindAt = remindAt }
        try persist(updated)
        items = updated
    }

    func delete(_ item: ProjectItem) {
        let updated = items.filter { $0.id != item.id }
        try? persist(updated)
        items = updated
    }

    /// Call when a whole project is deleted so its encrypted data doesn't linger.
    static func eraseAll(for projectID: UUID) {
        UserDefaults.standard.removeObject(forKey: storageKey(for: projectID))
    }

    // MARK: - Encryption

    private func seal(_ content: ItemContent) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let json = try encoder.encode(content)
        return try CryptoManager.encrypt(String(decoding: json, as: UTF8.self), with: key)
    }

    private func open(_ blob: Data) -> ItemContent? {
        guard let text = try? CryptoManager.decrypt(blob, with: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ItemContent.self, from: Data(text.utf8))
    }

    // MARK: - Persistence (UserDefaults, encrypted)

    private static func storageKey(for projectID: UUID) -> String {
        "projectData.\(projectID.uuidString)"
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey(for: projectID)),
              let stored = try? JSONDecoder().decode([StoredItem].self, from: data) else { return }
        items = stored.compactMap { entry in
            guard let content = open(entry.blob) else { return nil }
            return ProjectItem(id: entry.id, kind: entry.kind, content: content)
        }
    }

    private func persist(_ list: [ProjectItem]) throws {
        do {
            let stored = try list.map { StoredItem(id: $0.id, kind: $0.kind, blob: try seal($0.content)) }
            let data = try JSONEncoder().encode(stored)
            UserDefaults.standard.set(data, forKey: Self.storageKey(for: projectID))
        } catch {
            throw ProjectDataError.saveFailed
        }
    }
}
