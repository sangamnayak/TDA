import SwiftUI

enum AuthError: LocalizedError {
    case wrongCredentials, noAccount

    var errorDescription: String? {
        switch self {
        case .wrongCredentials: return "UserID or password is incorrect."
        case .noAccount: return "No profile found on this device."
        }
    }
}

@Observable
final class AppSession {
    enum Stage { case signUp, login, home }

    var stage: Stage
    var userName = ""

    init() {
        stage = UserStore.hasAccount ? .login : .signUp
    }

    func signUp(name: String, mobile: String, password: String) {
        // Any previous profile and data is erased before the new one is saved.
        UserStore.eraseAll()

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
        stage = .home
    }

    func login(userID: String, password: String) throws {
        guard let saved = UserStore.load() else { throw AuthError.noAccount }

        guard CryptoManager.pbkdf2(userID, salt: saved.idSalt) == saved.idHash,
              CryptoManager.pbkdf2(password, salt: saved.pwSalt) == saved.pwHash
        else { throw AuthError.wrongCredentials }

        userName = saved.name
        stage = .home
    }

    func showLogin() { stage = .login }
    func showSignUp() { stage = .signUp }

    func logout() {
        userName = ""
        stage = .login
    }
}
