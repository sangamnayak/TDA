//
//  FullBackup.swift
//  TheDApp
//
//  One backup file (.tdabackup) with everything the app keeps on this phone, so it can be
//  brought back after the app is deleted and installed again.
//
//  iOS removes an app's data when the app is deleted and gives the app no way to know that
//  it is about to be deleted. So the backup is something the user does first, from Settings.
//
//  What is inside: the Projects (still encrypted with their own keys), the To Do List, the
//  Reminders and the Budget (still encrypted with its own key). The account (ID and password)
//  is NOT included: after reinstalling, create the account again, then restore.
//
//  The whole file is sealed with a backup password the user chooses (AES-GCM, key from
//  PBKDF2). Nothing readable is outside the sealed part and the password is never stored.
//
//  File layout:
//    8 bytes   "TDABAK01"
//    1 byte    salt length, then the salt
//    rest      AES-GCM sealed JSON package
//

import SwiftUI
import CryptoKit
import UniformTypeIdentifiers
import WidgetKit

enum FullBackupError: LocalizedError {
    case wrongPassword
    case notABackup
    case failed

    var errorDescription: String? {
        switch self {
        case .wrongPassword: return "Incorrect backup password."
        case .notABackup:    return "This isn't a valid TheDApp backup file."
        case .failed:        return "Couldn't create the backup. Please try again."
        }
    }
}

enum FullBackup {
    static let fileExtension = "tdabackup"
    static var fileType: UTType { UTType(filenameExtension: fileExtension, conformingTo: .data) ?? .data }
    static let lastBackupKey = "lastFullBackupAt"

    private static let magic = Data("TDABAK01".utf8)
    private static let projectsKey = "projects"          // same key ProjectStore saves under

    private struct Package: Codable {
        let version: Int
        let created: Date
        /// "ud:<key>" = a UserDefaults value, "file:<name>" = a saved file. Raw bytes, as stored.
        let entries: [String: Data]
    }

    // MARK: - What is backed up

    /// UserDefaults keys that hold data.
    private static func defaultsKeys() -> [String] {
        var keys = [projectsKey, BGFile.saltKey, BGFile.verifierKey]
        if let data = UserDefaults.standard.data(forKey: projectsKey),
           let projects = try? JSONDecoder().decode([Project].self, from: data) {
            for p in projects {
                keys.append(ProjectDataStore.storageKey(for: p.id))
                keys.append(ToDoDataStore.listsKey(p.id))
                keys.append(ToDoDataStore.tasksKey(p.id))
                keys.append(StatusDataStore.storageKey(p.id))
            }
        }
        return keys
    }

    /// Saved files that hold data.
    private static func files() -> [String: URL] {
        [
            "reminders.json": RMFile.storageURL,
            "todolist.json": TDFile.storageURL,
            "budget.tdab": BGFile.url
        ]
    }

    /// True when there is anything worth backing up.
    static var hasData: Bool {
        UserDefaults.standard.data(forKey: projectsKey) != nil
            || files().values.contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    static var lastBackup: Date? {
        let t = UserDefaults.standard.double(forKey: lastBackupKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    // MARK: - Export

    static func export(password: String) throws -> Data {
        var entries: [String: Data] = [:]
        for key in defaultsKeys() {
            if let data = UserDefaults.standard.data(forKey: key) { entries["ud:" + key] = data }
        }
        for (name, url) in files() {
            if let data = try? Data(contentsOf: url) { entries["file:" + name] = data }
        }

        let salt = CryptoManager.randomSalt()
        let key = CryptoManager.symmetricKey(from: password, salt: salt)
        guard let json = try? JSONEncoder().encode(Package(version: 1, created: Date(), entries: entries)),
              let sealed = try? AES.GCM.seal(json, using: key).combined else { throw FullBackupError.failed }

        var file = magic
        file.append(UInt8(salt.count))
        file.append(salt)
        file.append(sealed)
        return file
    }

    /// Call when the user has saved the file, so Settings can show when the last backup was made.
    static func markBackedUp() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastBackupKey)
    }

    // MARK: - Restore

    /// Quick check, without the password, that this is one of our files.
    static func isBackupFile(_ file: Data) -> Bool { (try? parse(file)) != nil }

    private static func parse(_ file: Data) throws -> (salt: Data, sealed: Data) {
        let bytes = Data(file)                              // reset indices
        guard bytes.count > magic.count + 1, bytes.prefix(magic.count) == magic else { throw FullBackupError.notABackup }
        let saltLength = Int(bytes[magic.count])
        let start = magic.count + 1
        guard saltLength > 0, bytes.count >= start + saltLength + 28 else { throw FullBackupError.notABackup }
        return (Data(bytes[start..<(start + saltLength)]), Data(bytes[(start + saltLength)...]))
    }

    /// Replaces what is on this phone with what is in the backup. Returns the date the backup was made.
    @discardableResult
    static func restore(file: Data, password: String) throws -> Date {
        let (salt, sealed) = try parse(file)
        let key = CryptoManager.symmetricKey(from: password, salt: salt)
        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: key) else { throw FullBackupError.wrongPassword }
        guard let package = try? JSONDecoder().decode(Package.self, from: plain) else { throw FullBackupError.notABackup }

        // Clear what is here first, so nothing old is left mixed in.
        for key in defaultsKeys() { UserDefaults.standard.removeObject(forKey: key) }
        let known = files()
        for url in known.values { try? FileManager.default.removeItem(at: url) }

        for (name, data) in package.entries {
            if name.hasPrefix("ud:") {
                UserDefaults.standard.set(data, forKey: String(name.dropFirst(3)))
            } else if name.hasPrefix("file:"), let url = known[String(name.dropFirst(5))] {
                try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return package.created
    }
}

/// Lets SwiftUI's file exporter save the backup to Files, iCloud Drive, AirDrop and so on.
struct FullBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    static var writableContentTypes: [UTType] { [FullBackup.fileType] }

    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
