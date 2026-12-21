//
//  SettingsView.swift
//  TheDApp
//
//  App-wide settings, opened from the gear button on the Dashboard.
//  Each switch is saved on this phone right away.
//

import SwiftUI
import UniformTypeIdentifiers

/// The keys the rest of the app reads. Defaults are "on".
enum AppSettings {
    static let hapticsKey = "appHapticsEnabled"
    static let soundsKey = "appSoundsEnabled"
    static let hideEmptyTabsKey = "appHideEmptyTabs"
    static let hiddenModulesKey = "appHiddenModules"      // comma-separated AppModule ids
    static let appearanceKey = "appAppearance"            // "system", "light" or "dark"

    /// Light or dark for the whole app, sheets and full-screen pages included. "system" follows the phone.
    /// It is set on the app's windows, which is what every screen is drawn in.
    static func applyAppearance(_ raw: String) {
        let style: UIUserInterfaceStyle
        switch raw {
        case "light": style = .light
        case "dark":  style = .dark
        default:      style = .unspecified
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows { window.overrideUserInterfaceStyle = style }
        }
    }

    static func hiddenModules(from raw: String) -> Set<String> {
        Set(raw.split(separator: ",").map(String.init))
    }

    static var haptics: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }
    static var hideEmptyTabs: Bool { UserDefaults.standard.object(forKey: hideEmptyTabsKey) as? Bool ?? true }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(AppSettings.hapticsKey) private var haptics = true
    @AppStorage(AppSettings.soundsKey) private var sounds = true
    @AppStorage(AppSettings.hideEmptyTabsKey) private var hideEmptyTabs = true
    @AppStorage(AppSettings.hiddenModulesKey) private var hiddenModules = ""
    @AppStorage(AppSettings.appearanceKey) private var appearance = "system"

    // Backup before uninstalling
    @AppStorage(FullBackup.lastBackupKey) private var lastBackupAt = 0.0
    @State private var showBackupPassword = false
    @State private var backupPassword = ""
    @State private var backupConfirm = ""
    @State private var backupDocument = FullBackupDocument()
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingRestore: Data?
    @State private var showRestorePassword = false
    @State private var restorePassword = ""
    @State private var infoTitle = ""
    @State private var infoMessage = ""
    @State private var showInfo = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: $appearance) {
                        Text("Phone").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: appearance) { _, new in AppSettings.applyAppearance(new) }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Light or dark for the whole app. Phone follows your phone's setting.")
                }

                Section {
                    Toggle(isOn: $haptics) {
                        Label("Vibration", systemImage: "iphone.radiowaves.left.and.right")
                    }
                    .onChange(of: haptics) { _, on in if on { Haptics.adding() } }

                    Toggle(isOn: $sounds) {
                        Label("Sounds", systemImage: "speaker.wave.2")
                    }
                    .onChange(of: sounds) { _, on in if on { Sounds.completed() } }
                } header: {
                    Text("Feedback")
                } footer: {
                    Text("Vibration and sounds play when you add, check, switch tabs, or enter a right or wrong password. Sounds follow the silent switch and volume of your phone.")
                }

                Section {
                    ForEach(AppModule.allCases) { module in
                        Toggle(isOn: shown(module)) {
                            Label {
                                Text(module.title)
                            } icon: {
                                Image(systemName: module.icon).foregroundStyle(module.color)
                            }
                        }
                    }
                } header: {
                    Text("Modules")
                } footer: {
                    Text("Turn off the modules you don't use to hide them from the Dashboard. Nothing is deleted; turn one back on to see it again.")
                }

                Section {
                    Toggle(isOn: $hideEmptyTabs) {
                        Label("Hide empty tabs", systemImage: "rectangle.grid.1x2")
                    }
                } header: {
                    Text("Projects")
                } footer: {
                    Text("Once a project has data, tabs without any items are hidden. Use + to add to any type.")
                }

                Section {
                    Button {
                        backupPassword = ""; backupConfirm = ""
                        showBackupPassword = true
                    } label: {
                        Label("Back up all data", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!FullBackup.hasData)

                    Button {
                        showImporter = true
                    } label: {
                        Label("Restore from backup", systemImage: "square.and.arrow.down")
                    }

                    LabeledContent("Last backup",
                                   value: lastBackupAt > 0
                                   ? Date(timeIntervalSince1970: lastBackupAt).formatted(date: .abbreviated, time: .shortened)
                                   : "Never")
                } header: {
                    Text("Backup")
                } footer: {
                    Text("Before you uninstall the app, back up here. Deleting the app also deletes everything inside it, and iOS gives the app no warning when that happens. Keep the file somewhere safe, like Files or iCloud Drive. Your account (ID and password) is not in the backup: after installing again, create your account and then restore.")
                }

                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    LabeledContent("Data", value: "Stored only on this phone")
                }
            }
            .alert("Backup password", isPresented: $showBackupPassword) {
                SecureField("Password", text: $backupPassword)
                SecureField("Confirm password", text: $backupConfirm)
                Button("Back Up") { makeBackup() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Choose a password for the backup file. You need it to restore. It can't be recovered if you forget it.")
            }
            .fileExporter(isPresented: $showExporter, document: backupDocument,
                          contentType: FullBackup.fileType, defaultFilename: "TheDApp backup") { result in
                switch result {
                case .success:
                    FullBackup.markBackedUp()
                    present("Backup saved", "Keep the file and its password safe. Now you can uninstall the app.")
                case .failure(let error):
                    present("Backup failed", error.localizedDescription)
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
                handlePicked(result)
            }
            .alert("Restore backup", isPresented: $showRestorePassword) {
                SecureField("Backup password", text: $restorePassword)
                Button("Restore", role: .destructive) { runRestore() }
                Button("Cancel", role: .cancel) { pendingRestore = nil; restorePassword = "" }
            } message: {
                Text("This replaces the Projects, To Do List, Reminders and Budget on this phone with the ones in the backup.")
            }
            .alert(infoTitle, isPresented: $showInfo) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(infoMessage)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func present(_ title: String, _ message: String) {
        infoTitle = title; infoMessage = message; showInfo = true
    }

    private func makeBackup() {
        guard backupPassword.count >= 6 else {
            Haptics.wrong()
            present("Password too short", "Use at least 6 characters.")
            return
        }
        guard backupPassword == backupConfirm else {
            Haptics.wrong()
            present("Passwords don't match", "Type the same password twice.")
            return
        }
        do {
            backupDocument = FullBackupDocument(data: try FullBackup.export(password: backupPassword))
            backupPassword = ""; backupConfirm = ""
            Haptics.right()
            DispatchQueue.main.async { showExporter = true }
        } catch {
            present("Backup failed", error.localizedDescription)
        }
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            present("Couldn't open the file", error.localizedDescription)
        case .success(let url):
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), FullBackup.isBackupFile(data) else {
                present("Not a backup file", FullBackupError.notABackup.localizedDescription)
                return
            }
            pendingRestore = data
            restorePassword = ""
            DispatchQueue.main.async { showRestorePassword = true }
        }
    }

    private func runRestore() {
        defer { restorePassword = "" }
        guard let file = pendingRestore else { return }
        do {
            let created = try FullBackup.restore(file: file, password: restorePassword)
            pendingRestore = nil
            Haptics.adding()
            present("Backup restored",
                    "Your data from \(created.formatted(date: .abbreviated, time: .shortened)) is back. Close the app and open it again to see everything.")
        } catch FullBackupError.wrongPassword {
            Haptics.wrong()
            present("Incorrect password", "That password can't open this backup. Try again.")
        } catch {
            Haptics.wrong()
            pendingRestore = nil
            present("Restore failed", error.localizedDescription)
        }
    }

    /// On = the module is shown on the Dashboard.
    private func shown(_ module: AppModule) -> Binding<Bool> {
        Binding(
            get: { !AppSettings.hiddenModules(from: hiddenModules).contains(module.rawValue) },
            set: { show in
                var hidden = AppSettings.hiddenModules(from: hiddenModules)
                if show { hidden.remove(module.rawValue) } else { hidden.insert(module.rawValue) }
                hiddenModules = hidden.sorted().joined(separator: ",")
            }
        )
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
