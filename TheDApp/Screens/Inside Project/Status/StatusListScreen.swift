//
//  StatusListScreen.swift
//  TheDApp
//
//  Opens when a Status is tapped. Header: back, status title, +.
//  Each item has a checkbox at the bottom right that records when it was checked.
//

import SwiftUI

struct StatusListScreen: View {
    let statusItem: ProjectItem
    let store: StatusDataStore

    @Environment(\.dismiss) private var dismiss

    @State private var showCreate = false
    @State private var entryToView: StatusEntry?
    @State private var entryToEdit: StatusEntry?
    @State private var entryToDelete: StatusEntry?
    @State private var showDeleteAlert = false

    private var entries: [StatusEntry] { store.entries(for: statusItem.id) }

    var body: some View {
        VStack(spacing: 0) {
            header

            if entries.isEmpty {
                emptyState
            } else {
                entryScroll
            }
        }
        .sheet(isPresented: $showCreate) {
            CreateStatusEntryView(statusItem: statusItem, store: store)
        }
        .sheet(item: $entryToView) { entry in
            StatusEntryDetailView(entry: entry)
        }
        .sheet(item: $entryToEdit) { entry in
            EditStatusEntryView(store: store, entry: entry)
        }
        .alert("Delete this item?", isPresented: $showDeleteAlert, presenting: entryToDelete) { entry in
            Button("Delete", role: .destructive) { store.deleteEntry(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("“\(entry.title)” will be permanently deleted. This can't be undone.")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text(statusItem.content.title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            Button { showCreate = true } label: {
                Image(systemName: "plus").fontWeight(.semibold)
            }
            .accessibilityLabel("Add item")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "flag")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("No items yet")
                .font(.title3.weight(.semibold))
            Text("Tap + to add an item with a title, a description and some points.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var entryScroll: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(entries) { entry in
                    StatusEntryCard(
                        entry: entry,
                        onToggle: {
                            // Checking feels like a small celebration, unchecking like a letdown.
                            if entry.checkedAt == nil { Haptics.completed() } else { Haptics.unchecked() }
                            store.setChecked(entry, checked: entry.checkedAt == nil)
                        },
                        onEdit: { entryToEdit = entry },
                        onDelete: {
                            entryToDelete = entry
                            showDeleteAlert = true
                        }
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { entryToView = entry }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding()
        }
    }
}

private struct StatusEntryCard: View {
    let entry: StatusEntry
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var isChecked: Bool { entry.checkedAt != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(entry.title)
                .font(.headline)
                .padding(.trailing, 36)      // room for the ⋯ menu

            Text(entry.details)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)

            if !entry.points.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(entry.points.prefix(3).enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                            Text(point).lineLimit(1)
                        }
                    }
                    if entry.points.count > 3 {
                        Text("+\(entry.points.count - 3) more")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.createdAt.formatted(
                        .dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute()))
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if let checkedAt = entry.checkedAt {
                        Text(checkedAt.formatted(
                            .dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute()))
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }

                Spacer()

                Button(action: onToggle) {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.title2)
                        .foregroundStyle(isChecked ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChecked ? "Mark as not checked" : "Mark as checked")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .topTrailing) {
            Menu {
                Button("Edit", systemImage: "pencil", action: onEdit)
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
        }
    }
}
