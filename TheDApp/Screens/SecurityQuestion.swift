//
//  SecurityQuestion.swift
//  TheDApp
//
//  The security question (set at sign-up or in Edit Profile) and the "Forgot password" screen.
//  The question is kept as text. The answer is kept only as a salted one-way hash, like the password.
//

import SwiftUI

enum SecurityQuestions {
    static let presets = [
        "What was the name of your first school?",
        "What is your mother's maiden name?",
        "What was your first pet's name?",
        "In which city were you born?",
        "What was your favourite childhood game?",
        "What was the model of your first phone?"
    ]
}

/// Pick a question (or write your own) and type the answer.
struct SecurityQuestionFields: View {
    @Binding var question: String
    @Binding var answer: String
    /// True on the dark/light sign-up screens, false inside a Form.
    var styled = true

    @State private var custom: Bool

    init(question: Binding<String>, answer: Binding<String>, styled: Bool = true) {
        _question = question
        _answer = answer
        self.styled = styled
        _custom = State(initialValue: !question.wrappedValue.isEmpty && !SecurityQuestions.presets.contains(question.wrappedValue))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if custom {
                field(TextField("Write your own question", text: $question))
                Button("Choose from the list instead") {
                    custom = false
                    question = ""
                }
                .font(.footnote)
            } else {
                Menu {
                    ForEach(SecurityQuestions.presets, id: \.self) { q in
                        Button(q) { question = q }
                    }
                    Divider()
                    Button("Write my own question", systemImage: "pencil") {
                        custom = true
                        question = ""
                    }
                } label: {
                    HStack {
                        Text(question.isEmpty ? "Choose a question" : question)
                            .foregroundStyle(question.isEmpty ? .secondary : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .modifier(FieldBox(styled: styled))
                }
            }
            field(TextField("Your answer", text: $answer))
            Text("Capital letters and extra spaces don't matter. Only a scrambled (hashed) form of your answer is saved, so it can't be read back.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func field(_ input: TextField<Text>) -> some View {
        input
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .modifier(FieldBox(styled: styled))
    }
}

private struct FieldBox: ViewModifier {
    let styled: Bool
    func body(content: Content) -> some View {
        if styled {
            content
                .padding()
                .background(Color.primary.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            content
        }
    }
}

// MARK: - Forgot password

struct ForgotPasswordView: View {
    /// Called after the password was changed.
    let onDone: () -> Void

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    private enum Step { case answer, newPassword }

    @State private var step: Step = .answer
    @State private var answer = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.title3.weight(.semibold))
                    }
                    .accessibilityLabel("Close")
                    Spacer()
                }

                if let question = session.securityQuestion {
                    switch step {
                    case .answer:   answerStep(question)
                    case .newPassword: passwordStep
                    }
                } else {
                    noQuestion
                }

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }

                Spacer()

                if session.securityQuestion != nil {
                    Button(action: next) {
                        Text(step == .answer ? "Continue" : "Reset Password")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.primary)
                            .foregroundStyle(Color(.systemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(24)
            .foregroundStyle(.primary)
        }
    }

    private func answerStep(_ question: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer().frame(height: 24)
            Text("Forgot password")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Answer your security question to set a new password.")
                .foregroundStyle(.secondary)
            Text(question)
                .font(.headline)
                .padding(.top, 8)
            TextField("Your answer", text: $answer)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .fieldStyle()
        }
    }

    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer().frame(height: 24)
            Text("Set a new password")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("At least 6 characters.")
                .foregroundStyle(.secondary)
            SecureField("New password", text: $newPassword).fieldStyle()
            SecureField("Confirm new password", text: $confirmPassword).fieldStyle()
        }
    }

    private var noQuestion: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer().frame(height: 24)
            Text("No security question")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("This profile was created before security questions were added, so the password can't be reset here.")
                .foregroundStyle(.secondary)
            Text("If you can still log in, open Edit Profile and add a security question for next time. Otherwise the only way in is to create a new profile, which erases everything.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func next() {
        errorMessage = nil
        switch step {
        case .answer:
            guard !answer.trimmingCharacters(in: .whitespaces).isEmpty else {
                errorMessage = "Please type your answer."; return
            }
            do {
                try session.checkAnswer(answer)
                Haptics.right()
                step = .newPassword
            } catch {
                Haptics.wrong()
                errorMessage = error.localizedDescription
            }

        case .newPassword:
            guard newPassword.count >= 6 else {
                errorMessage = "Password must be at least 6 characters."; return
            }
            guard newPassword == confirmPassword else {
                errorMessage = "Passwords don't match."; return
            }
            do {
                try session.resetPassword(answer: answer, newPassword: newPassword)
                Haptics.right()
                dismiss()
                onDone()
            } catch {
                Haptics.wrong()
                errorMessage = error.localizedDescription
                step = .answer
            }
        }
    }
}
