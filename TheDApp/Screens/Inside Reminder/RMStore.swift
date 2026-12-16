//
//  RMStore.swift
//  TheDApp
//
//  The Reminder module's storage, logic and notifications.
//
//  Notifications have two buttons, Done and Snooze, and they work even when the app is
//  closed. Repeating reminders use repeating notifications, so they keep ringing without
//  the app having to be opened.
//

import Foundation
import UserNotifications

// MARK: - File

enum RMFile {
    private static var url: URL? {
        guard let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true) else { return nil }
        return base.appendingPathComponent("reminders.json")
    }

    static func load() -> RMPayload {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return RMPayload() }
        do {
            var payload = try JSONDecoder().decode(RMPayload.self, from: Data(contentsOf: url))
            if !payload.lists.contains(where: { $0.id == RMList.inboxID }) { payload.lists.insert(.inbox, at: 0) }
            return payload
        } catch {
            // Keep the unreadable file instead of overwriting it.
            try? FileManager.default.copyItem(at: url, to: url.appendingPathExtension("corrupt"))
            return RMPayload()
        }
    }

    @discardableResult
    static func save(_ payload: RMPayload) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(payload) else { return false }
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }
}

// MARK: - Changes that both the app and the notification buttons use

enum RMEngine {
    /// Marks a reminder done. A repeating reminder moves to its next date instead.
    static func complete(_ id: UUID, in payload: inout RMPayload) {
        guard let i = payload.items.firstIndex(where: { $0.id == id }) else { return }
        var item = payload.items[i]
        if item.repeatRule != .none, let date = item.date,
           let next = item.nextDate(after: max(Date(), date)) {
            item.date = next
            item.snoozedUntil = nil
            item.completedAt = Date()
        } else {
            item.isDone = true
            item.completedAt = Date()
            item.snoozedUntil = nil
        }
        payload.items[i] = item
    }

    static func reopen(_ id: UUID, in payload: inout RMPayload) {
        guard let i = payload.items.firstIndex(where: { $0.id == id }) else { return }
        payload.items[i].isDone = false
        payload.items[i].completedAt = nil
    }

    static func snooze(_ id: UUID, minutes: Int, in payload: inout RMPayload) {
        guard let i = payload.items.firstIndex(where: { $0.id == id }) else { return }
        payload.items[i].snoozedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
    }
}

extension Notification.Name {
    static let rmDataChanged = Notification.Name("rmDataChanged")
}

// MARK: - Store

@Observable
final class RMStore {
    private(set) var payload: RMPayload
    @ObservationIgnored nonisolated(unsafe) private var observer: NSObjectProtocol?

