//
//  CreateProjectView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct CreateProjectView: View {
    let store: ProjectStore
    @Environment(\.dismiss) private var dismiss

    private enum Step: Int { case name, details, symbol, key }

    @State private var step: Step = .name
    @State private var name = ""
    @State private var details = ""
    @State private var symbol = SymbolPicker.options[0]
    @State private var keyText = ""
    @State private var confirmKey = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header

            content

            Spacer()

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button(action: next) {
                Text(step == .key ? "Create" : "Next")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            Button {
                errorMessage = nil
                if let previous = Step(rawValue: step.rawValue - 1) {
                    step = previous
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: step == .name ? "xmark" : "chevron.left")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Text("Step \(step.rawValue + 1) of 4")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .name:
            question("Name your project", subtitle: "Choose a short, clear name.") {
                TextField("Project name", text: $name).inputStyle()
            }

        case .details:
            question("Add a description", subtitle: "A few words about this project. It is shown on your home screen.") {
                TextField("Description", text: $details, axis: .vertical)
                    .lineLimit(3...6)
                    .inputStyle()
            }

        case .symbol:
            question("Choose a symbol", subtitle: "It helps you spot this project quickly.") {
                SymbolPicker(selection: $symbol)
            }

        case .key:
            question("Set an encryption key",
                     subtitle: "This key protects the data of this project. You will need it to edit the project.") {
                SecureField("Encryption key", text: $keyText).inputStyle()
                SecureField("Confirm key", text: $confirmKey).inputStyle()
                Label("This key is never stored. If you forget it, this project's data can't be recovered by anyone.",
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
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            fields()
        }
    }

    // MARK: - Navigation & validation

    private func next() {
        errorMessage = nil

        switch step {
        case .name:
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please enter a project name."; return
            }
            step = .details

        case .details:
            guard !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please add a short description."; return
            }
            step = .symbol

        case .symbol:
            step = .key

        case .key:
            guard keyText.count >= 6 else {
                errorMessage = "Key must be at least 6 characters."; return
            }
            guard keyText == confirmKey else {
                errorMessage = "Keys don't match."; return
            }
            do {
                try store.add(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                              details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                              symbol: symbol, keyText: keyText)
                Haptics.adding()
                dismiss()
            } catch {
                Haptics.wrong()
                errorMessage = "Couldn't create the project. Please try again."
            }
        }
    }
}

private extension View {
    func inputStyle() -> some View {
        self
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .autocorrectionDisabled()
    }
}
