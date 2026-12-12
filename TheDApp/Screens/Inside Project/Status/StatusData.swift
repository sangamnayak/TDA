//
//  StatusData.swift
//  TheDApp
//
//  Items inside a Status. Everything except the record id is encrypted
//  with the project's key before it is saved.
//

import SwiftUI
import CryptoKit

// MARK: - Model

struct StatusEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let statusID: UUID        // the Status this item belongs to
    var title: String
    var details: String
    var points: [String]      // unordered bullet points
    let createdAt: Date
    var checkedAt: Date?      // nil = not checked
}

private struct StatusStoredRecord: Codable {
    let id: UUID
    let blob: Data
}

enum StatusDataError: LocalizedError {
    case saveFailed

    var errorDescription: String? {
        "Couldn't save your changes. Please try again."
    }
}

// MARK: - Store

@Observable
final class StatusDataStore {
    private(set) var entries: [StatusEntry] = []

    private let projectID: UUID
    private let key: SymmetricKey

    init(projectID: UUID, key: SymmetricKey) {
        self.projectID = projectID
        self.key = key
        entries = read()
    }

    // MARK: Queries

    /// Newest first.
    func entries(for statusID: UUID) -> [StatusEntry] {
        entries.filter { $0.statusID == statusID }.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: Changes

    func addEntry(statusID: UUID, title: String, details: String, points: [String]) throws {
        let entry = StatusEntry(id: UUID(), statusID: statusID, title: title, details: details,
                                points: points, createdAt: Date(), checkedAt: nil)
        let updated = [entry] + entries
        try write(updated)
        entries = updated
    }

    /// Only non-nil fields are changed.
    func updateEntry(_ entry: StatusEntry, title: String?, details: String?, points: [String]?) throws {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var updated = entries
        if let title { updated[index].title = title }
        if let details { updated[index].details = details }
        if let points { updated[index].points = points }
        try write(updated)
        entries = updated
    }

    func deleteEntry(_ entry: StatusEntry) {
        let updated = entries.filter { $0.id != entry.id }
        guard (try? write(updated)) != nil else { return }
        entries = updated
    }

    /// Ticking stores the current date and time; unticking clears it.
    func setChecked(_ entry: StatusEntry, checked: Bool) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var updated = entries
        updated[index].checkedAt = checked ? Date() : nil
        guard (try? write(updated)) != nil else { return }
        entries = updated
    }

    /// Call when a whole Status is deleted.
    func deleteAll(forStatus statusID: UUID) {
        let updated = entries.filter { $0.statusID != statusID }
        try? write(updated)
        entries = updated
    }

    // MARK: Erase

    static func eraseAll(for projectID: UUID) {
        UserDefaults.standard.removeObject(forKey: storageKey(projectID))
    }

    // MARK: Encrypted persistence

    static func storageKey(_ id: UUID) -> String { "projectStatusEntries.\(id.uuidString)" }

    private func write(_ values: [StatusEntry]) throws {
        do {
            let records = try values.map { value -> StatusStoredRecord in
                let json = try JSONEncoder().encode(value)
                let blob = try CryptoManager.encrypt(String(decoding: json, as: UTF8.self), with: key)
                return StatusStoredRecord(id: value.id, blob: blob)
            }
            UserDefaults.standard.set(try JSONEncoder().encode(records), forKey: Self.storageKey(projectID))
        } catch {
            throw StatusDataError.saveFailed
        }
    }

    private func read() -> [StatusEntry] {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey(projectID)),
              let records = try? JSONDecoder().decode([StatusStoredRecord].self, from: data) else { return [] }
        return records.compactMap { record in
            guard let text = try? CryptoManager.decrypt(record.blob, with: key) else { return nil }
            return try? JSONDecoder().decode(StatusEntry.self, from: Data(text.utf8))
        }
    }
}
