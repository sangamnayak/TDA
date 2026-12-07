import SwiftUI

struct SplashScreenView: View {
    @State private var isActive = false
    @State private var opacity = 0.0

    var body: some View {
        ZStack {
            if isActive {
                RootView()
                    .transition(.opacity)
            } else {
                ZStack {
                    Color("LaunchBackground")
                        .ignoresSafeArea()

                    VStack(spacing: 20) {
                        Text("TheDApp")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .tracking(1.5)

                        Text("For Your Daily Use")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.4))
                            .tracking(2)
                    }
                    .opacity(opacity)
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.8)) {
                opacity = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                withAnimation(.easeOut(duration: 0.5)) {
                    isActive = true
                }
            }
        }
    }
}

#Preview {
    SplashScreenView()
}
