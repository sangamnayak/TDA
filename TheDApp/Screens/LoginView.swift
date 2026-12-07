//
//  LoginView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import SwiftUI

struct LoginView: View {
    @Environment(AppSession.self) private var session

    @State private var userID = ""
    @State private var password = ""
    @State private var keyText = ""
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Spacer().frame(height: 60)
                Text("Welcome back")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Enter your details to unlock your data.")
                    .foregroundStyle(.white.opacity(0.6))

                TextField("UserID (mobile number)", text: $userID)
                    .keyboardType(.numberPad)
                    .fieldStyle()
                SecureField("Password", text: $password).fieldStyle()
                SecureField("Encryption key", text: $keyText).fieldStyle()

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }

                Spacer()

                Button(action: login) {
                    Text("Login")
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
    }

    private func login() {
        errorMessage = nil
        do {
            try session.login(userID: userID, password: password, keyText: keyText)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
