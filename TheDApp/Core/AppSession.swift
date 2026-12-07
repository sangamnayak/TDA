
import SwiftUI
import CryptoKit

enum AuthError: LocalizedError {
    case wrongCredentials, wrongKey, noAccount

    var errorDescription: String? {
        switch self {
        case .wrongCredentials: return "UserID or password is incorrect."
        case .wrongKey: return "The encryption key is incorrect."
        case .noAccount: return "No profile found on this device."
        }
    }
}

@Observable
final class AppSession {
    enum Stage { case signUp, login, home }

    var stage: Stage
    var userName = ""
    /// Lives only in memory. Use it to encrypt/decrypt all future data.
    private(set) var key: SymmetricKey?

    init() {
        stage = UserStore.hasAccount ? .login : .signUp
    }

    func signUp(name: String, mobile: String, password: String, keyText: String) throws {
        let idSalt = CryptoManager.randomSalt()
        let pwSalt = CryptoManager.randomSalt()
        let keySalt = CryptoManager.randomSalt()

        let symKey = CryptoManager.symmetricKey(from: keyText, salt: keySalt)
        let nameEnc = try CryptoManager.encrypt(name, with: symKey)

        UserStore.save(
            idSalt: idSalt,
            idHash: CryptoManager.pbkdf2(mobile, salt: idSalt),
            pwSalt: pwSalt,
            pwHash: CryptoManager.pbkdf2(password, salt: pwSalt),
            keySalt: keySalt,
            nameEnc: nameEnc
        )

        key = symKey
        userName = name
        stage = .home
    }

    func login(userID: String, password: String, keyText: String) throws {
        guard let saved = UserStore.load() else { throw AuthError.noAccount }

        guard CryptoManager.pbkdf2(userID, salt: saved.idSalt) == saved.idHash,
              CryptoManager.pbkdf2(password, salt: saved.pwSalt) == saved.pwHash
        else { throw AuthError.wrongCredentials }

        let symKey = CryptoManager.symmetricKey(from: keyText, salt: saved.keySalt)
        guard let name = try? CryptoManager.decrypt(saved.nameEnc, with: symKey) else {
            throw AuthError.wrongKey
        }

        key = symKey
        userName = name
        stage = .home
    }

    func logout() {
        key = nil
        userName = ""
        stage = .login
    }
}
