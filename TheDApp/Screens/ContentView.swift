import SwiftUI

struct ContentView: View {
    @State private var showAlert = false
    @State private var inputText = ""
    @State private var callbackURL: URL? = URL(string: "morbijlee://")

    var body: some View {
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
