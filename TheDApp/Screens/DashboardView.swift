//
//  DashboardView.swift
//  TheDApp
//
//  The first screen after login: every module of the app in one place.
//  Only Project is ready; the rest are marked "Coming soon".
//

import SwiftUI

enum AppModule: String, CaseIterable, Identifiable {
    case project, todoList, health, routine, bookWriting

    var id: String { rawValue }

    var title: String {
        switch self {
        case .project:     return "Project"
        case .todoList:    return "To Do List"
        case .health:      return "Health"
        case .routine:     return "Things to Set Routine"
        case .bookWriting: return "Book Writing"
        }
    }

    var subtitle: String {
        switch self {
        case .project:     return "Keep your data organised in projects, each protected by its own encryption key."
        case .todoList:    return "Lists, due dates, priorities, subtasks and repeats, plus a home-screen widget."
        case .health:      return "Look after your health and track how you feel."
        case .routine:     return "Build the habits and daily routines you want to keep."
        case .bookWriting: return "Write your book, chapter by chapter."
        }
    }

    var icon: String {
        switch self {
        case .project:     return "folder.fill"
        case .todoList:    return "checklist"
        case .health:      return "heart.fill"
        case .routine:     return "repeat"
        case .bookWriting: return "book.closed.fill"
        }
    }

    var color: Color {
        switch self {
        case .project:     return .blue
        case .todoList:    return .green
        case .health:      return .pink
        case .routine:     return .orange
        case .bookWriting: return .purple
        }
    }

    var isAvailable: Bool { self == .project || self == .todoList }
}

struct DashboardView: View {
    @Environment(AppSession.self) private var session

    @State private var showEditProfile = false
    @State private var showProjects = false
    @State private var showToDoList = false
    @State private var comingSoonModule: AppModule?

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Modules")
                        .font(.title2.weight(.bold))
                        .padding(.bottom, 2)

                    ForEach(AppModule.allCases) { module in
                        ModuleCard(module: module) { open(module) }
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showEditProfile) { EditProfileView() }
        .fullScreenCover(isPresented: $showProjects) { HomeView() }
        .fullScreenCover(isPresented: $showToDoList) { ToDoModuleView() }
        .alert("Coming soon", isPresented: comingSoonBinding, presenting: comingSoonModule) { _ in
            Button("OK", role: .cancel) {}
        } message: { module in
            Text("\(module.title) isn't ready yet. It will arrive in a future update.")
        }
    }

    // MARK: Pieces

    @State private var soundOn = Sounds.isEnabled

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

            Button {
                soundOn.toggle()
                Sounds.isEnabled = soundOn
                if soundOn { Sounds.selection() }
            } label: {
                Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
            }
            .accessibilityLabel(soundOn ? "Turn sounds off" : "Turn sounds on")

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
        default:        comingSoonModule = module
        }
    }
}

private struct ModuleCard: View {
    let module: AppModule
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
        .accessibilityHint(module.isAvailable ? "Opens \(module.title)" : "Coming soon")
    }
}
