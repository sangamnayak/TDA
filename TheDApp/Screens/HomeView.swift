import SwiftUI
import LocalAuthentication

struct HomeView: View {
    @Environment(AppSession.self) private var session
    @State private var store = ProjectStore()

    @State private var showEditProfile = false
    @State private var showCreateProject = false
    @State private var projectToEdit: Project?

    @State private var projectToDelete: Project?
    @State private var showDeleteAlert = false
    @State private var deletePassword = ""
    @State private var showWrongPassword = false

    // NEW: open a project with its encryption key
    @State private var projectToOpen: Project?
    @State private var showOpenAlert = false
    @State private var openKey = ""
    @State private var showWrongKey = false
    @State private var openedProject: UnlockedProject?
    @State private var biometricMessage = ""
    @State private var showBiometricFailed = false
    @State private var showOpenChoice = false      // NEW: "Enter key" or "Face ID"
    @State private var setupFaceID = false         // NEW: key is being entered to set up Face ID

    var body: some View {
        VStack(spacing: 0) {
            header

            if store.projects.isEmpty {
                emptyState
            } else {
                projectList
            }

            Button { showCreateProject = true } label: {
                Text("Create New Project")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding()
        }
        .sheet(isPresented: $showEditProfile) { EditProfileView() }
        .sheet(isPresented: $showCreateProject) { CreateProjectView(store: store) }
        .sheet(item: $projectToEdit) { project in
            EditProjectView(store: store, project: project)
        }
        .alert("Delete Project", isPresented: $showDeleteAlert, presenting: projectToDelete) { project in
            SecureField("Password", text: $deletePassword)
            Button("Delete", role: .destructive) { confirmDelete(project) }
            Button("Cancel", role: .cancel) { deletePassword = "" }
        } message: { project in
            Text("Enter your password to permanently delete “\(project.name)”. This can't be undone.")
        }
        .alert("Incorrect password", isPresented: $showWrongPassword) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The project was not deleted.")
        }
        // NEW: two ways to open a project
        .confirmationDialog("Open project", isPresented: $showOpenChoice,
                            titleVisibility: .visible, presenting: projectToOpen) { project in
            Button("Enter Encryption Key") { showKeyAlert(for: project, setup: false) }
            Button("Use \(BiometricKeyStore.biometryName)") { startBiometric(project) }
            Button("Cancel", role: .cancel) {}
        } message: { project in
            Text("How do you want to open “\(project.name)”?")
        }
        // NEW: encryption key prompt
        .alert("Enter Encryption Key", isPresented: $showOpenAlert, presenting: projectToOpen) { project in
            SecureField("Encryption key", text: $openKey)
            Button("Open") { openProject(project) }
            Button("Cancel", role: .cancel) { openKey = ""; setupFaceID = false }
        } message: { project in
            Text(setupFaceID
                 ? "Enter the encryption key of “\(project.name)” once to set up \(BiometricKeyStore.biometryName). Next time you can open it with \(BiometricKeyStore.biometryName)."
                 : "Enter the encryption key of “\(project.name)” to open it.")
        }
        // NEW
        .alert("Incorrect encryption key", isPresented: $showWrongKey) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The project was not opened.")
        }
        // NEW
        .alert("Couldn't open with \(BiometricKeyStore.biometryName)", isPresented: $showBiometricFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(biometricMessage)
        }
        // NEW: the Project screen
        .fullScreenCover(item: $openedProject) { unlocked in
            ProjectScreen(unlocked: unlocked, projectStore: store)
        }
    }

    // MARK: - Pieces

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

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                    .padding(.top, 40)

                Text("No projects yet")
                    .font(.title2.weight(.semibold))

                Text("Projects keep your data organised. Each project is protected by its own encryption key.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 12) {
                    Label("Tap Create New Project below", systemImage: "1.circle")
                    Label("Enter a name and a short description", systemImage: "2.circle")
                    Label("Choose a symbol", systemImage: "3.circle")
                    Label("Set an encryption key to protect it", systemImage: "4.circle")
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            }
            .padding(24)
        }
    }

    private var projectList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(store.projects) { project in
                    ProjectCard(
                        project: project,
                        onEdit: { projectToEdit = project },
                        onDelete: {
                            projectToDelete = project
                            deletePassword = ""
                            showDeleteAlert = true
                        }
                    )
                    // NEW: tap a project to open it (the ⋯ menu keeps its own taps)
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture {
                        projectToOpen = project
                        openKey = ""
                        showOpenChoice = true
                    }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding()
        }
    }

    // MARK: - Actions

    private func confirmDelete(_ project: Project) {
        if session.verifyPassword(deletePassword) {
            ProjectDataStore.eraseAll(for: project.id)   // NEW: remove this project's encrypted data too
            BiometricKeyStore.forget(project.id)         // NEW: and its Face ID key
            store.delete(project)
        } else {
            showWrongPassword = true
        }
        deletePassword = ""
    }

    // NEW
    private func openProject(_ project: Project) {
        if store.verifyKey(openKey, for: project) {
            let key = CryptoManager.symmetricKey(from: openKey, salt: project.keySalt)
            let shouldSetup = setupFaceID
            Task {
                if shouldSetup {
                    // If this is cancelled or fails, the project still opens (the key was correct).
                    do {
                        try await BiometricKeyStore.authenticate(reason: "Turn on unlock for this project")
                        try BiometricKeyStore.save(key, for: project.id)
                    } catch {}
                }
                openedProject = UnlockedProject(project: project, key: key)
            }
        } else {
            showWrongKey = true
        }
        openKey = ""
        setupFaceID = false
    }

    // NEW: shows the key alert after the choice dialog has finished dismissing
    private func showKeyAlert(for project: Project, setup: Bool) {
        projectToOpen = project
        openKey = ""
        setupFaceID = setup
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            showOpenAlert = true
        }
    }

    // NEW: "Use Face ID" chosen
    private func startBiometric(_ project: Project) {
        guard BiometricKeyStore.isAvailable else {
            biometricMessage = "\(BiometricKeyStore.biometryName) isn't set up on this device. Please open the project with its encryption key."
            showBiometricFailed = true
            return
        }
        if BiometricKeyStore.isEnabled(for: project.id) {
            openWithBiometrics(project)
        } else {
            // First time: the key is needed once to set Face ID up.
            showKeyAlert(for: project, setup: true)
        }
    }

    // NEW
    private func openWithBiometrics(_ project: Project) {
        openKey = ""
        Task {
            do {
                let key = try await BiometricKeyStore.load(for: project.id)
                openedProject = UnlockedProject(project: project, key: key)
            } catch let error as LAError
                        where error.code == .userCancel || error.code == .systemCancel
                           || error.code == .appCancel || error.code == .userFallback {
                // Cancelled: do nothing, the user can tap the project again and type the key.
            } catch {
                biometricMessage = error.localizedDescription
                showBiometricFailed = true
            }
        }
    }
}

private struct ProjectCard: View {
    let project: Project
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: project.symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
                .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                Text(project.name).font(.headline)
                Text(project.details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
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

#Preview {
    HomeView().environment(AppSession())
}
