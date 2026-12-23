//
//  EditProfileView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct EditProfileView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var editName = false
    @State private var editUserID = false
    @State private var editPassword = false
    @State private var editWelcome = false
    @State private var editSecurity = false

    @State private var name = ""
    @State private var userID = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var welcome = ""
    @State private var question = ""
    @State private var answer = ""

    @State private var passwordEntry = ""
    @State private var showPasswordAlert = false
    @State private var errorMessage: String?

    private var anySelected: Bool { editName || editUserID || editPassword || editWelcome || editSecurity }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select what you want to change") {
                    CheckRow(title: "Name", isOn: $editName)
                    if editName {
                        TextField("Full name", text: $name)
                            .textContentType(.name)
                    }

                    CheckRow(title: "UserID", isOn: $editUserID)
                    if editUserID {
                        TextField("New 10-digit mobile number", text: $userID)
                            .keyboardType(.numberPad)
                            .onChange(of: userID) { _, new in
                                userID = String(new.filter(\.isNumber).prefix(10))
                            }
                    }

                    CheckRow(title: "Password", isOn: $editPassword)
                    if editPassword {
                        SecureField("New password", text: $newPassword)
                        SecureField("Confirm new password", text: $confirmPassword)
                    }

                    CheckRow(title: "WC Message", isOn: $editWelcome)
                    if editWelcome {
                        TextField("Welcome message", text: $welcome)
                    }

                    CheckRow(title: "Security question", isOn: $editSecurity)
                    if editSecurity {
                        SecurityQuestionFields(question: $question, answer: $answer, styled: false)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .animation(.default, value: [editName, editUserID, editPassword, editWelcome, editSecurity])
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!anySelected)
                }
            }
            .alert("Enter Password", isPresented: $showPasswordAlert) {
                SecureField("Password", text: $passwordEntry)
                Button("Confirm", action: apply)
                Button("Cancel", role: .cancel) { passwordEntry = "" }
            } message: {
                Text("Enter your password to save these changes.")
            }
            .onAppear {
                name = session.userName
                welcome = session.welcomeMessage
            }
        }
    }

    // MARK: - Actions

    private func save() {
        errorMessage = nil

        if editName, name.trimmingCharacters(in: .whitespaces).isEmpty {
            errorMessage = "Please enter your name."; return
        }
        if editUserID, userID.count != 10 {
            errorMessage = "Enter a valid 10-digit mobile number."; return
        }
        if editPassword {
            guard newPassword.count >= 6 else {
                errorMessage = "Password must be at least 6 characters."; return
            }
            guard newPassword == confirmPassword else {
                errorMessage = "Passwords don't match."; return
            }
        }
        if editWelcome, welcome.trimmingCharacters(in: .whitespaces).isEmpty {
            errorMessage = "Please enter a welcome message."; return
        }

        if editSecurity {
            guard question.trimmingCharacters(in: .whitespaces).count >= 8 else {
                errorMessage = "Choose or write a security question."; return
            }
            guard !answer.trimmingCharacters(in: .whitespaces).isEmpty else {
                errorMessage = "Please type your answer."; return
            }
        }

        passwordEntry = ""
        showPasswordAlert = true
    }

    private func apply() {
        var changes = ProfileChanges()
        if editName { changes.name = name.trimmingCharacters(in: .whitespaces) }
        if editUserID { changes.userID = userID }
        if editPassword { changes.password = newPassword }
        if editWelcome { changes.welcomeMessage = welcome.trimmingCharacters(in: .whitespaces) }
        if editSecurity {
            changes.securityQuestion = question
            changes.securityAnswer = answer
        }

        do {
            try session.updateProfile(changes, currentPassword: passwordEntry)
            Haptics.right()
            dismiss()
        } catch {
            Haptics.wrong()
            errorMessage = error.localizedDescription
        }
        passwordEntry = ""
    }
}

struct CheckRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                Text(title).foregroundStyle(.primary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
