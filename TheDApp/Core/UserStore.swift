//
//  UserStore.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import Foundation

enum UserStore {
    private static let defaults = UserDefaults.standard

    private enum Keys {
        static let seenIntro = "seenIntro"
        static let idSalt = "idSalt"
        static let idHash = "idHash"
        static let pwSalt = "pwSalt"
        static let pwHash = "pwHash"
        static let name = "name"
        static let welcome = "welcomeMessage"
        static let secQuestion = "secQuestion"
        static let secSalt = "secSalt"
        static let secHash = "secHash"
        static let resetFailures = "resetFailures"
        static let resetLockUntil = "resetLockUntil"
    }

    static var hasSeenIntro: Bool {
        get { defaults.bool(forKey: Keys.seenIntro) }
        set { defaults.set(newValue, forKey: Keys.seenIntro) }
    }
    
    static var welcomeMessage: String {
        get { defaults.string(forKey: Keys.welcome) ?? "Hello," }
        set { defaults.set(newValue, forKey: Keys.welcome) }
    }

    static var hasAccount: Bool { load() != nil }

    static func save(name: String, idSalt: Data, idHash: Data, pwSalt: Data, pwHash: Data) {
        defaults.set(name, forKey: Keys.name)
        defaults.set(idSalt, forKey: Keys.idSalt)
        defaults.set(idHash, forKey: Keys.idHash)
        defaults.set(pwSalt, forKey: Keys.pwSalt)
        defaults.set(pwHash, forKey: Keys.pwHash)
    }

    static func load() -> (name: String, idSalt: Data, idHash: Data, pwSalt: Data, pwHash: Data)? {
        guard let name = defaults.string(forKey: Keys.name),
              let idSalt = defaults.data(forKey: Keys.idSalt),
              let idHash = defaults.data(forKey: Keys.idHash),
              let pwSalt = defaults.data(forKey: Keys.pwSalt),
              let pwHash = defaults.data(forKey: Keys.pwHash) else { return nil }
        return (name, idSalt, idHash, pwSalt, pwHash)
    }

    // MARK: Security question (for "Forgot password")

    /// The question is kept as text so it can be shown. The answer is never kept: only a salted one-way hash.
    static func saveSecurity(question: String, salt: Data, hash: Data) {
        defaults.set(question, forKey: Keys.secQuestion)
        defaults.set(salt, forKey: Keys.secSalt)
        defaults.set(hash, forKey: Keys.secHash)
        resetFailures = 0
        resetLockUntil = 0
    }

    static func loadSecurity() -> (question: String, salt: Data, hash: Data)? {
        guard let question = defaults.string(forKey: Keys.secQuestion),
              let salt = defaults.data(forKey: Keys.secSalt),
              let hash = defaults.data(forKey: Keys.secHash) else { return nil }
        return (question, salt, hash)
    }

    /// Wrong answers in a row, and until when "Forgot password" is locked after too many.
    static var resetFailures: Int {
        get { defaults.integer(forKey: Keys.resetFailures) }
        set { defaults.set(newValue, forKey: Keys.resetFailures) }
    }
    static var resetLockUntil: Double {
        get { defaults.double(forKey: Keys.resetLockUntil) }
        set { defaults.set(newValue, forKey: Keys.resetLockUntil) }
    }

    /// Wipes everything this app has stored (profile and all future data).
    static func eraseAll() {
        WidgetShare.removeAll()                     // old widget copy of project reminders, if any
        RMFile.erase()                              // the Reminder module's reminders
        RMNotifier.sync([])                         // and their notifications
        BGFile.erase()                              // the Budget module's encrypted data
        BRPaths.erase()                             // the Book Reader's books and libraries
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let seen = hasSeenIntro
        defaults.removePersistentDomain(forName: bundleID)
        hasSeenIntro = seen
    }
}
