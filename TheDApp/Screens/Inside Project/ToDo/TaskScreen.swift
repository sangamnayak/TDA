//
//  TaskScreen.swift
//  TheDApp
//
//  Tasks of one day list. Header: back, day/date/time, sort, +.
//  Bottom tabs: All, Pending, Done, Pre.
//

import SwiftUI

struct TaskScreen: View {
    let list: DayList
    let todo: ToDoDataStore

    @Environment(\.dismiss) private var dismiss

    @State private var tab: TaskTab = .all
    @State private var sort: TaskSort = .date
    @State private var showCreate = false
    @State private var taskToEdit: TaskItem?
    @State private var taskToView: TaskItem?
    @State private var taskToDelete: TaskItem?
    @State private var showDeleteAlert = false

    private var visibleTasks: [TaskItem] {
        let all = todo.tasks(in: list)

        let filtered: [TaskItem]
        switch tab {
        case .all:     filtered = all
        case .pending: filtered = all.filter { !$0.isDone }
        case .done:    filtered = all.filter(\.isDone)
        case .pre:     filtered = all.filter(\.isPre)
        }

        switch sort {
        case .date:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .priority:
            return filtered.sorted {
                if $0.priority != $1.priority { return $0.priority.rawValue < $1.priority.rawValue }
                return $0.createdAt > $1.createdAt
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if visibleTasks.isEmpty {
                emptyState
            } else {
                taskScroll
            }

            tabBar
        }
        .sheet(isPresented: $showCreate) { CreateTaskView(list: list, todo: todo) }
        .sheet(item: $taskToEdit) { task in EditTaskView(todo: todo, task: task) }
        .sheet(item: $taskToView) { task in TaskDetailView(task: task) }
        .alert("Delete this task?", isPresented: $showDeleteAlert, presenting: taskToDelete) { task in
            Button("Delete", role: .destructive) { todo.deleteTask(task) }
            Button("Cancel", role: .cancel) {}
        } message: { task in
            Text("“\(task.title)” will be permanently deleted. This can't be undone.")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text(list.createdAt.formatted(
                .dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute()))
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer()

            Menu {
                Picker("Sort by", selection: $sort) {
                    ForEach(TaskSort.allCases) { option in
                        Label(option.title, systemImage: option.icon).tag(option)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .accessibilityLabel("Sort")

            Button { showCreate = true } label: {
                Image(systemName: "plus").fontWeight(.semibold)
            }
            .accessibilityLabel("Add task")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var tabBar: some View {
        HStack {
            ForEach(TaskTab.allCases) { item in
                Button {
                    if tab != item { Haptics.selection() }
                    tab = item
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.icon).font(.title3)
                        Text(item.title).font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tab == item ? Color.accentColor : Color.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: tab.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(tab.emptyMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var taskScroll: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(visibleTasks) { task in
                    TaskCard(
                        task: task,
                        onToggle: {
                            // Checking feels like a small celebration, unchecking like a letdown.
                            if task.isDone { Haptics.unchecked() } else { Haptics.completed() }
                            todo.setDone(task, done: !task.isDone)
                        },
                        onEdit: { taskToEdit = task },
                        onDelete: {
                            taskToDelete = task
                            showDeleteAlert = true
                        }
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { taskToView = task }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding()
        }
    }
}

private struct TaskCard: View {
    let task: TaskItem
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Priority, top left
            Circle()
                .fill(task.priority.color)
                .frame(width: 14, height: 14)
                .padding(.top, 4)
                .accessibilityLabel("Priority: \(task.priority.title)")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.headline)
                    .strikethrough(task.isDone)
                Text(task.details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                if task.isPre {
                    Label("Carried over", systemImage: "clock.arrow.circlepath")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            VStack(spacing: 6) {
                Menu {
                    Button("Edit", systemImage: "pencil", action: onEdit)
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 30)
                        .contentShape(Rectangle())
                }

                Button(action: onToggle) {
                    Image(systemName: task.isDone ? "checkmark.square.fill" : "square")
                        .font(.title2)
                        .foregroundStyle(task.isDone ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(task.isDone ? "Mark as not done" : "Mark as done")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .opacity(task.isDone ? 0.7 : 1)
    }
}
