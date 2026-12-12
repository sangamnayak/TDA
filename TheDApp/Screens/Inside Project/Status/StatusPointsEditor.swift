//
//  StatusPointsEditor.swift
//  TheDApp
//
//  Created by Sangam Nayak on 12/12/26.
//


//
//  StatusPointsEditor.swift
//  TheDApp
//
//  The "add points" box shared by the create and edit screens:
//  a text field with a + button, and the list of points added so far.
//

import SwiftUI

/// Moves the trimmed draft into `points` and empties the draft. Returns false if there was nothing to add.
@discardableResult
func appendPoint(_ draft: inout String, to points: inout [String]) -> Bool {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return false }
    points.append(text)
    draft = ""
    return true
}

struct StatusPointsEditor: View {
    @Binding var points: [String]
    @Binding var draft: String

    @FocusState private var focused: Bool
    /// Changing this rebuilds the text field, which guarantees it comes back empty
    /// (the keyboard can otherwise keep showing text it was still composing).
    @State private var fieldID = 0

    private var canAdd: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TextField("Write a point", text: $draft)
                    .itemInputStyle()
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .id(fieldID)

                Button(action: add) {
                    Image(systemName: "plus.circle.fill").font(.title)
                }
                .buttonStyle(.borderless)
                .disabled(!canAdd)
                .accessibilityLabel("Add point")
            }

            ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                HStack(alignment: .top, spacing: 10) {
                    Text("•")
                    Text(point)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { points.remove(at: index) } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove point")
                }
            }
        }
    }

    private func add() {
        guard appendPoint(&draft, to: &points) else { return }

        // Start with a fresh, empty box and keep the keyboard open for the next point.
        fieldID += 1
        focused = false
        DispatchQueue.main.async { focused = true }
    }
}