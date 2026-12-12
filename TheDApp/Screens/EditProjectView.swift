//
//  EditProjectView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 08/12/26.
//

import SwiftUI

struct EditProjectView: View {
    let store: ProjectStore
    let project: Project

    @Environment(\.dismiss) private var dismiss

    @State private var editName = false
    @State private var editDetails = false
    @State private var editSymbol = false

    @State private var name: String
    @State private var details: String
    @State private var symbol: String

    @State private var keyEntry = ""
    @State private var showKeyAlert = false
    @State private var errorMessage: String?

    init(store: ProjectStore, project: Project) {
        self.store = store
        self.project = project
        _name = State(initialValue: project.name)
        _details = State(initialValue: project.details)
        _symbol = State(initialValue: project.symbol)
    }

    private var anySelected: Bool { editName || editDetails || editSymbol }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select what you want to change") {
                    CheckRow(title: "Name", isOn: $editName)
                    if editName {
                        TextField("Project name", text: $name)
                    }

                    CheckRow(title: "Description", isOn: $editDetails)
                    if editDetails {
                        TextField("Description", text: $details, axis: .vertical)
                            .lineLimit(3...6)
                    }

                    CheckRow(title: "Symbol", isOn: $editSymbol)
                    if editSymbol {
                        SymbolPicker(selection: $symbol)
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
            .animation(.default, value: [editName, editDetails, editSymbol])
            .navigationTitle("Edit Project")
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
            .alert("Enter Encryption Key", isPresented: $showKeyAlert) {
                SecureField("Encryption key", text: $keyEntry)
                Button("Confirm", action: apply)
                Button("Cancel", role: .cancel) { keyEntry = "" }
            } message: {
                Text("Enter this project's encryption key to save your changes.")
            }
        }
    }

    // MARK: - Actions

    private func save() {
        errorMessage = nil

        if editName, name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please enter a project name."; return
        }
        if editDetails, details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please add a short description."; return
        }

        keyEntry = ""
        showKeyAlert = true
    }

    private func apply() {
        do {
            try store.update(
                project,
                name: editName ? name.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                details: editDetails ? details.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                symbol: editSymbol ? symbol : nil,
                keyText: keyEntry
            )
            Haptics.right()
            dismiss()
        } catch {
            Haptics.wrong()
            errorMessage = error.localizedDescription
        }
        keyEntry = ""
    }
}
