//
//  ToDoListScreen.swift
//  TheDApp
//
//  Opens when a To Do is tapped: shows its day lists. The + button adds a list
//  stamped with the current day, date and time.
//

import SwiftUI

struct ToDoListScreen: View {
    let todoItem: ProjectItem
    let todo: ToDoDataStore

    @Environment(\.dismiss) private var dismiss

    @State private var openedList: DayList?
    @State private var listToDelete: DayList?
    @State private var showDeleteAlert = false
    @State private var errorText: String?

    private var lists: [DayList] { todo.lists(for: todoItem.id) }

    var body: some View {
        VStack(spacing: 0) {
            header

            if lists.isEmpty {
                emptyState
            } else {
                listScroll
            }
        }
        .fullScreenCover(item: $openedList) { list in
            TaskScreen(list: list, todo: todo)
        }
        .alert("Delete this list?", isPresented: $showDeleteAlert, presenting: listToDelete) { list in
            Button("Delete", role: .destructive) { todo.deleteList(list) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The list and all of its tasks will be permanently deleted. This can't be undone.")
        }
        .alert("Couldn't add list", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text(todoItem.content.title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            Button(action: addList) {
                Image(systemName: "plus").fontWeight(.semibold)
            }
            .accessibilityLabel("Add list")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checklist")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("No lists yet")
                .font(.title3.weight(.semibold))
            Text("Tap + to add a list for today. It is stamped with the current day, date and time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var listScroll: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(lists) { list in
                    let progress = todo.progress(of: list)
                    DayListCard(list: list, done: progress.done, total: progress.total) {
                        listToDelete = list
                        showDeleteAlert = true
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { openedList = list }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding()
        }
    }

    // MARK: - Actions

    private func addList() {
        do {
            try todo.addList(todoID: todoItem.id)
            Haptics.adding()
        } catch {
            Haptics.wrong()
            errorText = error.localizedDescription
        }
    }
}

private struct DayListCard: View {
    let list: DayList
    let done: Int
    let total: Int
    let onDelete: () -> Void

    private var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.createdAt.formatted(.dateTime.weekday(.wide)))
                        .font(.headline)
                    Text(list.createdAt.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .padding(.top, -12)
                .padding(.trailing, -12)
            }

            ProgressView(value: fraction)

            HStack {
                Text(total == 0 ? "No tasks yet" : "\(done) of \(total) done")
                Spacer()
                Text("\(Int((fraction * 100).rounded()))%")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
