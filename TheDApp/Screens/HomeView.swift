//
//  HomeView.swift
//  TheDApp
//
//  Created by Sangam Nayak on 07/12/26.
//

import SwiftUI

struct HomeView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Hello,")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(session.userName)
                        .font(.title3.weight(.semibold))
                }

                Spacer()

                Button("Logout") { session.logout() }
                    .font(.footnote)
            }
            .padding()
            .background(.bar)

            Spacer()
        }
    }
}

#Preview {
    HomeView().environment(AppSession())
}
