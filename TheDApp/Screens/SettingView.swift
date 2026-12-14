//
//  SettingsView.swift
//  TheDApp
//
//  App-wide settings, opened from the gear button on the Dashboard.
//  Each switch is saved on this phone right away.
//

import SwiftUI

/// The keys the rest of the app reads. Defaults are "on".
enum AppSettings {
    static let hapticsKey = "appHapticsEnabled"
    static let soundsKey = "appSoundsEnabled"
    static let hideEmptyTabsKey = "appHideEmptyTabs"
    static let hiddenModulesKey = "appHiddenModules"      // comma-separated AppModule ids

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

    var body: some View {
        NavigationStack {
            Form {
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

                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    LabeledContent("Data", value: "Stored only on this phone")
                }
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
