//
//  EditStatusEntryView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 12/12/26.
//


//
//  EditStatusEntryView.swift
//  TheDApp
//
//  Tick what to change (title, description, points) and save.
//

import SwiftUI

struct EditStatusEntryView: View {
    let store: StatusDataStore
    let entry: StatusEntry

    @Environment(\.dismiss) private var dismiss

    @State private var editTitle = false
    @State private var editDetails = false
    @State private var editPoints = false

    @State private var title: String
    @State private var details: String
    @State private var points: [String]
    @State private var pointDraft = ""

    @State private var errorMessage: String?

    init(store: StatusDataStore, entry: StatusEntry) {
        self.store = store
        self.entry = entry
        _title = State(initialValue: entry.title)
        _details = State(initialValue: entry.details)
        _points = State(initialValue: entry.points)
    }

    private var anySelected: Bool { editTitle || editDetails || editPoints }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select what you want to change") {
                    CheckRow(title: "Title", isOn: $editTitle)
                    if editTitle {
                        TextField("Title", text: $title)
                    }

                    CheckRow(title: "Description", isOn: $editDetails)
                    if editDetails {
                        TextField("Description", text: $details, axis: .vertical)
                            .lineLimit(3...6)
                    }

                    CheckRow(title: "Points", isOn: $editPoints)
                    if editPoints {
                        StatusPointsEditor(points: $points, draft: $pointDraft)
                            .padding(.vertical, 4)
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
            .animation(.default, value: [editTitle, editDetails, editPoints])
            .navigationTitle("Edit Item")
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
        }
    }

    private func save() {
        errorMessage = nil

        if editTitle, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please enter a title."; return
        }
        if editDetails, details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please add a short description."; return
        }

        // Anything typed but not yet added with + is included.
        if editPoints { appendPoint(&pointDraft, to: &points) }

        do {
            try store.updateEntry(
                entry,
                title: editTitle ? title.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                details: editDetails ? details.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                points: editPoints ? points : nil
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}