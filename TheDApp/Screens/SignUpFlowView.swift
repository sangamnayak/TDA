import SwiftUI

struct SignUpFlowView: View {
    @Environment(AppSession.self) private var session

    private enum Step: Int { case intro, name, mobile, password, security }

    @State private var step: Step = .intro
    @State private var name = ""
    @State private var mobile = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var securityQuestion = ""
    @State private var securityAnswer = ""
    @State private var errorMessage: String?
    @State private var showIntroAlert = !UserStore.hasSeenIntro

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()

            VStack(alignment: .leading, spacing: 24) {
                if step != .intro { header }

                content

                Spacer()

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Button(action: next) {
                    Text(buttonTitle)
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.primary)
                        .foregroundStyle(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                if step == .intro && UserStore.hasAccount {
                    Button("Already have a profile? Login") { session.showLogin() }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
            .foregroundStyle(.primary)
        }
        .alert("Please read", isPresented: $showIntroAlert) {
            Button("I Understand") { UserStore.hasSeenIntro = true }
        } message: {
            Text("This app works completely offline. Everything you add is stored only on this device. If you uninstall the app, all your data is permanently deleted.")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            Button {
                errorMessage = nil
                step = Step(rawValue: step.rawValue - 1) ?? .intro
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Text("Step \(step.rawValue) of 4")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .intro:
            VStack(alignment: .leading, spacing: 16) {
                Spacer().frame(height: 60)
                Text("Let's create your profile")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Follow these 4 quick steps:")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Enter your name", systemImage: "1.circle")
                    Label("Enter your mobile number (your UserID)", systemImage: "2.circle")
                    Label("Set a password", systemImage: "3.circle")
                    Label("Choose a security question", systemImage: "4.circle")
                }
            }

        case .name:
            question("What's your name?", subtitle: "This will be shown on your home screen.") {
                TextField("Full name", text: $name)
                    .textContentType(.name)
                    .fieldStyle()
            }

        case .mobile:
            question("Your mobile number", subtitle: "This will be your UserID to log in.") {
                TextField("10-digit mobile number", text: $mobile)
                    .keyboardType(.numberPad)
                    .fieldStyle()
                    .onChange(of: mobile) { _, new in
                        mobile = String(new.filter(\.isNumber).prefix(10))
                    }
            }

        case .password:
            question("Set a password", subtitle: "At least 6 characters. You'll enter it every time you log in.") {
                SecureField("Password", text: $password).fieldStyle()
                SecureField("Confirm password", text: $confirmPassword).fieldStyle()
            }

        case .security:
            question("Security question", subtitle: "If you forget your password, answering this lets you set a new one.") {
                SecurityQuestionFields(question: $securityQuestion, answer: $securityAnswer)
            }
        }
    }

    private func question<Fields: View>(_ title: String, subtitle: String,
                                        @ViewBuilder fields: () -> Fields) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            fields()
        }
    }

    private var buttonTitle: String {
        switch step {
        case .intro:    return "Get Started"
        case .security: return "Create Profile"
        default:        return "Next"
        }
    }

    // MARK: - Navigation & validation

    private func next() {
        errorMessage = nil

        switch step {
        case .intro:
            step = .name

        case .name:
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
                errorMessage = "Please enter your name."; return
            }
            step = .mobile

        case .mobile:
            guard mobile.count == 10 else {
                errorMessage = "Enter a valid 10-digit mobile number."; return
            }
            step = .password

        case .password:
            guard password.count >= 6 else {
                errorMessage = "Password must be at least 6 characters."; return
            }
            guard password == confirmPassword else {
                errorMessage = "Passwords don't match."; return
            }
            step = .security

        case .security:
            guard securityQuestion.trimmingCharacters(in: .whitespaces).count >= 8 else {
                errorMessage = "Choose or write a security question."; return
            }
            guard !securityAnswer.trimmingCharacters(in: .whitespaces).isEmpty else {
                errorMessage = "Please type your answer."; return
            }
            session.signUp(name: name.trimmingCharacters(in: .whitespaces),
                           mobile: mobile, password: password,
                           question: securityQuestion, answer: securityAnswer)
        }
    }
}

extension View {
    func fieldStyle() -> some View {
        self
            .padding()
            .background(Color.primary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
    }
}
