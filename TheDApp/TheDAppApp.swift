//
//  TheDAppApp.swift
//  TheDApp
//
//  Created by sangam nayak on 13/09/26.
//

import SwiftUI

@main
struct TheDAppApp: App {
    init() {
        // So the Done / Snooze buttons on reminder notifications work even when the app was closed.
        RMNotifier.setUp()

        // Project reminders were removed. Delete the home-screen copy they used to leave behind.
        if !UserDefaults.standard.bool(forKey: "legacyProjectWidgetCleaned") {
            WidgetShare.removeAll()
            UserDefaults.standard.set(true, forKey: "legacyProjectWidgetCleaned")
        }
    }

    var body: some Scene {
        WindowGroup {
            SplashScreenView()
                .onOpenURL { BRRouter.shared.handle($0) }
        }
    }
}
