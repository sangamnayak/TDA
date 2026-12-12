//
//  ProjectStore.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct Project: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var details: String
    var symbol: String        // SF Symbol name
    let keySalt: Data
    var keyCheck: Data        // the project name, encrypted with the project's key; a wrong key can't decrypt it
}

enum ProjectError: LocalizedError {
    case wrongKey

    var errorDescription: String? {
        "Incorrect encryption key. Changes were not saved."
    }
}

@Observable
final class ProjectStore {
    private(set) var projects: [Project] = []

    private static let storageKey = "projects"

    init() {
        LegacyKeyCleanup.run()   // one-time: removes keys stored by the old Face ID feature
        load()
    }

    func add(name: String, details: String, symbol: String, keyText: String) throws {
        let salt = CryptoManager.randomSalt()
        let key = CryptoManager.symmetricKey(from: keyText, salt: salt)
        // The key itself is never stored. Only the project name encrypted with it is.
        let check = try CryptoManager.encrypt(name, with: key)

        projects.append(Project(id: UUID(), name: name, details: details,
                                symbol: symbol, keySalt: salt, keyCheck: check))
        save()
    }

    /// Only non-nil fields are changed. The encryption key must be correct.
    func update(_ project: Project, name: String?, details: String?,
                symbol: String?, keyText: String) throws {
        guard verifyKey(keyText, for: project) else { throw ProjectError.wrongKey }
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }

        if let name {
            projects[index].name = name
            // Keep the encrypted copy of the name in step with the visible one.
            let key = CryptoManager.symmetricKey(from: keyText, salt: project.keySalt)
            projects[index].keyCheck = try CryptoManager.encrypt(name, with: key)
        }
        if let details { projects[index].details = details }
        if let symbol { projects[index].symbol = symbol }
        save()
    }

    /// Adds a project restored from an export file (its data is written by ProjectTransfer).
    func importProject(_ project: Project) {
        projects.append(project)
        save()
    }

    func delete(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        save()
    }

    /// A key is right only if it can decrypt the project's encrypted name.
    /// AES-GCM is authenticated, so a wrong key always fails to decrypt.
    func verifyKey(_ keyText: String, for project: Project) -> Bool {
        let key = CryptoManager.symmetricKey(from: keyText, salt: project.keySalt)
        return (try? CryptoManager.decrypt(project.keyCheck, with: key)) != nil
    }

    // MARK: - Persistence (UserDefaults)

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode([Project].self, from: data) else { return }
        projects = saved
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
