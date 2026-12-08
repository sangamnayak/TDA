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
    let keyCheck: Data        // encrypted check phrase; proves a typed key is correct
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
    private static let checkPhrase = "project-key-check"

    init() { load() }

    func add(name: String, details: String, symbol: String, keyText: String) throws {
        let salt = CryptoManager.randomSalt()
        let key = CryptoManager.symmetricKey(from: keyText, salt: salt)
        let check = try CryptoManager.encrypt(Self.checkPhrase, with: key)

        projects.append(Project(id: UUID(), name: name, details: details,
                                symbol: symbol, keySalt: salt, keyCheck: check))
        save()
    }

    /// Only non-nil fields are changed. The encryption key must be correct.
    func update(_ project: Project, name: String?, details: String?,
                symbol: String?, keyText: String) throws {
        guard verifyKey(keyText, for: project) else { throw ProjectError.wrongKey }
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }

        if let name { projects[index].name = name }
        if let details { projects[index].details = details }
        if let symbol { projects[index].symbol = symbol }
        save()
    }

    func delete(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        save()
    }

    func verifyKey(_ keyText: String, for project: Project) -> Bool {
        let key = CryptoManager.symmetricKey(from: keyText, salt: project.keySalt)
        return (try? CryptoManager.decrypt(project.keyCheck, with: key)) == Self.checkPhrase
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
