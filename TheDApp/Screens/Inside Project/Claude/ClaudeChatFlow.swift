//
//  ClaudeChatFlow.swift
//  TheDApp
//
//  After "Continue" in the selected-items sheet of the Document Creation screen:
//
//    DocumentNameForm      name the document, then "Instruct me to create Document"
//    MessagePreviewSheet   see and edit the exact prompt; Cancel / Copy / Go
//    ClaudeChatView        Go sends the prompt to the Claude API and shows the reply
//
//  The data leaves the phone only when Go is pressed. It is sent to Anthropic's API using
//  the app's own API key (see ClaudeSecrets.swift).
//

import SwiftUI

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
                Text("You'll see the exact text first. When you press Go, it is sent to Claude (Anthropic's API) and the reply appears in the app. Once sent, that text is no longer protected by this project's key.")
            }
        }
        .navigationTitle("New Document")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
        // Step 1: show exactly what will be sent to Claude
        .sheet(item: $preview, onDismiss: {
            // Open Claude only after the sheet is fully gone
            if goToChat { goToChat = false; showChat = true }
        }) { payload in
            MessagePreviewSheet(original: payload.text) { edited in
                finalText = edited
                goToChat = true
            }
        }
        // Step 2: ask Claude and show the reply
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

// MARK: - Claude API

enum ClaudeAPIError: LocalizedError {
    case badKey
    case http(Int, String)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .badKey:                 return "The app's Claude key was not accepted. It may have been revoked or reached its limit."
        case .http(429, _):           return "Too many requests right now, or your API usage limit was reached. Try again in a moment."
        case .http(529, _):           return "Claude is busy right now. Try again in a moment."
        case .http(let code, let m):  return m.isEmpty ? "Claude returned an error (\(code))." : m
        case .message(let m):         return m
        }
    }
}

enum ClaudeAPI {
    /// Change this to use another model.
    static let model = "claude-sonnet-5-5"
    static let maxTokens = 8000

    /// Sends the prompt and calls `onText` with each piece of the reply as it arrives.
    /// Returns true if the reply was cut off because it reached `maxTokens`.
    static func stream(prompt: String, apiKey: String, onText: @MainActor (String) -> Void) async throws -> Bool {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "stream": true,
            "messages": [["role": "user", "content": prompt]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClaudeAPIError.message("No response from Claude.") }

        if http.statusCode != 200 {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            if http.statusCode == 401 || http.statusCode == 403 { throw ClaudeAPIError.badKey }
            throw ClaudeAPIError.http(http.statusCode, errorMessage(in: data))
        }

        var cutOff = false
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = event["type"] as? String else { continue }

            switch type {
            case "content_block_delta":
                if let delta = event["delta"] as? [String: Any],
                   delta["type"] as? String == "text_delta",
                   let text = delta["text"] as? String {
                    await onText(text)
                }
            case "message_delta":
                if let delta = event["delta"] as? [String: Any],
                   delta["stop_reason"] as? String == "max_tokens" { cutOff = true }
            case "error":
                let message = (event["error"] as? [String: Any])?["message"] as? String ?? "Claude stopped with an error."
                throw ClaudeAPIError.message(message)
            default:
                break
            }
        }
        return cutOff
    }

    private static func errorMessage(in data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any],
              let message = error["message"] as? String else { return "" }
        return message
    }
}

// MARK: - 3. Ask Claude, show the reply

@MainActor
@Observable
final class ClaudeChatModel {
    enum State: Equatable { case idle, running, done, failed(String) }

    var reply = ""
    var state: State = .idle
    var cutOff = false
    @ObservationIgnored private var task: Task<Void, Never>?

    func start(prompt: String) {
        let key = ClaudeSecrets.apiKey
        task?.cancel()
        reply = ""
        cutOff = false
        state = .running
        task = Task {
            do {
                let cut = try await ClaudeAPI.stream(prompt: prompt, apiKey: key) { [weak self] piece in
                    self?.reply += piece
                }
                cutOff = cut
                state = .done
                Haptics.right()
            } catch is CancellationError {
                state = reply.isEmpty ? .idle : .done
            } catch let error as URLError where error.code == .cancelled {
                state = reply.isEmpty ? .idle : .done
            } catch {
                state = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
                Haptics.wrong()
            }
        }
    }

    func stop() { task?.cancel() }
}

struct ClaudeChatView: View {
    let name: String
    let text: String          // the prompt that is sent

    @Environment(\.dismiss) private var dismiss
    @State private var model = ClaudeChatModel()
    @State private var copied = false
    @State private var fileURL: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                content
                Divider()
                bottomBar
            }
            .navigationTitle(name.isEmpty ? "Claude" : name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { model.stop(); dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Ask again", systemImage: "arrow.clockwise") { model.start(prompt: text) }
                            .disabled(model.state == .running)
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .onAppear { model.start(prompt: text) }
            .onChange(of: model.state) { _, state in
                if state == .done { fileURL = Self.writeTextFile(name: name, text: model.reply) }
            }
        }
    }

    // MARK: Pieces

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch model.state {
                case .idle where model.reply.isEmpty:
                    EmptyView()
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.subheadline)
                    if !model.reply.isEmpty { replyText }
                default:
                    if model.state == .running && model.reply.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Claude is working on your document…").foregroundStyle(.secondary)
                        }
                    }
                    replyText
                    if model.cutOff {
                        Label("The reply was cut off because it reached the length limit.", systemImage: "scissors")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .defaultScrollAnchor(model.state == .running ? .bottom : .top)
    }

    private var replyText: some View {
        Text(Self.formatted(model.reply))
            .textSelection(.enabled)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            if model.state == .running {
                Button(role: .destructive) { model.stop() } label: {
                    Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    UIPasteboard.general.string = model.reply
                    copied = true
                    Haptics.selection()
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.reply.isEmpty)

                if let fileURL, !model.reply.isEmpty {
                    ShareLink(item: fileURL) {
                        Label("Share .txt", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .controlSize(.large)
        .padding()
        .onChange(of: model.reply) { _, _ in copied = false }
    }

    /// Basic Markdown (bold, italic, links) with line breaks kept.
    private static func formatted(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private static func writeTextFile(name: String, text: String) -> URL? {
        let allowed = name.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
        let base = allowed.isEmpty ? "Document" : allowed
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(base).txt")
        do { try text.write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
}

// MARK: - Preview and edit the message

struct PreviewPayload: Identifiable {
    let id = UUID()
    let text: String
}

/// Shows everything that will be sent to Claude, in an editor, so the user can
/// change or add anything first. Cancel closes it, Copy copies the (edited) text,
/// Go sends the (edited) text to Claude.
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

                Text("Edit or add anything you like. This exact text is sent to Claude when you press Go.")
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
