//
//  ProjectScreen.swift
//  TheDApp
//

import SwiftUI
import CryptoKit
import LocalAuthentication

struct ProjectScreen: View {
    let project: Project
    let projectStore: ProjectStore
    private let key: SymmetricKey

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var data: ProjectDataStore
    @State private var tab: ItemKind = .status

    @State private var creatingKind: ItemKind?
    @State private var itemToEdit: ProjectItem?

    @State private var itemToDelete: ProjectItem?
    @State private var showDeleteAlert = false
    @State private var deletePassword = ""
    @State private var showWrongPassword = false

    // Face ID / Touch ID
    @State private var biometricOn: Bool
    @State private var showEnablePrompt = false
    @State private var showDisablePrompt = false
    @State private var biometricError = ""
    @State private var showBiometricError = false

    init(unlocked: UnlockedProject, projectStore: ProjectStore) {
        self.project = unlocked.project
        self.projectStore = projectStore
        self.key = unlocked.key
        _biometricOn = State(initialValue: BiometricKeyStore.isEnabled(for: unlocked.project.id))
        _data = State(initialValue: ProjectDataStore(projectID: unlocked.project.id, key: unlocked.key))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
            tabBar
        }
        .sheet(item: $creatingKind) { kind in
            CreateItemView(kind: kind, data: data, onAdded: { tab = kind })
        }
        .sheet(item: $itemToEdit) { item in
            EditItemView(data: data, item: item) { keyText in
                projectStore.verifyKey(keyText, for: project)
            }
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
        .alert("Use \(BiometricKeyStore.biometryName) for this project?", isPresented: $showEnablePrompt) {
            Button("Enable") { enableBiometrics() }
            Button("Not Now", role: .cancel) { BiometricKeyStore.setDeclined(true, for: project.id) }
        } message: {
            Text("Next time you can open this project with \(BiometricKeyStore.biometryName) instead of typing the key. The key is kept in the secure keychain on this device.")
        }
        .alert("Turn off \(BiometricKeyStore.biometryName)?", isPresented: $showDisablePrompt) {
            Button("Turn Off", role: .destructive) {
                BiometricKeyStore.remove(for: project.id)
                BiometricKeyStore.setDeclined(true, for: project.id)
                biometricOn = false
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll need to enter this project's encryption key to open it.")
        }
        .alert("\(BiometricKeyStore.biometryName)", isPresented: $showBiometricError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(biometricError)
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

            if BiometricKeyStore.isAvailable {
                Button {
                    if biometricOn { showDisablePrompt = true } else { showEnablePrompt = true }
                } label: {
                    Image(systemName: BiometricKeyStore.symbolName)
                        .foregroundStyle(biometricOn ? Color.accentColor : Color.secondary)
                }
                .accessibilityLabel(biometricOn ? "Turn off \(BiometricKeyStore.biometryName)"
                                                : "Turn on \(BiometricKeyStore.biometryName)")
            }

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

    private var tabBar: some View {
        HStack {
            ForEach(ItemKind.allCases) { kind in
                Button { tab = kind } label: {
                    VStack(spacing: 4) {
                        Image(systemName: kind.icon).font(.title3)
                        Text(kind.title).font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tab == kind ? Color.accentColor : Color.secondary)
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
            let list = data.items(of: tab)
            if list.isEmpty {
                tabEmptyState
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
            Image(systemName: tab.icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No \(tab.title.lowercased()) yet")
                .font(.title3.weight(.semibold))
            Text(tab.blurb)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Add \(tab.singular)") { creatingKind = tab }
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
                    ItemCard(
                        item: item,
                        onEdit: { itemToEdit = item },
                        onDelete: {
                            itemToDelete = item
                            deletePassword = ""
                            showDeleteAlert = true
                        }
                    )
                }
            }
            .padding()
        }
    }

    // MARK: - Actions

    private func enableBiometrics() {
        Task {
            do {
                try await BiometricKeyStore.authenticate(reason: "Turn on unlock for this project")
                try BiometricKeyStore.save(key, for: project.id)
                biometricOn = true
            } catch let error as LAError
                        where error.code == .userCancel || error.code == .systemCancel
                           || error.code == .appCancel || error.code == .userFallback {
                // Cancelled: leave it off.
            } catch {
                biometricError = error.localizedDescription
                showBiometricError = true
            }
        }
    }

    private func confirmDelete(_ item: ProjectItem) {
        if session.verifyPassword(deletePassword) {
            data.delete(item)
        } else {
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
                    Text(item.content.createdAt.formatted(
                        .dateTime.weekday(.wide).day().month(.abbreviated).year().hour().minute()))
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
