//
//  ClaudeChatFlow.swift
//  TheDApp
//
//  After "Continue" in the selected-items sheet of the Document Creation screen:
//
//    DocumentNameForm   name the document, then "Instruct me to create Document"
//    ClaudeChatView     claude.ai opens in the app. The user signs in with their own Claude
//                       account, and the selected data is already in the message box.
//
//  The data only leaves the phone when the user presses send in the Claude chat.
//

import SwiftUI
import WebKit

// MARK: - Name the document

struct DocumentNameForm: View {
    let itemCount: Int
    /// Builds the full message for the chosen document name.
    let makeMessage: (String) -> String

    @State private var name = ""
    @State private var preview: PreviewPayload?
    @State private var showChat = false
    @State private var finalText = ""
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("Document name", text: $name)
                    .focused($focused)
                    .submitLabel(.done)
            } header: {
                Text("Document name")
            } footer: {
                Text("\(itemCount) item\(itemCount == 1 ? "" : "s") selected.")
            }

            Section {
                Button { create() } label: {
                    Text("Instruct me to create Document")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(trimmed.isEmpty)
            } footer: {
                Text("Claude opens inside the app. Sign in with your own Claude account. Your selected data is placed in the message box and is sent to Claude only when you press send there. Once sent, it is no longer protected by this project's key.")
            }
        }
        .navigationTitle("New Document")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
        // Step 1: show exactly what will be put in the Claude message box
        .sheet(item: $preview, onDismiss: {
            // Open Claude only after the sheet is fully gone
            if goToChat { goToChat = false; showChat = true }
        }) { payload in
            MessagePreviewSheet(original: payload.text) { edited in
                finalText = edited
                goToChat = true
            }
        }
        // Step 2: Claude
        .fullScreenCover(isPresented: $showChat) {
            ClaudeChatView(name: trimmed, text: finalText)
        }
    }

    @State private var goToChat = false

    private func create() {
        Haptics.adding()
        focused = false
        preview = PreviewPayload(text: makeMessage(trimmed))
    }
}

// MARK: - 3. Claude chat

struct ClaudeChatView: View {
    let name: String
    let text: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var inserted = false
    @State private var copied = false
    @State private var fileURL: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                banner
                ClaudeWebView(text: text, inserted: $inserted)
            }
            .navigationTitle("Claude")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Copy text", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = text
                            copied = true
                        }
                        if let fileURL {
                            ShareLink(item: fileURL) { Label("Share as .txt file", systemImage: "square.and.arrow.up") }
                        }
                        Button("Open claude.ai in Safari", systemImage: "safari") {
                            openURL(URL(string: "https://claude.ai/new")!)
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .onAppear { fileURL = Self.writeTextFile(name: name, text: text) }
            .alert("Copied", isPresented: $copied) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You can paste it into any chat.")
            }
        }
    }

    private var banner: some View {
        HStack(spacing: 8) {
            Image(systemName: inserted ? "checkmark.circle.fill" : "person.crop.circle.badge.questionmark")
                .foregroundStyle(inserted ? .green : .secondary)
            Text(inserted
                 ? "Your data is in the message box. Review it, then press send."
                 : "Sign in with your Claude account. Your data will appear in the message box.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private static func writeTextFile(name: String, text: String) -> URL? {
        let allowed = name.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
        let base = allowed.isEmpty ? "Document" : allowed
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(base).txt")
        do { try text.write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
}

/// claude.ai in a web view. The user signs in there themselves (the sign-in stays on
/// this device in the web view's own storage). A small script waits until the message
/// box is on screen and puts the text in it once; nothing is sent automatically.
struct ClaudeWebView: UIViewRepresentable {
    let text: String
    @Binding var inserted: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1"
        context.coordinator.onInserted = { inserted = true }
        config.userContentController.add(context.coordinator, name: "tda")
        config.userContentController.addUserScript(
            WKUserScript(source: Self.script(for: text), injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        let web = WKWebView(frame: .zero, configuration: config)
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: URL(string: "https://claude.ai/new")!))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "tda")
        web.configuration.userContentController.removeAllUserScripts()
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onInserted: (() -> Void)?

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard (message.body as? String) == "inserted" else { return }
            // Never insert a second time, even after the next page load.
            controller.removeAllUserScripts()
            DispatchQueue.main.async { self.onInserted?() }
        }
    }

    private static func script(for text: String) -> String {
        let json = (try? JSONEncoder().encode(text)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
        return """
        (function () {
          if (window.__tdaTimer) return;
          var text = \(json);
          var tries = 0;
          window.__tdaTimer = setInterval(function () {
            tries++;
            if (tries > 900) { clearInterval(window.__tdaTimer); return; }
            var path = location.pathname;
            if (path !== '/new' && path !== '/') return;
            var el = document.querySelector('div.ProseMirror[contenteditable="true"]')
                  || document.querySelector('[contenteditable="true"]');
            if (!el) return;
            clearInterval(window.__tdaTimer);
            el.focus();
            try {
              var dt = new DataTransfer();
              dt.setData('text/plain', text);
              el.dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true }));
            } catch (e) {}
            setTimeout(function () {
              if ((el.innerText || '').trim().length === 0) {
                document.execCommand('insertText', false, text);
              }
              window.webkit.messageHandlers.tda.postMessage('inserted');
            }, 400);
          }, 500);
        })();
        """
    }
}


// MARK: - Preview and edit the message

struct PreviewPayload: Identifiable {
    let id = UUID()
    let text: String
}

/// Shows everything that will go into the Claude message box, in an editor, so the user can
/// change or add anything first. Cancel closes it, Copy copies the (edited) text,
/// Go opens Claude with the (edited) text.
struct MessagePreviewSheet: View {
    let original: String
    let onGo: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var copied = false
    @FocusState private var editing: Bool

    init(original: String, onGo: @escaping (String) -> Void) {
        self.original = original
        self.onGo = onGo
        _text = State(initialValue: original)
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $text)
                    .focused($editing)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding([.horizontal, .top])

                Text("Edit or add anything you like. This text goes into the Claude message box and is sent only when you press send there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 10)

                HStack(spacing: 10) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .buttonStyle(.bordered)

                    Button {
                        UIPasteboard.general.string = text
                        copied = true
                        Haptics.selection()
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.bordered)

                    Button {
                        onGo(text)
                        dismiss()
                    } label: {
                        Label("Go", systemImage: "arrow.right")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isEmpty)
                }
                .controlSize(.large)
                .padding()
            }
            .navigationTitle("Message to Claude")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: text) { _, _ in copied = false }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Reset") { text = original }
                        .disabled(text == original)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { editing = false }
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(text != original)     // don't lose edits by an accidental swipe
    }
}