    init() {
        payload = RMFile.load()
        RMNotifier.setUp()
        RMNotifier.sync(payload.items)
        // A notification button changed the file while the app was open.
        observer = NotificationCenter.default.addObserver(forName: .rmDataChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.payload = RMFile.load() }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    var lists: [RMList] { payload.lists }
    var items: [RMItem] { payload.items }

    func list(for id: UUID) -> RMList { payload.lists.first { $0.id == id } ?? .inbox }

    // MARK: Queries

    func items(filter: RMFilter, listID: UUID?, search: String, sort: RMSort) -> [RMItem] {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        let now = Date()
        return payload.items
            .filter { filter.matches($0, now: now) }
            .filter { listID == nil || $0.listID == listID }
            .filter { item in
                guard !words.isEmpty else { return true }
                let hay = [item.title, item.notes].joined(separator: "\n")
                return words.allSatisfy { hay.localizedStandardContains($0) }
            }
            .sorted { sort.areInOrder($0, $1) }
    }

    func count(_ filter: RMFilter) -> Int {
        let now = Date()
        return payload.items.filter { filter.matches($0, now: now) }.count
    }

    func openCount(in list: RMList) -> Int {
        payload.items.filter { !$0.isDone && $0.listID == list.id }.count
    }

    var completedCount: Int { payload.items.filter(\.isDone).count }

    // MARK: Reminders

    func add(_ item: RMItem) { mutate { $0.items.append(item) } }

    func update(_ item: RMItem) {
        mutate {
            guard let i = $0.items.firstIndex(where: { $0.id == item.id }) else { return }
            $0.items[i] = item
        }
    }

    func delete(_ item: RMItem) { mutate { $0.items.removeAll { $0.id == item.id } } }

    func toggleDone(_ item: RMItem) {
        mutate {
            if item.isDone { RMEngine.reopen(item.id, in: &$0) } else { RMEngine.complete(item.id, in: &$0) }
        }
    }

    func toggleFlag(_ item: RMItem) {
        mutate {
            guard let i = $0.items.firstIndex(where: { $0.id == item.id }) else { return }
            $0.items[i].isFlagged.toggle()
        }
    }

    func snooze(_ item: RMItem, minutes: Int) { mutate { RMEngine.snooze(item.id, minutes: minutes, in: &$0) } }

    func clearCompleted() { mutate { $0.items.removeAll { $0.isDone } } }

    // MARK: Lists

    func addList(name: String, colorName: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate { $0.lists.append(RMList(name: trimmed, colorName: colorName)) }
    }

    func updateList(_ list: RMList, name: String, colorName: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate {
            guard let i = $0.lists.firstIndex(where: { $0.id == list.id }) else { return }
            $0.lists[i].name = trimmed
            $0.lists[i].colorName = colorName
        }
    }

    /// Reminders of a deleted list move to the default list, which can't be deleted.
    func deleteList(_ list: RMList) {
        guard list.id != RMList.inboxID else { return }
        mutate {
            for i in $0.items.indices where $0.items[i].listID == list.id { $0.items[i].listID = RMList.inboxID }
            $0.lists.removeAll { $0.id == list.id }
        }
    }

    // MARK: Saving

    private func mutate(_ change: (inout RMPayload) -> Void) {
        var updated = payload
        change(&updated)
        guard RMFile.save(updated) else { return }
        payload = updated
        RMNotifier.sync(updated.items)
    }
}

// MARK: - Notifications

enum RMNotifier {
    nonisolated static let category = "RM_REMINDER"
    nonisolated static let doneAction = "RM_DONE"
    nonisolated static let snooze10Action = "RM_SNOOZE_10"
    nonisolated static let snooze60Action = "RM_SNOOZE_60"
    private nonisolated static let prefix = "rm."
    private nonisolated static let maxRequests = 56          // iOS keeps at most 64 pending notifications

    /// Registers the Done / Snooze buttons and the delegate. Safe to call more than once.
    static func setUp() {
        let center = UNUserNotificationCenter.current()
        center.delegate = RMNotificationDelegate.shared
        let done = UNNotificationAction(identifier: doneAction, title: "Done", options: [])
        let s10 = UNNotificationAction(identifier: snooze10Action, title: "Snooze 10 min", options: [])
        let s60 = UNNotificationAction(identifier: snooze60Action, title: "Snooze 1 hour", options: [])
        // Keep other categories (if any) and add ours.
        center.getNotificationCategories { existing in
            var all = existing.filter { $0.identifier != category }
            all.insert(UNNotificationCategory(identifier: category, actions: [done, s10, s60],
                                              intentIdentifiers: [], options: []))
            center.setNotificationCategories(all)
        }
    }

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Replaces all reminder notifications with the ones the current reminders need.
    static func sync(_ items: [RMItem]) {
        let center = UNUserNotificationCenter.current()
        let now = Date()
        let requests = buildRequests(items, now: now)
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for request in requests { center.add(request) }
        }
    }

    // MARK: Building

    private static func buildRequests(_ items: [RMItem], now: Date) -> [UNNotificationRequest] {
        let active = items
            .filter { !$0.isDone && ($0.dueMoment != nil || $0.snoozeActive) }
            .sorted { ($0.dueMoment ?? .distantFuture) < ($1.dueMoment ?? .distantFuture) }

        var result: [UNNotificationRequest] = []
        for item in active {
            let batch = requests(for: item, now: now)
            if result.count + batch.count > maxRequests { break }
            result += batch
        }
        return result
    }

