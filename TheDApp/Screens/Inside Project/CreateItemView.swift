//
//  CreateItemView.swift
//  TheDApp
//
//  One creation flow for Status, To Do, Note and Reminders:
//  title -> description -> symbol -> Add.
//

import SwiftUI

struct CreateItemView: View {
    let kind: ItemKind
    let data: ProjectDataStore
    var onAdded: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private enum Step: Int { case title, details, symbol }

    @State private var step: Step = .title
    @State private var title = ""
    @State private var details = ""
    @State private var symbol = SymbolPicker.options[0]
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
                Text(step == .symbol ? "Add" : "Next")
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
                Image(systemName: step == .title ? "xmark" : "chevron.left")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Text("\(kind.title) · Step \(step.rawValue + 1) of 3")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .title:
            question(kind.createTitleQuestion, subtitle: "Choose a short, clear title.") {
                TextField(kind.titleField, text: $title).itemInputStyle()
            }

        case .details:
            question("Add a description", subtitle: "A few words about it. It is shown in your \(kind.title) list.") {
                TextField("Description", text: $details, axis: .vertical)
                    .lineLimit(3...6)
                    .itemInputStyle()
            }

        case .symbol:
            question("Choose a symbol", subtitle: "It helps you spot this \(kind.singular) quickly.") {
                SymbolPicker(selection: $symbol)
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
        case .title:
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please enter a title."; return
            }
            step = .details

        case .details:
            guard !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please add a short description."; return
            }
            step = .symbol

        case .symbol:
            do {
                try data.add(kind: kind,
                             title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                             details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                             symbol: symbol)
                onAdded()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

extension View {
    /// Same look as CreateProjectView's private inputStyle (named differently to avoid a clash).
    func itemInputStyle() -> some View {
        self
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .autocorrectionDisabled()
    }
}
