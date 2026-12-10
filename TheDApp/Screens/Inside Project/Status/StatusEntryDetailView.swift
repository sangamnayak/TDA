//
//  StatusEntryDetailView.swift
//  TheDApp
//
//  Opens when a status item is tapped: title, description, points,
//  and the day, date and time it was created and checked.
//

import SwiftUI

struct StatusEntryDetailView: View {
    let entry: StatusEntry

    @Environment(\.dismiss) private var dismiss

    private func stamp(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().hour().minute())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(entry.title)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .textSelection(.enabled)

                    statusChip

                    card("Description") {
                        Text(entry.details)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }

                    if !entry.points.isEmpty {
                        card("Points") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(entry.points.enumerated()), id: \.offset) { _, point in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("•")
                                        Text(point).textSelection(.enabled)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Created")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(stamp(entry.createdAt))
                            .font(.subheadline)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Checked")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(entry.checkedAt.map(stamp) ?? "Not checked yet")
                            .font(.subheadline)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Item Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var statusChip: some View {
        let checked = entry.checkedAt != nil
        return HStack(spacing: 6) {
            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(checked ? Color.green : Color.secondary)
            Text(checked ? "Checked" : "Not checked")
                .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}
