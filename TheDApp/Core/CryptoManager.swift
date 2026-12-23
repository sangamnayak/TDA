//
//  CryptoManager.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import Foundation
import CryptoKit
import CommonCrypto

enum CryptoManager {
    static func randomSalt(count: Int = 16) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    /// Slow, salted hash. Used for userID/password checks and for deriving the encryption key.
    static func pbkdf2(_ secret: String, salt: Data, iterations: UInt32 = 100_000) -> Data {
        var derived = [UInt8](repeating: 0, count: 32)
        let saltBytes = [UInt8](salt)
        _ = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            secret, secret.utf8.count,
            saltBytes, saltBytes.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
            iterations,
            &derived, derived.count
        )
        return Data(derived)
    }

    /// A security answer is compared without caring about capitals, accents or extra spaces:
    /// " Mumbai  " and "mumbai" are the same answer.
    static func normalizedAnswer(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return folded.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    static func symmetricKey(from secret: String, salt: Data) -> SymmetricKey {
        SymmetricKey(data: pbkdf2(secret, salt: salt))
    }

    static func encrypt(_ text: String, with key: SymmetricKey) throws -> Data {
        let sealed = try AES.GCM.seal(Data(text.utf8), using: key)
        return sealed.combined!
    }

    static func decrypt(_ data: Data, with key: SymmetricKey) throws -> String {
        let box = try AES.GCM.SealedBox(combined: data)
        let plain = try AES.GCM.open(box, using: key)
        return String(decoding: plain, as: UTF8.self)
    }
}
