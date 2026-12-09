//
//  LegacyKeyCleanup.swift
//  TheDApp
//
//  The Face ID feature stored project keys in the Keychain. That feature is gone,
//  so this removes anything it left behind. Safe to delete once every device has run it.
//

import Foundation
import Security

enum LegacyKeyCleanup {
    static func run() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "raxmice.in.TheDApp.projectKeys"
        ]
        SecItemDelete(query as CFDictionary)

        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("biometricDeclined.") {
            defaults.removeObject(forKey: key)
        }
    }
}
