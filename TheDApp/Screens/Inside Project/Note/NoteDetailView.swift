//
//  NoteDetailView.swift
//  TheDApp
//
//  Opens when a note is tapped: the complete title, description and details.
//

import SwiftUI

struct NoteDetailView: View {
    let item: ProjectItem

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.content.symbol)
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 48, height: 48)
                            .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

                        Text(item.content.title)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .textSelection(.enabled)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Description")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.content.details)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Created")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(item.content.createdAt.formatted(
                            .dateTime.weekday(.wide).day().month(.wide).year().hour().minute()))
                            .font(.subheadline)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
