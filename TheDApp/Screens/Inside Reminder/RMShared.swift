//
//  RMShared.swift
//  TheDApp
//
//  Shared by the app AND the widget extension (tick both targets in File Inspector > Target Membership).
//  RMModels.swift needs both targets ticked too.
//
//  The Reminder module's file. It lives in the shared App Group folder so the home-screen
//  widget can read it. It is plain JSON, not encrypted, like the To Do List module's file.
//

import Foundation
import WidgetKit

enum RMFile {
    /// Same id the widget used for project reminders, so a Reminders widget that is already
    /// on the home screen keeps working and now shows this module's reminders.
    static let widgetKind = "UpcomingRemindersWidget"

    private static let fileName = "reminders.json"

    private static var appSupport: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        return support
    }

    private static var sharedFolder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetShare.appGroup)
    }

    private static var url: URL {
        (sharedFolder ?? appSupport).appendingPathComponent(fileName)
    }

    /// Where the reminders file is. Used by the full backup.
    static var storageURL: URL { url }

    /// False means the file is in the app's private folder, which the widget can't read.
    static var isSharedWithWidget: Bool { sharedFolder != nil }

    /// Why the widget has (or hasn't) got reminders.
    enum Status {
        case ok(RMPayload)
        case noGroup
        case noFile
        case unreadable
    }

    static func status() -> Status {
        guard isSharedWithWidget else { return .noGroup }
        guard let data = try? Data(contentsOf: url) else { return .noFile }
        guard var payload = try? JSONDecoder().decode(RMPayload.self, from: data) else { return .unreadable }
        if !payload.lists.contains(where: { $0.id == RMList.inboxID }) { payload.lists.insert(.inbox, at: 0) }
        return .ok(payload)
    }

    /// The saved file exactly as it is on disk (used by the full backup).
    static func rawData() -> Data? { try? Data(contentsOf: url) }

    /// Puts a file from a backup back, then refreshes the widgets.
    static func restoreRaw(_ data: Data) {
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
    }

    static func load() -> RMPayload {
        guard let data = try? Data(contentsOf: url) else { return RMPayload() }
        if var payload = try? JSONDecoder().decode(RMPayload.self, from: data) {
            if !payload.lists.contains(where: { $0.id == RMList.inboxID }) { payload.lists.insert(.inbox, at: 0) }
            return payload
        }
        // Keep the unreadable file instead of overwriting it.
        try? FileManager.default.copyItem(at: url, to: url.appendingPathExtension("corrupt"))
        return RMPayload()
    }

    @discardableResult
    static func save(_ payload: RMPayload) -> Bool {
        guard let data = try? JSONEncoder().encode(payload) else { return false }
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            return false
        }
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
        return true
    }

    /// Reminders saved before the widget existed are in the app's private folder.
    /// Move them to the shared folder once.
    static func migrateIfNeeded() {
        guard let shared = sharedFolder else { return }
        let old = appSupport.appendingPathComponent(fileName)
        let new = shared.appendingPathComponent(fileName)
        let fm = FileManager.default
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        do {
            try fm.copyItem(at: old, to: new)
            try? fm.removeItem(at: old)
        } catch {
            // The old file stays where it is; nothing is lost.
        }
    }

    /// Erases every reminder (used when the account is erased).
    static func erase() {
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: appSupport.appendingPathComponent(fileName))
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: "TheDAppPagerWidget")
    }
}
