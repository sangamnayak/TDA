//
//  EditItemView.swift
//  TheDApp
//
//  Edit flow for Status, To Do and Note. Same process as EditProjectView:
//  tick what to change, then confirm with the project's encryption key.
//

import SwiftUI

struct EditItemView: View {
    let data: ProjectDataStore
    let item: ProjectItem
    let verifyKey: (String) -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var editTitle = false
    @State private var editDetails = false
    @State private var editSymbol = false

    @State private var title: String
    @State private var details: String
    @State private var symbol: String

    @State private var keyEntry = ""
    @State private var showKeyAlert = false
    @State private var errorMessage: String?

    init(data: ProjectDataStore, item: ProjectItem, verifyKey: @escaping (String) -> Bool) {
        self.data = data
        self.item = item
        self.verifyKey = verifyKey
        _title = State(initialValue: item.content.title)
        _details = State(initialValue: item.content.details)
        _symbol = State(initialValue: item.content.symbol)
    }

    private var anySelected: Bool { editTitle || editDetails || editSymbol }

    var body: some View {
        NavigationStack {
            Form {
                Section("Select what you want to change") {
                    CheckRow(title: item.kind == .todo ? "List name" : "Title", isOn: $editTitle)
                    if editTitle {
                        TextField(item.kind.titleField, text: $title)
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
            .animation(.default, value: [editTitle, editDetails, editSymbol])
            .navigationTitle("Edit \(item.kind.title)")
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

        if editTitle, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please enter a title."; return
        }
        if editDetails, details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please add a short description."; return
        }

        keyEntry = ""
        showKeyAlert = true
    }

    private func apply() {
        guard verifyKey(keyEntry) else {
            Haptics.wrong()
            errorMessage = ProjectError.wrongKey.localizedDescription
            keyEntry = ""
            return
        }
        do {
            try data.update(
                item,
                title: editTitle ? title.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                details: editDetails ? details.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                symbol: editSymbol ? symbol : nil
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
