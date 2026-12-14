//
//  ProjectScreen.swift
//  TheDApp
//

import SwiftUI

struct ProjectScreen: View {
    let project: Project
    let projectStore: ProjectStore

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var data: ProjectDataStore
    @State private var todo: ToDoDataStore
    @State private var statusStore: StatusDataStore
    @State private var openedTodo: ProjectItem?
    @State private var openedStatus: ProjectItem?        // NEW
    @State private var noteToView: ProjectItem?
    @State private var reminderToView: ProjectItem?
    @State private var widgetShareOn: Bool
    @State private var showWidgetAlert = false
    @State private var showWidgetSetupError = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: ItemKind = .status

    @State private var showSearch = false
    @State private var showClaude = false
    @State private var creatingKind: ItemKind?
    @State private var itemToEdit: ProjectItem?

    @State private var itemToDelete: ProjectItem?
    @State private var showDeleteAlert = false
    @State private var deletePassword = ""
    @State private var showWrongPassword = false

    init(unlocked: UnlockedProject, projectStore: ProjectStore) {
        self.project = unlocked.project
        self.projectStore = projectStore
        _data = State(initialValue: ProjectDataStore(projectID: unlocked.project.id, key: unlocked.key))
        _todo = State(initialValue: ToDoDataStore(projectID: unlocked.project.id, key: unlocked.key))
        _statusStore = State(initialValue: StatusDataStore(projectID: unlocked.project.id, key: unlocked.key))
        _widgetShareOn = State(initialValue: WidgetShare.isEnabled(for: unlocked.project.id))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
            tabBar
        }
        .sheet(isPresented: $showSearch) {
            ProjectSearchView(data: data, todo: todo, status: statusStore) { item in
                // Close the search first, then open the result once the sheet is gone.
                showSearch = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { openItem(item) }
            }
        }
        .sheet(item: $creatingKind) { kind in
            CreateItemView(kind: kind, data: data, onAdded: { tab = kind })
        }
        .sheet(item: $itemToEdit) { item in
            EditItemView(data: data, item: item) { keyText in
                projectStore.verifyKey(keyText, for: project)
            }
        }
        // To Do: open its lists
        .fullScreenCover(item: $openedTodo) { item in
            ToDoListScreen(todoItem: item, todo: todo)
        }
        // Status: open its items
        .fullScreenCover(item: $openedStatus) { item in
            StatusListScreen(statusItem: item, store: statusStore)
        }
        // Claude: document creation
        .fullScreenCover(isPresented: $showClaude) {
            DocumentCreationScreen(data: data, todo: todo, status: statusStore)
        }
        // Note: all details
        .sheet(item: $noteToView) { item in
            NoteDetailView(item: item)
        }
        // Reminder: all details
        .sheet(item: $reminderToView) { item in
            ReminderDetailView(item: item)
        }
        // Home-screen widget: asks first, shares nothing until the user allows it
        .alert("Show on home-screen widget?", isPresented: $showWidgetAlert) {
            Button("Allow") {
                guard WidgetShare.canShare() else {
                    showWidgetSetupError = true
                    return
                }
                widgetShareOn = true
                WidgetShare.setEnabled(true, for: project.id)
                syncWidget(force: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The title and time of your upcoming reminders in this project will be saved in a separate encrypted copy so the widget can show them. Descriptions are never shared. Anyone who can see your home screen may see them. You can turn this off any time and the copy is deleted.")
        }
        .alert("Widget isn't set up", isPresented: $showWidgetSetupError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nothing was shared. In Xcode, add App Groups (group.raxmice.in.TheDApp) and Keychain Sharing to both the app and the widget targets, then try again.")
        }
        .onChange(of: data.items) { _, _ in syncWidget() }
        // Unfinished tasks from earlier days move into today's list
        .onAppear {
            todo.rollOver()
            syncWidget()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in todo.rollOver() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { todo.rollOver() }
        }
        .alert("Delete", isPresented: $showDeleteAlert, presenting: itemToDelete) { item in
            SecureField("Password", text: $deletePassword)
            Button("Delete", role: .destructive) { confirmDelete(item) }
            Button("Cancel", role: .cancel) { deletePassword = "" }
        } message: { item in
            Text("Enter your password to permanently delete this \(item.kind.singular), “\(item.content.title)”. This can't be undone.")
        }
        .alert("Incorrect password", isPresented: $showWrongPassword) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nothing was deleted.")
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text(project.name)
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            Button { showClaude = true } label: {
                Image(systemName: "sparkles")
                    .fontWeight(.semibold)
            }
            .accessibilityLabel("Claude")
            
            Button { showSearch = true } label: {
                Image(systemName: "magnifyingglass")
                    .fontWeight(.semibold)
            }
            .accessibilityLabel("Search")

            Menu {
                ForEach(ItemKind.allCases) { kind in
                    Button(kind.title, systemImage: kind.icon) { creatingKind = kind }
                }
            } label: {
                Image(systemName: "plus")
                    .fontWeight(.semibold)
            }
            .accessibilityLabel("Add")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    /// An empty project shows every tab. Once it has any data, only the tabs that
    /// have at least one item stay; the + menu still adds to every type.
    private var visibleKinds: [ItemKind] {
        guard AppSettings.hideEmptyTabs, !data.items.isEmpty else { return ItemKind.allCases }
        return ItemKind.allCases.filter { kind in data.items.contains { $0.kind == kind } }
    }

    /// The selected tab, or the first visible one if the selected tab just ran out of items.
    private var currentTab: ItemKind {
        visibleKinds.contains(tab) ? tab : (visibleKinds.first ?? tab)
    }

    private var tabBar: some View {
        HStack {
            ForEach(visibleKinds) { kind in
                Button {
                    if currentTab != kind { Haptics.selection() }
                    tab = kind
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: kind.icon).font(.title3)
                        Text(kind.title).font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(currentTab == kind ? Color.accentColor : Color.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder
    private var content: some View {
        if data.items.isEmpty {
            overview
        } else {
            let list = data.items(of: currentTab)
            if list.isEmpty {
                tabEmptyState
            } else if currentTab == .reminder {
                reminderList(list)
            } else {
                itemList(list)
            }
        }
    }

    /// Shown when the whole project has no data yet: explains what can be added.
    private var overview: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "tray")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                    .padding(.top, 40)

                Text("This project is empty")
                    .font(.title2.weight(.semibold))

                Text("Everything you add here is encrypted with this project's key. Tap + or choose an option below to get started.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 12) {
                    ForEach(ItemKind.allCases) { kind in
                        Button { creatingKind = kind } label: {
                            HStack(spacing: 14) {
                                Image(systemName: kind.icon)
                                    .font(.title3)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 44, height: 44)
                                    .background(Color.accentColor.opacity(0.15),
                                                in: RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kind.title).font(.headline)
                                    Text(kind.blurb)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            }
            .padding(24)
        }
    }

    /// Shown when the project has data, but not in the selected tab.
    private var tabEmptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: currentTab.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No \(currentTab.title.lowercased()) yet")
                .font(.title3.weight(.semibold))
            Text(currentTab.blurb)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Add \(currentTab.singular)") { creatingKind = currentTab }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private func itemList(_ list: [ProjectItem]) -> some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(list) { item in
                    itemCard(item)
                }
            }
            .padding()
        }
    }

    /// Reminders: an "Up next" widget on top, then every reminder with the nearest
    /// date and time first. Re-sorted every minute so passed reminders drop down by themselves.
    private func reminderList(_ list: [ProjectItem]) -> some View {
        TimelineView(.everyMinute) { context in
            let sorted = list.sortedByReminder(now: context.date)
            let upcoming = sorted.filter { $0.reminderDate >= context.date }
            ScrollView {
                LazyVStack(spacing: 12) {
                    UpcomingReminderCard(reminders: upcoming) { reminderToView = $0 }
                    Toggle(isOn: widgetToggle) {
                        Label("Show on home-screen widget", systemImage: "rectangle.on.rectangle")
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    ForEach(sorted) { item in
                        itemCard(item)
                    }
                }
                .padding()
            }
        }
    }

    private func itemCard(_ item: ProjectItem) -> some View {
        ItemCard(
            item: item,
            onEdit: { itemToEdit = item },
            onDelete: {
                itemToDelete = item
                deletePassword = ""
                showDeleteAlert = true
            }
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { openItem(item) }
        .accessibilityAddTraits(.isButton)
    }

    /// What tapping a card does; search results use it too.
    private func openItem(_ item: ProjectItem) {
        switch item.kind {
        case .todo:     openedTodo = item
        case .status:   openedStatus = item
        case .note:     noteToView = item
        case .reminder: reminderToView = item
        }
    }

    // MARK: - Widget

    /// Turning it on asks first; turning it off removes the shared copy right away.
    private var widgetToggle: Binding<Bool> {
        Binding(
            get: { widgetShareOn },
            set: { on in
                if on {
                    showWidgetAlert = true
                } else {
                    widgetShareOn = false
                    WidgetShare.remove(projectID: project.id)
                }
            }
        )
    }

    /// Saves the next upcoming reminders for the widget, only if the user allowed it.
    /// `force` is used right after the user taps Allow, before the switch state has settled.
    private func syncWidget(force: Bool = false) {
        guard widgetShareOn || force else { return }
        let now = Date()
        let upcoming = data.items(of: .reminder)
            .filter { $0.reminderDate > now }
            .sortedByReminder(now: now)
            .prefix(10)
            .map { WidgetReminder(id: $0.id, projectID: project.id,
                                  title: $0.content.title, due: $0.reminderDate) }
        WidgetShare.replace(projectID: project.id, with: Array(upcoming))
    }

    // MARK: - Actions

    private func confirmDelete(_ item: ProjectItem) {
        if session.verifyPassword(deletePassword) {
            Haptics.right()
            if item.kind == .todo { todo.deleteAll(forTodo: item.id) }   // its lists and tasks go too
            if item.kind == .status { statusStore.deleteAll(forStatus: item.id) }   // its items go too
            data.delete(item)
        } else {
            Haptics.wrong()
            showWrongPassword = true
        }
        deletePassword = ""
    }
}

private struct ItemCard: View {
    let item: ProjectItem
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.content.symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
                .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                if item.kind == .reminder {
                    Label(item.reminderDate.reminderLabel, systemImage: "bell")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.content.title).font(.headline)
                Text(item.content.details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            .padding(.trailing, 28)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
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
