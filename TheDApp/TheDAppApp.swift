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
    }

    var body: some Scene {
        WindowGroup {
            SplashScreenView()
        }
    }
}
