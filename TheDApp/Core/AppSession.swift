import SwiftUI

enum AuthError: LocalizedError {
    case wrongCredentials, wrongPassword, noAccount

    var errorDescription: String? {
        switch self {
        case .wrongCredentials: return "UserID or password is incorrect."
        case .wrongPassword: return "Incorrect password. Changes were not saved."
        case .noAccount: return "No profile found on this device."
        }
    }
}

/// Only the fields that are set (non-nil) get changed.
struct ProfileChanges {
    var name: String?
    var userID: String?
    var password: String?
    var welcomeMessage: String?
}

@Observable
final class AppSession {
    enum Stage { case signUp, login, home }

    var stage: Stage
    var userName = ""
    var welcomeMessage = UserStore.welcomeMessage

    init() {
        stage = UserStore.hasAccount ? .login : .signUp
    }

    func signUp(name: String, mobile: String, password: String) {
        // Any previous profile and data is erased before the new one is saved.
        UserStore.eraseAll()
        BiometricKeyStore.removeAll()
        
        let idSalt = CryptoManager.randomSalt()
        let pwSalt = CryptoManager.randomSalt()

        UserStore.save(
            name: name,
            idSalt: idSalt,
            idHash: CryptoManager.pbkdf2(mobile, salt: idSalt),
            pwSalt: pwSalt,
            pwHash: CryptoManager.pbkdf2(password, salt: pwSalt)
        )

        userName = name
        welcomeMessage = UserStore.welcomeMessage
        stage = .home
    }

    func login(userID: String, password: String) throws {
        guard let saved = UserStore.load() else { throw AuthError.noAccount }

        guard CryptoManager.pbkdf2(userID, salt: saved.idSalt) == saved.idHash,
              CryptoManager.pbkdf2(password, salt: saved.pwSalt) == saved.pwHash
        else { throw AuthError.wrongCredentials }

        userName = saved.name
        welcomeMessage = UserStore.welcomeMessage
        stage = .home
    }

    func updateProfile(_ changes: ProfileChanges, currentPassword: String) throws {
        guard let saved = UserStore.load() else { throw AuthError.noAccount }

        guard CryptoManager.pbkdf2(currentPassword, salt: saved.pwSalt) == saved.pwHash else {
            throw AuthError.wrongPassword
        }

        var name = saved.name
        var idSalt = saved.idSalt, idHash = saved.idHash
        var pwSalt = saved.pwSalt, pwHash = saved.pwHash

        if let newName = changes.name { name = newName }
        if let newID = changes.userID {
            idSalt = CryptoManager.randomSalt()
            idHash = CryptoManager.pbkdf2(newID, salt: idSalt)
        }
        if let newPassword = changes.password {
            pwSalt = CryptoManager.randomSalt()
            pwHash = CryptoManager.pbkdf2(newPassword, salt: pwSalt)
        }

        UserStore.save(name: name, idSalt: idSalt, idHash: idHash, pwSalt: pwSalt, pwHash: pwHash)
        if let message = changes.welcomeMessage { UserStore.welcomeMessage = message }

        userName = name
        welcomeMessage = UserStore.welcomeMessage
    }

    func showLogin() { stage = .login }
    func showSignUp() { stage = .signUp }

    func logout() {
        userName = ""
        stage = .login
    }
    
    func verifyPassword(_ password: String) -> Bool {
        guard let saved = UserStore.load() else { return false }
        return CryptoManager.pbkdf2(password, salt: saved.pwSalt) == saved.pwHash
    }
}
