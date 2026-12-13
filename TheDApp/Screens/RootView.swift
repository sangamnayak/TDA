//
//  RootView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import SwiftUI

struct RootView: View {
    @State private var session = AppSession()

    var body: some View {
        Group {
            switch session.stage {
            case .signUp: SignUpFlowView()
            case .login:  LoginView()
            case .home:   DashboardView()
            }
        }
        .environment(session)
        .animation(.easeInOut(duration: 0.3), value: session.stage)
    }
}
