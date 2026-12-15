//
//  BookWritingView.swift
//  TheDApp
//
//  The Cipher Write module: cipherwrite.com opened inside the app.
//  The app supplies the header, back button, loading bar and offline message so it
//  feels like part of the app; the writing itself happens on the CipherWrite site,
//  where the user has their own Cipher Write account. The app never sees that login.
//
//  Needs internet. The web view keeps its own sign-in on this phone, so the user
//  only logs in once.
//

import SwiftUI
import WebKit

@Observable
final class BookWebModel {
    static let home = URL(string: "https://cipherwrite.com/")!

    var progress = 0.0
    var isLoading = true
    var failed = false
    var canGoBack = false
    /// A pop-up window the site opened (used by some sign-in buttons). Shown in a sheet.
    var popup: WKWebView?
    @ObservationIgnored weak var web: WKWebView?

    func reload() {
        failed = false
        isLoading = true
        if web?.url == nil {
            web?.load(URLRequest(url: Self.home))
        } else {
            web?.reload()
        }
    }

    func goBack() { web?.goBack() }
}

struct BookWritingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = BookWebModel()

    private let accent = AppModule.bookWriting.color

    var body: some View {
        VStack(spacing: 0) {
            header
            progressBar

            ZStack {
                BookWebView(model: model)
                    .opacity(model.failed ? 0 : 1)

                if model.failed { offlineState }
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: Binding(get: { model.popup != nil },
                                    set: { if !$0 { model.popup = nil } })) {
            if let popup = model.popup {
                NavigationStack {
                    PopupWebHost(web: popup)
                        .ignoresSafeArea(edges: .bottom)
                        .navigationTitle("Sign in")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { model.popup = nil }
                            }
                        }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Image(systemName: AppModule.bookWriting.icon)
                .foregroundStyle(accent)

            Text("Cipher Write")
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            if model.canGoBack {
                Button {
                    Haptics.selection()
                    model.goBack()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .accessibilityLabel("Previous page")
            }

            Button {
                Haptics.selection()
                model.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .accessibilityLabel("Reload")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(accent)
                .frame(width: proxy.size.width * model.progress)
                .opacity(model.isLoading ? 1 : 0)
                .animation(.easeInOut(duration: 0.25), value: model.progress)
                .animation(.easeOut(duration: 0.3), value: model.isLoading)
        }
        .frame(height: 2)
    }

    private var offlineState: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Can't open Cipher Write")
                .font(.title3.weight(.semibold))
            Text("Cipher Write needs an internet connection. Check your connection and try again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try again") { model.reload() }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}

// MARK: - Web view

private struct BookWebView: UIViewRepresentable {
    let model: BookWebModel

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()            // keeps the user signed in
        config.allowsInlineMediaPlayback = true

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = .systemBackground
        web.scrollView.backgroundColor = .systemBackground

        context.coordinator.watch(web)
        model.web = web
        web.load(URLRequest(url: BookWebModel.home))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let model: BookWebModel
        private var observers: [NSKeyValueObservation] = []

        init(_ model: BookWebModel) { self.model = model }

        func watch(_ web: WKWebView) {
            observers = [
                web.observe(\.estimatedProgress, options: .new) { [model] web, _ in
                    DispatchQueue.main.async { model.progress = web.estimatedProgress }
                },
                web.observe(\.canGoBack, options: .new) { [model] web, _ in
                    DispatchQueue.main.async { model.canGoBack = web.canGoBack }
                }
            ]
        }

        // Loading state
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            model.isLoading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            model.isLoading = false
            model.failed = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        private func handle(_ error: Error) {
            model.isLoading = false
            if (error as NSError).code == NSURLErrorCancelled { return }
            model.failed = true
        }

        // mailto:, tel: and other non-web links open in their own app
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let url = action.request.url, let scheme = url.scheme?.lowercased(),
               !["http", "https", "about", "blob", "data"].contains(scheme) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        // A page that opens a new window (for example a "Sign in with Google" pop-up) gets a real
        // one, shown in a sheet, so it can talk back to the page that opened it.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            popup.isOpaque = false
            popup.backgroundColor = .systemBackground
            DispatchQueue.main.async { self.model.popup = popup }
            return popup
        }

        // The pop-up closes itself when it is done
        func webViewDidClose(_ webView: WKWebView) {
            if webView === model.popup { DispatchQueue.main.async { self.model.popup = nil } }
        }
    }
}


/// Shows a web view that already exists (the pop-up) inside SwiftUI.
private struct PopupWebHost: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ web: WKWebView, context: Context) {}
}
