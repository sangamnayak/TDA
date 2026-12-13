//
//  WidgetShare.swift
//  TheDApp
//
//  Shared by the app AND the widget extension (tick both targets in File Inspector > Target Membership).
//
//  Project data is encrypted with a key that is never stored, so a widget can't read it.
//  When the user explicitly allows it for a project, a small copy of that project's upcoming
//  reminders (title + time only, never the description) is saved for the widget:
//    - in the shared App Group container,
//    - sealed with AES-GCM using a random key kept in the shared Keychain,
//    - removed when the user turns sharing off, deletes the project or erases the account.
//

import Foundation
import CryptoKit
import Security
import WidgetKit

struct WidgetReminder: Codable, Identifiable, Equatable {
    let id: UUID
    let projectID: UUID
    let title: String
    let due: Date
}

enum WidgetShare {
    /// Must match the App Group added to BOTH targets under Signing & Capabilities.
    static let appGroup = "group.raxmice.in.TheDApp"
    static let widgetKind = "UpcomingRemindersWidget"

    private static let fileName = "widget-reminders.bin"
    private static let keychainService = "raxmice.in.TheDApp.widgetShare"
    private static let keychainAccount = "snapshot-key"

    // MARK: - Per-project opt-in (app only)

    private static func flagKey(_ projectID: UUID) -> String { "widgetShare.\(projectID.uuidString)" }

    static func isEnabled(for projectID: UUID) -> Bool {
        UserDefaults.standard.bool(forKey: flagKey(projectID))
    }

    static func setEnabled(_ on: Bool, for projectID: UUID) {
        UserDefaults.standard.set(on, forKey: flagKey(projectID))
    }

    // MARK: - Writing (app)

    /// Replaces this project's entries with `reminders` and refreshes the widget.
    /// If the copy can't be saved securely, nothing is written.
    @discardableResult
    static func replace(projectID: UUID, with reminders: [WidgetReminder]) -> Bool {
        var all = load().filter { $0.projectID != projectID }
        all.append(contentsOf: reminders)
        return save(all)
    }

    /// Removes this project's entries (sharing turned off, or project deleted).
    static func remove(projectID: UUID) {
        setEnabled(false, for: projectID)
        let remaining = load().filter { $0.projectID != projectID }
        save(remaining)
    }

    /// Removes everything the widget can see, including the key. Used when the account is erased.
    static func removeAll() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
    }

    // MARK: - Reading (app and widget)

    /// Why the widget has (or hasn't) got data. Lets the widget say what is wrong instead of just "empty".
    enum Status {
        case ok([WidgetReminder])
        case noGroup       // App Group missing on this target (or name mismatch)
        case noData        // nothing has been shared yet
        case noKey         // Keychain Sharing missing, or the key was never created
        case unreadable    // file exists but can't be opened with the key
    }

    static func status() -> Status {
        guard let url = fileURL else { return .noGroup }
        guard let blob = try? Data(contentsOf: url) else { return .noData }
        guard let key = key(create: false) else { return .noKey }
        guard let box = try? AES.GCM.SealedBox(combined: blob),
              let plain = try? AES.GCM.open(box, using: key) else { return .unreadable }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let list = try? decoder.decode([WidgetReminder].self, from: plain) else { return .unreadable }
        return .ok(list)
    }

    static func load() -> [WidgetReminder] {
        if case .ok(let list) = status() { return list }
        return []
    }

    /// True when the App Group folder is reachable and the shared key can be created or read.
    /// Called before the user is told sharing is on, so a broken setup is reported right away.
    static func canShare() -> Bool {
        fileURL != nil && key(create: true) != nil
    }

    // MARK: - Internals

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent(fileName)
    }

    @discardableResult
    private static func save(_ reminders: [WidgetReminder]) -> Bool {
        guard let url = fileURL else { return false }

        if reminders.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else {
            guard let key = key(create: true) else { return false }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            guard let json = try? encoder.encode(reminders),
                  let sealed = try? AES.GCM.seal(json, using: key).combined else { return false }
            do {
                try sealed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                return false
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
        return true
    }

    /// Random key kept in the Keychain. App and widget read the same item through Keychain Sharing.
    private static func key(create: Bool) -> SymmetricKey? {
        let lookup: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: keychainAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(lookup as CFDictionary, &item) == errSecSuccess, let data = item as? Data {
            return SymmetricKey(data: data)
        }
        guard create else { return nil }

        let fresh = SymmetricKey(size: .bits256)
        let data = fresh.withUnsafeBytes { Data($0) }
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: keychainAccount,
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock
        ]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? fresh : nil
    }
}
