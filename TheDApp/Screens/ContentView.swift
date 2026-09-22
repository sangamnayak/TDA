import SwiftUI
import UIKit

struct ContentView: View {
    @State private var showAlert = false
    @State private var inputText = ""
    @State private var callbackURL: URL? = URL(string: "morbijlee://")
    @State private var showProtectionBanner = false

    var body: some View {
        ZStack {
            // Main protected content (captures completely black/blank in screenshots)
            ProtectedViewContainer {
                VStack {
                    Image(systemName: "globe")
                        .imageScale(.large)
                        .foregroundStyle(.tint)
                    Text("Hello, world!")

                    Button("Open Input") {
                        showAlert = true
                    }
                    .padding()
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea()

            // 1-second white screen overlay shown whenever a screenshot is triggered
            if showProtectionBanner {
                Color.white
                    .ignoresSafeArea()
                    .overlay(
                        VStack(spacing: 16) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 64))
                                .foregroundColor(.black)
                            Text("This screen is protected")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.black)
                        }
                    )
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .alert("Enter text", isPresented: $showAlert) {
            TextField("Type something", text: $inputText)
            Button("Submit") {
                sendCallback()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will be sent back to the calling app.")
        }
        .onOpenURL { url in
            callbackURL = extractCallbackURL(from: url)
        }
        // Detect screenshot trigger and display the 1-second white warning
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            withAnimation(.easeInOut(duration: 0.15)) {
                showProtectionBanner = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showProtectionBanner = false
                }
            }
        }
    }

    // Pulls the "callback" query param out of the URL that launched this app
    func extractCallbackURL(from url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        if let raw = components.queryItems?.first(where: { $0.name == "callback" })?.value {
            return URL(string: raw)
        }
        return nil
    }

    // Appends the typed text as a query param and opens the callback URL
    func sendCallback() {
        guard let baseCallback = callbackURL else {
            print("No callback URL available")
            return
        }
        var components = URLComponents(url: baseCallback, resolvingAgainstBaseURL: false)
        var queryItems = components?.queryItems ?? []
        queryItems.append(URLQueryItem(name: "text", value: inputText))
        components?.queryItems = queryItems

        if let finalURL = components?.url {
            UIApplication.shared.open(finalURL)
        }
    }
}

#Preview {
    ContentView()
}
