//
//  CreateItemView.swift
//  TheDApp
//
//  One creation flow for Status, To Do, Note and Reminders:
//  title -> description -> symbol -> Add. Reminders start with an extra "when" step.
//

import SwiftUI

struct CreateItemView: View {
    let kind: ItemKind
    let data: ProjectDataStore
    var onAdded: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private enum Step { case when, title, details, symbol }

    /// Reminders start by asking when; every other kind starts at the title.
    private var steps: [Step] {
        kind == .reminder ? [.when, .title, .details, .symbol] : [.title, .details, .symbol]
    }

    @State private var step: Step
    @State private var remindAt = CreateItemView.defaultReminderDate()
    @State private var title = ""
    @State private var details = ""
    @State private var symbol = SymbolPicker.options[0]
    @State private var errorMessage: String?

    init(kind: ItemKind, data: ProjectDataStore, onAdded: @escaping () -> Void = {}) {
        self.kind = kind
        self.data = data
        self.onAdded = onAdded
        _step = State(initialValue: kind == .reminder ? .when : .title)
    }

    /// One hour from now, on a whole minute.
    private static func defaultReminderDate() -> Date {
        let inAnHour = Date().addingTimeInterval(3600)
        let seconds = Calendar.current.component(.second, from: inAnHour)
        return inAnHour.addingTimeInterval(TimeInterval(-seconds))
    }

    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header

            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)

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
                if stepIndex > 0 {
                    step = steps[stepIndex - 1]
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: stepIndex == 0 ? "xmark" : "chevron.left")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Text("\(kind.title) · Step \(stepIndex + 1) of \(steps.count)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .when:
            question("When should we remind you?", subtitle: "Pick the date and time.") {
                DatePicker("Remind me at", selection: $remindAt, in: Date()...,
                           displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }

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
        case .when:
            guard remindAt > Date() else {
                errorMessage = "Please pick a time in the future."; return
            }
            step = .title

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
                             symbol: symbol,
                             remindAt: kind == .reminder ? remindAt : nil)
                Haptics.adding()
                onAdded()
                dismiss()
            } catch {
                Haptics.wrong()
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
