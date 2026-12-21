//
//  DashboardView.swift
//  TheDApp
//
//  The first screen after login: every module of the app in one place.
//  Only Project is ready; the rest are marked "Coming soon".
//

import SwiftUI

enum AppModule: String, CaseIterable, Identifiable {
    case project, todoList, reminders, budget, bookReader, health, routine, bookWriting

    var id: String { rawValue }

    var title: String {
        switch self {
        case .project:     return "Project"
        case .todoList:    return "To Do List"
        case .reminders:   return "Reminder"
        case .budget:      return "Budget"
        case .bookReader:  return "Book Reader"
        case .health:      return "Health"
        case .routine:     return "Things to Set Routine"
        case .bookWriting: return "Cipher Write"
        }
    }

    var subtitle: String {
        switch self {
        case .project:     return "Keep your data organised in projects, each protected by its own encryption key."
        case .todoList:    return "Lists, due dates, priorities, subtasks and repeats, plus a home-screen widget."
        case .reminders:   return "Everyday reminders with times, repeats and Snooze, even when the app is closed."
        case .budget:      return "Track money added and spent, split group costs, and remember who owes whom. Encrypted with your own key."
        case .bookReader:  return "Import PDF, TXT, EPUB and DOC books into libraries and read them with a smooth scroll."
        case .health:      return "Look after your health and track how you feel."
        case .routine:     return "Build the habits and daily routines you want to keep."
        case .bookWriting: return "Write your book chapter by chapter with Cipher Write, right inside the app."
        }
    }

    var icon: String {
        switch self {
        case .project:     return "folder.fill"
        case .todoList:    return "checklist"
        case .reminders:   return "bell.fill"
        case .budget:      return "indianrupeesign.circle.fill"
        case .bookReader:  return "books.vertical.fill"
        case .health:      return "heart.fill"
        case .routine:     return "repeat"
        case .bookWriting: return "book.closed.fill"
        }
    }

    var color: Color {
        switch self {
        case .project:     return .blue
        case .todoList:    return .green
        case .reminders:   return .red
        case .budget:      return .mint
        case .bookReader:  return .indigo
        case .health:      return .pink
        case .routine:     return .orange
        case .bookWriting: return .purple
        }
    }

    var isAvailable: Bool { self == .project || self == .todoList || self == .reminders || self == .budget || self == .bookReader || self == .bookWriting }
}

struct DashboardView: View {
    @Environment(AppSession.self) private var session

    @State private var showEditProfile = false
    @State private var showSettings = false
    @AppStorage(AppSettings.hiddenModulesKey) private var hiddenModules = ""
    @State private var infoModule: AppModule?
    @State private var showProjects = false
    @State private var showToDoList = false
    @State private var showReminders = false
    @State private var showBudget = false
    @State private var showBookWriting = false
    @State private var showBookReader = false
    @State private var comingSoonModule: AppModule?

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if visibleModules.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "eye.slash").font(.largeTitle).foregroundStyle(.secondary)
                            Text("All modules are hidden").font(.headline)
                            Text("Turn some back on in Settings (gear button).")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }

                    ForEach(visibleModules) { module in
                        ModuleCard(module: module, onInfo: { infoModule = module }) { open(module) }
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showEditProfile) { EditProfileView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $infoModule) { ModuleInfoSheet(module: $0) }
        .fullScreenCover(isPresented: $showProjects) { HomeView() }
        .fullScreenCover(isPresented: $showToDoList) { ToDoModuleView() }
        .fullScreenCover(isPresented: $showReminders) { ReminderModuleView() }
        .fullScreenCover(isPresented: $showBudget) { BudgetModuleView() }
        .fullScreenCover(isPresented: $showBookWriting) { BookWritingView() }
        .fullScreenCover(isPresented: $showBookReader) { BookReaderModuleView() }
        .onAppear { if BRRouter.shared.pendingOpenModule { showBookReader = true } }
        .onChange(of: BRRouter.shared.pendingOpenModule) { _, wanted in if wanted { showBookReader = true } }
        .alert("Coming soon", isPresented: comingSoonBinding, presenting: comingSoonModule) { _ in
            Button("OK", role: .cancel) {}
        } message: { module in
            Text("\(module.title) isn't ready yet. It will arrive in a future update.")
        }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.welcomeMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(session.userName)
                    .font(.title3.weight(.semibold))
            }

            Spacer()

            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
            }
            .accessibilityLabel("Settings")

            Button { showEditProfile = true } label: {
                Image(systemName: "square.and.pencil")
            }
            .accessibilityLabel("Edit profile")

            Button { session.logout() } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
            }
            .accessibilityLabel("Logout")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var visibleModules: [AppModule] {
        let hidden = AppSettings.hiddenModules(from: hiddenModules)
        return AppModule.allCases.filter { !hidden.contains($0.rawValue) }
    }

    private var comingSoonBinding: Binding<Bool> {
        Binding(
            get: { comingSoonModule != nil },
            set: { if !$0 { comingSoonModule = nil } }
        )
    }

    // MARK: Actions

    private func open(_ module: AppModule) {
        Haptics.selection()
        switch module {
        case .project:  showProjects = true
        case .todoList: showToDoList = true
        case .reminders: showReminders = true
        case .budget: showBudget = true
        case .bookReader: showBookReader = true
        case .bookWriting: showBookWriting = true
        default:        comingSoonModule = module
        }
    }
}

private struct ModuleCard: View {
    let module: AppModule
    let onInfo: () -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: module.icon)
                    .font(.title2)
                    .foregroundStyle(module.color)
                    .frame(width: 52, height: 52)
                    .background(module.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 4) {
                    Text(module.title)
                        .font(.headline)
                    Text(module.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                if module.isAvailable {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                } else {
                    Text("Coming soon")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.2), in: Capsule())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .opacity(module.isAvailable ? 1 : 0.75)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottomTrailing) {
            Button(action: onInfo) {
                Image(systemName: "exclamationmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(module.color.opacity(0.55), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("About \(module.title)")
        }
        .accessibilityHint(module.isAvailable ? "Opens \(module.title)" : "Coming soon")
    }
}
