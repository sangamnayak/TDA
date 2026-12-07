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
        static let keySalt = "keySalt"
        static let nameEnc = "nameEnc"
    }

    static var hasSeenIntro: Bool {
        get { defaults.bool(forKey: Keys.seenIntro) }
        set { defaults.set(newValue, forKey: Keys.seenIntro) }
    }

    static var hasAccount: Bool { defaults.data(forKey: Keys.nameEnc) != nil }

    static func save(idSalt: Data, idHash: Data, pwSalt: Data, pwHash: Data,
                     keySalt: Data, nameEnc: Data) {
        defaults.set(idSalt, forKey: Keys.idSalt)
        defaults.set(idHash, forKey: Keys.idHash)
        defaults.set(pwSalt, forKey: Keys.pwSalt)
        defaults.set(pwHash, forKey: Keys.pwHash)
        defaults.set(keySalt, forKey: Keys.keySalt)
        defaults.set(nameEnc, forKey: Keys.nameEnc)
    }

    static func load() -> (idSalt: Data, idHash: Data, pwSalt: Data, pwHash: Data,
                           keySalt: Data, nameEnc: Data)? {
        guard let idSalt = defaults.data(forKey: Keys.idSalt),
              let idHash = defaults.data(forKey: Keys.idHash),
              let pwSalt = defaults.data(forKey: Keys.pwSalt),
              let pwHash = defaults.data(forKey: Keys.pwHash),
              let keySalt = defaults.data(forKey: Keys.keySalt),
              let nameEnc = defaults.data(forKey: Keys.nameEnc) else { return nil }
        return (idSalt, idHash, pwSalt, pwHash, keySalt, nameEnc)
    }
}
