//
//  ProjectData.swift
//  TheDApp
//
//  Encrypted per-project data: Status, To Do, Note.
//
//  Projects used to have a Reminders tab. It was removed (everyday reminders now live in the
//  Reminder module). Reminders already saved in a project are not deleted: they stay in the
//  encrypted storage, hidden, and are written back untouched on every save.
//

import SwiftUI
import CryptoKit

// MARK: - Kinds

enum ItemKind: String, Codable, CaseIterable, Identifiable {
    case status, todo, note

    var id: String { rawValue }

    /// Tab / menu label.
    var title: String {
        switch self {
        case .status:   return "Status"
        case .todo:     return "To Do"
        case .note:     return "Note"
        }
    }

    /// Used inside sentences ("Delete this …").
    var singular: String {
        switch self {
        case .status:   return "status"
        case .todo:     return "to-do list"
        case .note:     return "note"
        }
    }

    var icon: String {
        switch self {
        case .status:   return "flag"
        case .todo:     return "checklist"
        case .note:     return "note.text"
        }
    }

    var createTitleQuestion: String {
        switch self {
        case .status:   return "Add a status title"
        case .todo:     return "Name your list"
        case .note:     return "Title your note"
        }
    }

    var titleField: String {
        switch self {
        case .status:   return "Status title"
        case .todo:     return "List name"
        case .note:     return "Note title"
        }
    }

    var blurb: String {
        switch self {
        case .status:   return "Track where something stands."
        case .todo:     return "Create lists of things to get done."
        case .note:     return "Keep written notes for this project."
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
    /// Only used by the removed project reminders; kept so old data still decodes.
    var remindAt: Date? = nil
}

/// Decrypted, in-memory item.
struct ProjectItem: Identifiable, Equatable {
    let id: UUID
    let kind: ItemKind
    var content: ItemContent
}

/// What actually sits in UserDefaults: only an id, a kind and an encrypted blob.
private struct StoredItem: Codable {
    let id: UUID
    let kind: String          // an ItemKind raw value; other values (old reminders) are kept hidden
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
    /// Stored items this version doesn't show (old project reminders). Saved back unchanged.
    private var hiddenStored: [StoredItem] = []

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

    func add(kind: ItemKind, title: String, details: String, symbol: String) throws {
        let item = ProjectItem(
            id: UUID(),
            kind: kind,
            content: ItemContent(title: title, details: details, symbol: symbol,
                                 createdAt: Date())
        )
        var updated = items
        updated.insert(item, at: 0)          // newest first
        try persist(updated)
        items = updated
    }

    /// Only non-nil fields are changed.
    func update(_ item: ProjectItem, title: String?, details: String?, symbol: String?) throws {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = items
        if let title { updated[index].content.title = title }
        if let details { updated[index].content.details = details }
        if let symbol { updated[index].content.symbol = symbol }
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

    static func storageKey(for projectID: UUID) -> String {
        "projectData.\(projectID.uuidString)"
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey(for: projectID)),
              let stored = try? JSONDecoder().decode([StoredItem].self, from: data) else { return }
        hiddenStored = stored.filter { ItemKind(rawValue: $0.kind) == nil }
        items = stored.compactMap { entry in
            guard let kind = ItemKind(rawValue: entry.kind), let content = open(entry.blob) else { return nil }
            return ProjectItem(id: entry.id, kind: kind, content: content)
        }
    }

    private func persist(_ list: [ProjectItem]) throws {
        do {
            let stored = try list.map { StoredItem(id: $0.id, kind: $0.kind.rawValue, blob: try seal($0.content)) }
                + hiddenStored
            let data = try JSONEncoder().encode(stored)
            UserDefaults.standard.set(data, forKey: Self.storageKey(for: projectID))
        } catch {
            throw ProjectDataError.saveFailed
        }
    }
}
