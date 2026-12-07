//
//  SignUpFlowView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import SwiftUI

struct SignUpFlowView: View {
    @Environment(AppSession.self) private var session

    private enum Step: Int { case intro, name, mobile, password, key }

    @State private var step: Step = .intro
    @State private var name = ""
    @State private var mobile = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var keyText = ""
    @State private var confirmKey = ""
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
                        .background(.white)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(24)
            .foregroundStyle(.white)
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
                .foregroundStyle(.white.opacity(0.5))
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
                    .foregroundStyle(.white.opacity(0.6))
                VStack(alignment: .leading, spacing: 10) {
                    Label("Enter your name", systemImage: "1.circle")
                    Label("Enter your mobile number (your UserID)", systemImage: "2.circle")
                    Label("Set a password", systemImage: "3.circle")
                    Label("Set your encryption key", systemImage: "4.circle")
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

        case .key:
            question("Set your encryption key",
                     subtitle: "All your data is encrypted with this key, and decrypted with it after you log in. You will enter it at every login.") {
                SecureField("Encryption key", text: $keyText).fieldStyle()
                SecureField("Confirm key", text: $confirmKey).fieldStyle()
                Label("This key is never stored. If you forget it, your data can't be recovered by anyone.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func question<Fields: View>(_ title: String, subtitle: String,
                                        @ViewBuilder fields: () -> Fields) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.6))
            fields()
        }
    }

    private var buttonTitle: String {
        switch step {
        case .intro: return "Get Started"
        case .key:   return "Create Profile"
        default:     return "Next"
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
            step = .key

        case .key:
            guard keyText.count >= 6 else {
                errorMessage = "Key must be at least 6 characters."; return
            }
            guard keyText == confirmKey else {
                errorMessage = "Keys don't match."; return
            }
            guard keyText != password else {
                errorMessage = "Key should be different from your password."; return
            }
            do {
                try session.signUp(name: name.trimmingCharacters(in: .whitespaces),
                                   mobile: mobile, password: password, keyText: keyText)
            } catch {
                errorMessage = "Couldn't create profile. Please try again."
            }
        }
    }
}

extension View {
    func fieldStyle() -> some View {
        self
            .padding()
            .background(.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
    }
}
