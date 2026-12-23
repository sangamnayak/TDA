import SwiftUI

enum AuthError: LocalizedError {
    case wrongCredentials, wrongPassword, noAccount
    case noSecurityQuestion, wrongAnswer(triesLeft: Int), locked(minutes: Int)

    var errorDescription: String? {
        switch self {
        case .wrongCredentials: return "UserID or password is incorrect."
        case .wrongPassword: return "Incorrect password. Changes were not saved."
        case .noAccount: return "No profile found on this device."
        case .noSecurityQuestion: return "No security question was set for this profile."
        case .wrongAnswer(let left): return "That answer is not correct. \(left) \(left == 1 ? "try" : "tries") left."
        case .locked(let minutes): return "Too many wrong answers. Try again in \(minutes) minute\(minutes == 1 ? "" : "s")."
        }
    }
}

/// Only the fields that are set (non-nil) get changed.
struct ProfileChanges {
    var name: String?
    var userID: String?
    var password: String?
    var welcomeMessage: String?
    var securityQuestion: String?
    var securityAnswer: String?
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

    func signUp(name: String, mobile: String, password: String, question: String, answer: String) {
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
        saveSecurity(question: question, answer: answer)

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
        if let question = changes.securityQuestion, let answer = changes.securityAnswer {
            saveSecurity(question: question, answer: answer)
        }
        if let message = changes.welcomeMessage { UserStore.welcomeMessage = message }

        userName = name
        welcomeMessage = UserStore.welcomeMessage
    }

    // MARK: Forgot password

    var securityQuestion: String? { UserStore.loadSecurity()?.question }

    /// Stores the question and the one-way hash of the answer (with its own random salt).
    private func saveSecurity(question: String, answer: String) {
        let salt = CryptoManager.randomSalt()
        let hash = CryptoManager.pbkdf2(CryptoManager.normalizedAnswer(answer), salt: salt)
        UserStore.saveSecurity(question: question.trimmingCharacters(in: .whitespacesAndNewlines), salt: salt, hash: hash)
    }

    /// Hashes the typed answer and compares it with the saved hash.
    /// After 5 wrong answers in a row, it is locked for 5 minutes.
    func checkAnswer(_ answer: String) throws {
        guard let saved = UserStore.loadSecurity() else { throw AuthError.noSecurityQuestion }

        let now = Date().timeIntervalSince1970
        if UserStore.resetLockUntil > now {
            throw AuthError.locked(minutes: Int(((UserStore.resetLockUntil - now) / 60).rounded(.up)))
        }

        let hash = CryptoManager.pbkdf2(CryptoManager.normalizedAnswer(answer), salt: saved.salt)
        guard hash == saved.hash else {
            UserStore.resetFailures += 1
            if UserStore.resetFailures >= 5 {
                UserStore.resetFailures = 0
                UserStore.resetLockUntil = now + 300
                throw AuthError.locked(minutes: 5)
            }
            throw AuthError.wrongAnswer(triesLeft: 5 - UserStore.resetFailures)
        }
        UserStore.resetFailures = 0
    }

    /// Sets a new password. The answer is checked again here, so the password cannot be changed without it.
    func resetPassword(answer: String, newPassword: String) throws {
        try checkAnswer(answer)
        guard let saved = UserStore.load() else { throw AuthError.noAccount }
        let pwSalt = CryptoManager.randomSalt()
        UserStore.save(name: saved.name, idSalt: saved.idSalt, idHash: saved.idHash,
                       pwSalt: pwSalt, pwHash: CryptoManager.pbkdf2(newPassword, salt: pwSalt))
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