    private static func content(for item: RMItem, early: Bool = false) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = item.title
        if early {
            c.body = "Coming up: \(RMFormat.when(item))"
        } else {
            c.body = item.notes.isEmpty ? "Reminder" : item.notes
        }
        c.sound = .default
        c.categoryIdentifier = category
        c.userInfo = ["rmID": item.id.uuidString]
        return c
    }

    private static func request(_ item: RMItem, suffix: String, components: DateComponents,
                                repeats: Bool, early: Bool = false) -> UNNotificationRequest {
        UNNotificationRequest(identifier: "\(prefix)\(item.id.uuidString).\(suffix)",
                              content: content(for: item, early: early),
                              trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats))
    }

    private static func requests(for item: RMItem, now: Date) -> [UNNotificationRequest] {
        let cal = Calendar.current
        var out: [UNNotificationRequest] = []

        // Snoozed: one extra notification at the snooze time.
        if let snooze = item.snoozedUntil, snooze > now {
            let parts = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: snooze)
            out.append(request(item, suffix: "snooze", components: parts, repeats: false))
        }

        guard let due = item.dueMoment else { return out }
        let hm = cal.dateComponents([.hour, .minute], from: due)
        let weekday = cal.component(.weekday, from: due)
        let day = cal.component(.day, from: due)
        let month = cal.component(.month, from: due)

        // Early alert for the next time it is due.
        if item.earlyMinutes > 0 {
            let early = due.addingTimeInterval(-TimeInterval(item.earlyMinutes * 60))
            if early > now {
                let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: early)
                out.append(request(item, suffix: "early", components: parts, repeats: false, early: true))
            }
        }

        // A repeating reminder that starts far in the future begins with a single notification.
        let startsSoon = due < now.addingTimeInterval(24 * 3600)
        if item.repeatRule == .none || !startsSoon {
            if due > now {
                let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                out.append(request(item, suffix: "main", components: parts, repeats: false))
            }
            return out
        }

        switch item.repeatRule {
        case .none:
            break
        case .daily:
            out.append(request(item, suffix: "main", components: hm, repeats: true))
        case .weekdays:
            for wd in 2...6 {
                var parts = hm; parts.weekday = wd
                out.append(request(item, suffix: "wd\(wd)", components: parts, repeats: true))
            }
        case .weekly:
            var parts = hm; parts.weekday = weekday
            out.append(request(item, suffix: "main", components: parts, repeats: true))
        case .monthly:
            var parts = hm; parts.day = day
            out.append(request(item, suffix: "main", components: parts, repeats: true))
        case .yearly:
            var parts = hm; parts.month = month; parts.day = day
            out.append(request(item, suffix: "main", components: parts, repeats: true))
        case .custom:
            let days = item.customDays.isEmpty ? [weekday] : item.customDays
            for wd in Set(days) where (1...7).contains(wd) {
                var parts = hm; parts.weekday = wd
                out.append(request(item, suffix: "wd\(wd)", components: parts, repeats: true))
            }
        }
        return out
    }
}

/// Shows reminders while the app is open, and handles the Done / Snooze buttons.
final class RMNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RMNotificationDelegate()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let idString = response.notification.request.content.userInfo["rmID"] as? String
        guard let idString, let id = UUID(uuidString: idString) else { completionHandler(); return }

        let handler = completionHandler
        Task { @MainActor in
            var payload = RMFile.load()
            var changed = true
            switch action {
            case RMNotifier.doneAction:      RMEngine.complete(id, in: &payload)
            case RMNotifier.snooze10Action:  RMEngine.snooze(id, minutes: 10, in: &payload)
            case RMNotifier.snooze60Action:  RMEngine.snooze(id, minutes: 60, in: &payload)
            default:                         changed = false
            }
            if changed {
                RMFile.save(payload)
                RMNotifier.sync(payload.items)
                NotificationCenter.default.post(name: .rmDataChanged, object: nil)
            }
            handler()
        }
    }
}
