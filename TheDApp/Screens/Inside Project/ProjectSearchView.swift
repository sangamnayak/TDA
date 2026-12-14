//
//  ProjectSearchView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 14/12/26.
//


//
//  ProjectSearchView.swift
//  TheDApp
//
//  Searches the whole project: statuses, to-do lists, notes and reminders, plus the tasks
//  inside every to-do and the items inside every status. All data is already decrypted in
//  memory by the project's stores, so nothing new is stored or shared.
//

import SwiftUI

struct ProjectSearchView: View {
    let data: ProjectDataStore
    let todo: ToDoDataStore
    let status: StatusDataStore
    /// Opens the item the same way tapping its card does.
    let onOpen: (ProjectItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    // MARK: Results

    private enum HitGroup: Int, CaseIterable {
        case status, todo, note, reminder, task, entry

        var title: String {
            switch self {
            case .status:   return "Statuses"
            case .todo:     return "To Do lists"
            case .note:     return "Notes"
            case .reminder: return "Reminders"
            case .task:     return "Tasks"
            case .entry:    return "Status items"
            }
        }
    }

    private struct Hit: Identifiable {
        let id: String
        let group: HitGroup
        let icon: String
        let title: String
        let snippet: String
        let context: String
        let target: ProjectItem      // what opens when the result is tapped
    }

    private var words: [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Every word must appear somewhere in the fields (ignores case and accents).
    private func matches(_ fields: [String]) -> Bool {
        let hay = fields.joined(separator: "\n")
        return words.allSatisfy { hay.localizedStandardContains($0) }
    }

    /// The first line that contains a search word, else the first non-empty line.
    private func snippet(from lines: [String]) -> String {
        let filled = lines.filter { !$0.isEmpty }
        return filled.first { line in words.contains { line.localizedStandardContains($0) } }
            ?? filled.first ?? ""
    }

    private var hits: [Hit] {
        guard !words.isEmpty else { return [] }
        var result: [Hit] = []

        for item in data.items where matches([item.content.title, item.content.details]) {
            let group: HitGroup
            switch item.kind {
            case .status:   group = .status
            case .todo:     group = .todo
            case .note:     group = .note
            case .reminder: group = .reminder
            }
            result.append(Hit(
                id: "i\(item.id)", group: group, icon: item.content.symbol,
                title: item.content.title,
                snippet: snippet(from: [item.content.details]),
                context: item.kind == .reminder ? item.reminderDate.reminderLabel : "",
                target: item))
        }

        for task in todo.tasks where matches([task.title, task.details]) {
            guard let list = todo.lists.first(where: { $0.id == task.dayListID }),
                  let parent = data.items.first(where: { $0.id == list.todoID }) else { continue }
            let day = list.createdAt.formatted(date: .abbreviated, time: .omitted)
            result.append(Hit(
                id: "t\(task.id)", group: .task,
                icon: task.isDone ? "checkmark.circle.fill" : "circle",
                title: task.title, snippet: snippet(from: [task.details]),
                context: "\(parent.content.title) · \(day)", target: parent))
        }

        for entry in status.entries where matches([entry.title, entry.details] + entry.points) {
            guard let parent = data.items.first(where: { $0.id == entry.statusID }) else { continue }
            result.append(Hit(
                id: "e\(entry.id)", group: .entry, icon: "flag",
                title: entry.title,
                snippet: snippet(from: entry.points + [entry.details]),
                context: parent.content.title, target: parent))
        }
        return result
    }

    // MARK: View

    var body: some View {
        NavigationStack {
            let found = hits
            Group {
                if words.isEmpty {
                    placeholder("magnifyingglass", "Search this project",
                                "Looks through statuses, to-do lists and their tasks, notes and reminders.")
                } else if found.isEmpty {
                    placeholder("questionmark.circle", "No results",
                                "Nothing matches “\(query.trimmingCharacters(in: .whitespaces))”.")
                } else {
                    List {
                        ForEach(HitGroup.allCases, id: \.self) { group in
                            let rows = found.filter { $0.group == group }
                            if !rows.isEmpty {
                                Section("\(group.title) (\(rows.count))") {
                                    ForEach(rows) { hit in
                                        Button { open(hit) } label: { row(hit) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search the whole project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func row(_ hit: Hit) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: hit.icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).font(.headline)
                if !hit.snippet.isEmpty {
                    Text(hit.snippet)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if !hit.context.isEmpty {
                    Text(hit.context)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func placeholder(_ icon: String, _ title: String, _ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func open(_ hit: Hit) {
        Haptics.selection()
        onOpen(hit.target)
    }
}