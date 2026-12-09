//
//  BiometricKeyStore.swift
//  TheDApp
//
//  Lets a project be opened with Face ID / Touch ID instead of typing its key.
//  The project's derived key (never the typed text) is kept in the Keychain,
//  protected by biometrics, on this device only.
//

import Foundation
import CryptoKit
import LocalAuthentication
import Security

enum BiometricError: LocalizedError {
    case keyUnavailable
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .keyUnavailable:
            return "\(BiometricKeyStore.biometryName) unlock isn't available for this project any more. Please enter the encryption key."
        case .saveFailed:
            return "Couldn't turn on \(BiometricKeyStore.biometryName) for this project."
        }
    }
}

enum BiometricKeyStore {
    private static let service = "raxmice.in.TheDApp.projectKeys"

    // MARK: - Capability

    /// True when the device has biometrics set up and a passcode.
    static var isAvailable: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    static var biometryName: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default:       return "Face ID"
        }
    }

    static var symbolName: String {
        biometryName == "Touch ID" ? "touchid" : "faceid"
    }

    // MARK: - Per-project state

    private static func baseQuery(_ projectID: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: projectID.uuidString
        ]
    }

    /// Checks that a key is stored, without showing any biometric prompt.
    static func isEnabled(for projectID: UUID) -> Bool {
        let context = LAContext()
        context.interactionNotAllowed = true
        var query = baseQuery(projectID)
        query[kSecReturnAttributes as String] = true
        query[kSecUseAuthenticationContext as String] = context
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    private static func declinedKey(_ projectID: UUID) -> String {
        "biometricDeclined.\(projectID.uuidString)"
    }

    /// Set when the user taps "Not Now", so we don't ask on every open.
    static func isDeclined(for projectID: UUID) -> Bool {
        UserDefaults.standard.bool(forKey: declinedKey(projectID))
    }

    static func setDeclined(_ declined: Bool, for projectID: UUID) {
        UserDefaults.standard.set(declined, forKey: declinedKey(projectID))
    }

    // MARK: - Authenticate

    static func authenticate(reason: String) async throws {
        let context = LAContext()
        context.localizedFallbackTitle = ""      // hide "Enter Password"; the key field is the fallback
        _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                             localizedReason: reason)
    }

    // MARK: - Save / load / remove

    static func save(_ key: SymmetricKey, for projectID: UUID) throws {
        remove(for: projectID)

        guard let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
            .biometryCurrentSet,
            nil
        ) else { throw BiometricError.saveFailed }

        var query = baseQuery(projectID)
        query[kSecAttrAccessControl as String] = access
        query[kSecValueData as String] = key.withUnsafeBytes { Data($0) }

        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
            throw BiometricError.saveFailed
        }
        setDeclined(false, for: projectID)
    }

    /// Shows the Face ID prompt, then returns the stored project key.
    static func load(for projectID: UUID) async throws -> SymmetricKey {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                             localizedReason: "Open this project")

        var query = baseQuery(projectID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecUseAuthenticationContext as String] = context

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            // e.g. a fingerprint was added / Face ID re-enrolled: the item is invalidated.
            remove(for: projectID)
            throw BiometricError.keyUnavailable
        }
        return SymmetricKey(data: data)
    }

    static func remove(for projectID: UUID) {
        SecItemDelete(baseQuery(projectID) as CFDictionary)
    }

    /// Remove the stored key and the "Not Now" flag (project deleted).
    static func forget(_ projectID: UUID) {
        remove(for: projectID)
        UserDefaults.standard.removeObject(forKey: declinedKey(projectID))
    }

    /// Remove every stored project key (profile erased).
    static func removeAll() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }
}
