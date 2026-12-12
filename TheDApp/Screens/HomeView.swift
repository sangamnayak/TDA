import SwiftUI
import UniformTypeIdentifiers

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

    // Export: ask for the project key, then save the encrypted file
    @State private var projectToExport: Project?
    @State private var showExportKeyAlert = false
    @State private var exportKey = ""
    @State private var showWrongExportKey = false
    @State private var exportDocument = ProjectExportDocument()
    @State private var exportFileName = "Project"
    @State private var showExporter = false

    // Import: pick the file, then ask for the key it was exported with
    @State private var showImporter = false
    @State private var pendingImportFile: Data?
    @State private var showImportKeyAlert = false
    @State private var importKey = ""
    @State private var showWrongImportKey = false

    // One alert for plain messages (success and errors)
    @State private var infoTitle = ""
    @State private var infoMessage = ""
    @State private var showInfo = false

    var body: some View {
        VStack(spacing: 0) {
            header

            if store.projects.isEmpty {
                emptyState
            } else {
                projectList
            }

            VStack(spacing: 10) {
                Button { showCreateProject = true } label: {
                    Text("Create New Project")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button { showImporter = true } label: {
                    Label("Import Project", systemImage: "square.and.arrow.down")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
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
        // NEW: encryption key prompt
        .alert("Enter Encryption Key", isPresented: $showOpenAlert, presenting: projectToOpen) { project in
            SecureField("Encryption key", text: $openKey)
            Button("Open") { openProject(project) }
            Button("Cancel", role: .cancel) { openKey = "" }
        } message: { project in
            Text("Enter the encryption key of “\(project.name)” to open it.")
        }
        // NEW
        .alert("Incorrect encryption key", isPresented: $showWrongKey) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The project was not opened.")
        }
        // NEW: the Project screen
        .fullScreenCover(item: $openedProject) { unlocked in
            ProjectScreen(unlocked: unlocked, projectStore: store)
        }
        // Export
        .alert("Export Project", isPresented: $showExportKeyAlert, presenting: projectToExport) { project in
            SecureField("Encryption key", text: $exportKey)
            Button("Export") { exportProject(project) }
            Button("Cancel", role: .cancel) { exportKey = "" }
        } message: { project in
            Text("Enter the encryption key of “\(project.name)”. The file is encrypted with it, and you'll need the same key to import it again.")
        }
        .alert("Incorrect encryption key", isPresented: $showWrongExportKey) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The project was not exported.")
        }
        .fileExporter(isPresented: $showExporter,
                      document: exportDocument,
                      contentType: ProjectTransfer.fileType,
                      defaultFilename: exportFileName) { result in
            switch result {
            case .success:
                presentInfo("Exported", "Keep the file and the encryption key safe. You need both to get this project back.")
            case .failure(let error):
                presentInfo("Export failed", error.localizedDescription)
            }
        }
        // Import
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            handlePickedFile(result)
        }
        .alert("Import Project", isPresented: $showImportKeyAlert) {
            SecureField("Encryption key", text: $importKey)
            Button("Import") { importProject() }
            Button("Cancel", role: .cancel) {
                pendingImportFile = nil
                importKey = ""
            }
        } message: {
            Text("Enter the encryption key this project was exported with.")
        }
        .alert("Incorrect encryption key", isPresented: $showWrongImportKey) {
            Button("Try Again") {
                DispatchQueue.main.async { showImportKeyAlert = true }
            }
            Button("Cancel", role: .cancel) { pendingImportFile = nil }
        } message: {
            Text("That key can't open this file.")
        }
        .alert(infoTitle, isPresented: $showInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(infoMessage)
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
                        onExport: {
                            projectToExport = project
                            exportKey = ""
                            showExportKeyAlert = true
                        },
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
                        showOpenAlert = true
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
            Haptics.right()
            ProjectDataStore.eraseAll(for: project.id)   // NEW: remove this project's encrypted data too
            ToDoDataStore.eraseAll(for: project.id)      // NEW: and its To Do lists and tasks
            StatusDataStore.eraseAll(for: project.id)
            WidgetShare.remove(projectID: project.id)    // and its widget copy
            store.delete(project)
        } else {
            Haptics.wrong()
            showWrongPassword = true
        }
        deletePassword = ""
    }

    private func presentInfo(_ title: String, _ message: String) {
        infoTitle = title
        infoMessage = message
        showInfo = true
    }

    /// The key is checked first, then the project and all its data are sealed into one file.
    private func exportProject(_ project: Project) {
        defer { exportKey = "" }
        guard store.verifyKey(exportKey, for: project) else {
            Haptics.wrong()
            showWrongExportKey = true
            return
        }
        Haptics.right()
        do {
            exportDocument = ProjectExportDocument(data: try ProjectTransfer.export(project: project, keyText: exportKey))
            exportFileName = ProjectTransfer.fileName(for: project)
            // Let the key alert finish closing before the file dialog opens.
            DispatchQueue.main.async { showExporter = true }
        } catch {
            presentInfo("Export failed", error.localizedDescription)
        }
    }

    private func handlePickedFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            presentInfo("Couldn't open the file", error.localizedDescription)
        case .success(let url):
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }

            guard let data = try? Data(contentsOf: url), ProjectTransfer.isProjectFile(data) else {
                presentInfo("Not a project file", ProjectTransferError.notAProjectFile.localizedDescription)
                return
            }
            pendingImportFile = data
            importKey = ""
            DispatchQueue.main.async { showImportKeyAlert = true }
        }
    }

    private func importProject() {
        defer { importKey = "" }
        guard let file = pendingImportFile else { return }
        do {
            let project = try ProjectTransfer.importProject(file: file, keyText: importKey, into: store)
            pendingImportFile = nil
            Haptics.adding()
            presentInfo("Project imported", "“\(project.name)” is back. Open it with the same encryption key.")
        } catch ProjectTransferError.wrongKey {
            Haptics.wrong()
            showWrongImportKey = true
        } catch {
            Haptics.wrong()
            pendingImportFile = nil
            presentInfo("Import failed", error.localizedDescription)
        }
    }

    // NEW: the key is right only if it decrypts the project's encrypted name
    private func openProject(_ project: Project) {
        if store.verifyKey(openKey, for: project) {
            let key = CryptoManager.symmetricKey(from: openKey, salt: project.keySalt)
            Haptics.right()
            openedProject = UnlockedProject(project: project, key: key)
        } else {
            Haptics.wrong()
            showWrongKey = true
        }
        openKey = ""
    }
}

private struct ProjectCard: View {
    let project: Project
    let onEdit: () -> Void
    let onExport: () -> Void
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
                Button("Export", systemImage: "square.and.arrow.up", action: onExport)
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
