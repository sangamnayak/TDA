//
//  ProjectTransfer.swift
//  TheDApp
//
//  Export a project to one encrypted file (.tdaproject) and import it back.
//
//  File layout:
//    8 bytes   "TDAPRJ01"           (plain: lets the app recognise its own files)
//    1 byte    salt length
//    n bytes   the project's key salt (plain: needed to derive the key again)
//    rest      AES-GCM sealed package, using the project's own encryption key
//
//  The package holds the project record (name, description, symbol) and every saved
//  blob of the project (items, To Do lists and tasks, status entries). Nothing readable
//  is outside the sealed part, and the key itself is never written anywhere.
//

import Foundation
import CryptoKit
import UniformTypeIdentifiers

enum ProjectTransferError: LocalizedError {
    case wrongKey
    case notAProjectFile
    case exportFailed

    var errorDescription: String? {
        switch self {
        case .wrongKey:        return "Incorrect encryption key."
        case .notAProjectFile: return "This isn't a valid TheDApp project file."
        case .exportFailed:    return "Couldn't create the export file. Please try again."
        }
    }
}

enum ProjectTransfer {
    static let fileExtension = "tdaproject"
    static var fileType: UTType { UTType(filenameExtension: fileExtension, conformingTo: .data) ?? .data }

    private static let magic = Data("TDAPRJ01".utf8)
    private static let minimumSealedSize = 28      // AES-GCM: 12-byte nonce + 16-byte tag

    private struct Package: Codable {
        let version: Int
        let project: Project
        /// Raw stored bytes (already encrypted record by record), by logical name.
        let blobs: [String: Data]
    }

    /// Logical name -> where that data lives in UserDefaults for this project.
    /// The key names come from the data stores themselves, so they can't drift apart.
    private static func storageKeys(for id: UUID) -> [String: String] {
        [
            "items":     ProjectDataStore.storageKey(for: id),
            "todoLists": ToDoDataStore.listsKey(id),
            "todoTasks": ToDoDataStore.tasksKey(id),
            "status":    StatusDataStore.storageKey(id)
        ]
    }

    // MARK: - Export

    /// The caller must already have checked `keyText` against the project (ProjectStore.verifyKey).
    static func export(project: Project, keyText: String) throws -> Data {
        let key = CryptoManager.symmetricKey(from: keyText, salt: project.keySalt)

        var blobs: [String: Data] = [:]
        for (name, storageKey) in storageKeys(for: project.id) {
            if let data = UserDefaults.standard.data(forKey: storageKey) { blobs[name] = data }
        }

        guard project.keySalt.count < 256,
              let json = try? JSONEncoder().encode(Package(version: 1, project: project, blobs: blobs)),
              let sealed = try? AES.GCM.seal(json, using: key).combined else {
            throw ProjectTransferError.exportFailed
        }

        var file = magic
        file.append(UInt8(project.keySalt.count))
        file.append(project.keySalt)
        file.append(sealed)
        return file
    }

    /// A suggested file name: the project name without characters that file systems dislike.
    static func fileName(for project: Project) -> String {
        let cleaned = project.name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters))
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Project" : cleaned
    }

    // MARK: - Import

    /// Quick check, without a key, that this is one of our files.
    static func isProjectFile(_ file: Data) -> Bool {
        (try? parse(file)) != nil
    }

    private static func parse(_ file: Data) throws -> (salt: Data, sealed: Data) {
        let bytes = Data(file)                         // reset indices
        guard bytes.count > magic.count + 1,
              bytes.prefix(magic.count) == magic else { throw ProjectTransferError.notAProjectFile }

        let saltLength = Int(bytes[magic.count])
        let saltStart = magic.count + 1
        let sealedStart = saltStart + saltLength
        guard saltLength > 0, bytes.count >= sealedStart + minimumSealedSize else {
            throw ProjectTransferError.notAProjectFile
        }
        return (Data(bytes[saltStart..<sealedStart]), Data(bytes[sealedStart...]))
    }

    /// Opens the file with the key and adds the project to `store`.
    /// If a project with the same id is already on this device, the file is added as a copy
    /// so nothing is overwritten.
    @discardableResult
    static func importProject(file: Data, keyText: String, into store: ProjectStore) throws -> Project {
        let (salt, sealed) = try parse(file)
        let key = CryptoManager.symmetricKey(from: keyText, salt: salt)

        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: key) else { throw ProjectTransferError.wrongKey }

        guard let package = try? JSONDecoder().decode(Package.self, from: plain),
              package.version == 1,
              package.project.keySalt == salt else { throw ProjectTransferError.notAProjectFile }

        var project = package.project
        if store.projects.contains(where: { $0.id == project.id }) {
            let newName = project.name + " (copy)"
            guard let check = try? CryptoManager.encrypt(newName, with: key) else {
                throw ProjectTransferError.exportFailed
            }
            project = Project(id: UUID(), name: newName, details: project.details,
                              symbol: project.symbol, keySalt: project.keySalt, keyCheck: check)
        }

        let keys = storageKeys(for: project.id)
        for (name, data) in package.blobs {
            if let storageKey = keys[name] { UserDefaults.standard.set(data, forKey: storageKey) }
        }
        store.importProject(project)
        return project
    }
}
