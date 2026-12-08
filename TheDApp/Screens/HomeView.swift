import SwiftUI

struct HomeView: View {
    @Environment(AppSession.self) private var session
    @State private var showEditProfile = false

    var body: some View {
        VStack(spacing: 0) {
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

            Spacer()
        }
        .sheet(isPresented: $showEditProfile) {
            EditProfileView()
        }
    }
}

#Preview {
    HomeView().environment(AppSession())
}
