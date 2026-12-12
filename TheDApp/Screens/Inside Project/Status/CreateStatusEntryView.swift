//
//  CreateStatusEntryView.swift
//  TheDApp
//
//  Status item creation: title -> description -> points -> Add.
//

import SwiftUI

struct CreateStatusEntryView: View {
    let statusItem: ProjectItem
    let store: StatusDataStore

    @Environment(\.dismiss) private var dismiss

    private enum Step: Int { case title, details, points }

    @State private var step: Step = .title
    @State private var title = ""
    @State private var details = ""
    @State private var points: [String] = []
    @State private var pointDraft = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header

            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button(action: next) {
                Text(step == .points ? "Add" : "Next")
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
            Text("Status item · Step \(step.rawValue + 1) of 3")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .title:
            question("Item title", subtitle: "Choose a short, clear title.") {
                TextField("Title", text: $title).itemInputStyle()
            }

        case .details:
            question("Add a description", subtitle: "A few words about this item.") {
                TextField("Description", text: $details, axis: .vertical)
                    .lineLimit(3...6)
                    .itemInputStyle()
            }

        case .points:
            question("Add points", subtitle: "Optional. Add as many points as you like, in any order.") {
                StatusPointsEditor(points: $points, draft: $pointDraft)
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

    // MARK: - Actions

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
            step = .points

        case .points:
            // Anything typed but not yet added with + is included.
            appendPoint(&pointDraft, to: &points)
            do {
                try store.addEntry(statusID: statusItem.id,
                                   title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                   details: details.trimmingCharacters(in: .whitespacesAndNewlines),
                                   points: points)
                Haptics.adding()
                dismiss()
            } catch {
                Haptics.wrong()
                errorMessage = error.localizedDescription
            }
        }
    }
}
