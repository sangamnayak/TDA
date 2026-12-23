import SwiftUI

struct LoginView: View {
    @Environment(AppSession.self) private var session

    @State private var userID = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var showNewProfileAlert = false
    @State private var showForgot = false
    @State private var showResetDone = false

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Spacer().frame(height: 60)
                Text("Welcome back")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Enter your details to continue.")
                    .foregroundStyle(.secondary)

                TextField("UserID (mobile number)", text: $userID)
                    .keyboardType(.numberPad)
                    .fieldStyle()
                SecureField("Password", text: $password).fieldStyle()

                Button("Forgot password?") { showForgot = true }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }

                Spacer()

                Button(action: login) {
                    Text("Login")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.primary)
                        .foregroundStyle(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                Button("Create a new profile? Sign Up") { showNewProfileAlert = true }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(24)
            .foregroundStyle(.primary)
        }
        .sheet(isPresented: $showForgot) {
            ForgotPasswordView {
                password = ""
                errorMessage = nil
                // The sheet is closing: show the message once it is gone.
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    showResetDone = true
                }
            }
        }
        .alert("Password changed", isPresented: $showResetDone) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Log in with your new password.")
        }
        .alert("Create a new profile?", isPresented: $showNewProfileAlert) {
            Button("Continue", role: .destructive) { session.showSignUp() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your existing profile and all its data will be permanently erased once the new profile is created. This can't be undone.")
        }
    }

    private func login() {
        errorMessage = nil
        do {
            try session.login(userID: userID, password: password)
            Haptics.right()
        } catch {
            Haptics.wrong()
            errorMessage = error.localizedDescription
        }
    }
}
