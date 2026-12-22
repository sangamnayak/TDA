//
//  BREPUBWeb.swift
//  TheDApp
//
//  EPUB reading the way the book was made: its own pages, fonts, images and style sheets are shown
//  in a web view, one chapter after another in a single continuous scroll (no page turning).
//  The book is read straight from the .epub file by a small custom "epub://" handler.
//

import SwiftUI
import WebKit

// MARK: - Serving the book to the web view

nonisolated enum BRMime {
    static func type(for path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "xhtml", "xht": return "application/xhtml+xml"
        case "html", "htm":  return "text/html"
        case "xml", "opf", "ncx": return "application/xml"
        case "css":  return "text/css"
        case "js":   return "text/javascript"
        case "png":  return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif":  return "image/gif"
        case "svg":  return "image/svg+xml"
        case "webp": return "image/webp"
        case "ttf":  return "font/ttf"
        case "otf":  return "font/otf"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "mp3":  return "audio/mpeg"
        case "mp4":  return "video/mp4"
        default:     return "application/octet-stream"
        }
    }
}

/// Answers every `epub://book/<path inside the book>` request from the .epub file itself.
final class BREPUBSchemeHandler: NSObject, WKURLSchemeHandler {
    private let zip: BRZip
    private var live = Set<ObjectIdentifier>()

    init(zip: BRZip) { self.zip = zip }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        live.insert(id)
        guard let url = urlSchemeTask.request.url else {
            live.remove(id)
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        var fullPath = url.path
        if fullPath.hasPrefix("/") { fullPath.removeFirst() }
        let path = fullPath
        let zip = self.zip

        Task { @MainActor [weak self] in
            let data: Data?
            if path == "__reader.html" {
                data = Data(BREPUBPage.html.utf8)
            } else {
                data = await Task.detached(priority: .userInitiated) { zip.read(path) }.value
            }
            guard let self, self.live.contains(id) else { return }
            self.live.remove(id)
            guard let data else {
                urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            let mime = path == "__reader.html" ? "text/html" : BRMime.type(for: path)
            let headers = ["Content-Type": mime, "Content-Length": "\(data.count)", "Access-Control-Allow-Origin": "*"]
            if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) {
                urlSchemeTask.didReceive(response)
            }
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        live.remove(ObjectIdentifier(urlSchemeTask))
    }
}

/// Passes script messages on without the web view keeping the reader alive.
final class BRWeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

/// The web view, with "Bookmark" (in five colours) added to the menu that appears when text is selected.
final class BRWebView: WKWebView {
    var onMark: ((BRMarkColor) -> Void)?

    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context else { return }
        let actions: [UIAction] = BRMarkColor.allCases.map { color in
            UIAction(title: "\(color.emoji) \(color.title)") { [weak self] _ in self?.onMark?(color) }
        }
        let menu = UIMenu(title: "Bookmark", image: UIImage(systemName: "bookmark.fill"), children: actions)
        builder.insertChild(menu, atStartOfMenu: .root)
    }
}

final class BREPUBHandle {
    weak var web: BRWebView?
    func run(_ script: String) { web?.evaluateJavaScript(script, completionHandler: nil) }
}

// MARK: - The SwiftUI reader

struct BRWebEPUBReader: View {
    let store: BRStore
    let book: BRBook
    let fontSize: Double
    let jump: BRBookmark?
    let report: (Double, Int) -> Void
    let nav: BRReaderHandle
    @Binding var chapters: [BRChapter]
    @Binding var current: Int
    @Binding var request: Int?

    @Environment(\.colorScheme) private var scheme
    @State private var package: BREpubPackage?
    @State private var failed = false
    @State private var shown = false
    @State private var tapped: UUID?
    @State private var handle = BREPUBHandle()

    var body: some View {
        ZStack {
            if let package {
                BREPUBView(package: package, store: store, book: book, jump: jump,
                           dark: scheme == .dark, percent: fontSize / 18.0 * 100.0, handle: handle,
                           request: $request,
                           onFirst: { shown = true },
                           onChapter: { current = $0 },
                           onMarkTap: { tapped = $0 },
                           onHeads: { heads in useHeadings(heads) },
                           report: report)
                    .opacity(shown ? 1 : 0)
            }
            if failed {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.secondary)
                    Text("This book could not be opened.").font(.headline)
                    Text("The file may be damaged or protected.").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding()
            } else if !shown {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Opening book…").foregroundStyle(.secondary)
                }
            }
        }
        .confirmationDialog("Remove this bookmark?", isPresented: Binding(
            get: { tapped != nil }, set: { if !$0 { tapped = nil } }), titleVisibility: .visible) {
            Button("Remove bookmark", role: .destructive) {
                if let id = tapped {
                    store.deleteBookmark(id)
                    handle.run("brRemoveMark('\(id.uuidString)')")
                    Haptics.selection()
                }
                tapped = nil
            }
        }
        .task(id: book.id) {
            store.removeLegacyEPUBBookmarks(book.id)
            let url = store.fileURL(book)
            let loaded = await Task.detached(priority: .userInitiated) { BRTextLoader.epubPackage(url: url) }.value
            guard let loaded else { failed = true; return }
            let last = Double(max(loaded.spine.count - 1, 1))
            chapters = loaded.spine.enumerated().compactMap { index, item in
                item.title.map { BRChapter(title: $0, blockIndex: index, progress: Double(index) / last) }
            }
            package = loaded
            registerNavigation()
        }
    }

    /// Search, "go to a result" and "go to a bookmark" for the reading screen.
    private func registerNavigation() {
        let handle = handle
        nav.search = { query in
            guard let web = handle.web,
                  let encoded = try? JSONEncoder().encode(query),
                  let literal = String(data: encoded, encoding: .utf8),
                  let json = try? await web.evaluateJavaScript("brSearch(\(literal), 300)") as? String,
                  let data = json.data(using: .utf8),
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
            return list.compactMap { item -> BRSearchHit? in
                guard let chapter = item["chapter"] as? Int, let start = item["start"] as? Int,
                      let length = item["length"] as? Int, let snippet = item["snippet"] as? String else { return nil }
                let title = chapters.last(where: { $0.blockIndex <= chapter })?.title ?? "Chapter \(chapter + 1)"
                return BRSearchHit(title: title, snippet: snippet, place: .epub(chapter: chapter, start: start, length: length))
            }
        }
        nav.open = { hit in
            if case .epub(let chapter, let start, let length) = hit.place {
                handle.run("brShowHit(\(chapter), \(start), \(length))")
            }
        }
        nav.openMark = { mark in handle.run("brGoToMark('\(mark.id.uuidString)', \(mark.position))") }
        nav.removeMark = { mark in handle.run("brRemoveMark('\(mark.id.uuidString)')") }
    }

    /// Books whose table of contents is missing get their chapters from the headings found in the pages.
    private func useHeadings(_ heads: [(Int, String)]) {
        guard chapters.count < 2, let package else { return }
        let last = Double(max(package.spine.count - 1, 1))
        chapters = heads.map { BRChapter(title: $0.1, blockIndex: $0.0, progress: Double($0.0) / last) }
    }
}

private struct BREPUBView: UIViewRepresentable {
    let package: BREpubPackage
    let store: BRStore
    let book: BRBook
    let jump: BRBookmark?
    let dark: Bool
    let percent: Double
    let handle: BREPUBHandle
    @Binding var request: Int?
    let onFirst: () -> Void
    let onChapter: (Int) -> Void
    let onMarkTap: (UUID) -> Void
    let onHeads: ([(Int, String)]) -> Void
    let report: (Double, Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> BRWebView {
        let config = WKWebViewConfiguration()
        let schemeHandler = BREPUBSchemeHandler(zip: package.zip)
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "epub")
        let content = WKUserContentController()
        content.add(BRWeakScriptHandler(context.coordinator), name: "br")
        config.userContentController = content

        let web = BRWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.scrollView.contentInsetAdjustmentBehavior = .always   // full screen: keep text clear of the notch
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.navigationDelegate = context.coordinator
        web.onMark = { [weak coordinator = context.coordinator] color in coordinator?.mark(color) }
        context.coordinator.web = web
        context.coordinator.schemeHandler = schemeHandler
        handle.web = web
        if let url = URL(string: "epub://book/__reader.html") { web.load(URLRequest(url: url)) }
        return web
    }

    func updateUIView(_ web: BRWebView, context: Context) {
        let c = context.coordinator
        c.view = self
        if c.started, c.lastDark != dark || c.lastPercent != percent {
            c.lastDark = dark
            c.lastPercent = percent
            web.evaluateJavaScript("brSetTheme(\(dark), \(percent))", completionHandler: nil)
        }
        if let wanted = request {
            web.evaluateJavaScript("brGoToChapter(\(wanted))", completionHandler: nil)
            Task { @MainActor in request = nil }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var view: BREPUBView
        weak var web: BRWebView?
        var schemeHandler: BREPUBSchemeHandler?
        var started = false
        var lastDark = false
        var lastPercent = 100.0

        init(_ view: BREPUBView) {
            self.view = view
            self.lastDark = view.dark
            self.lastPercent = view.percent
        }

        // The page is ready: give it the book.
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !started else { return }
            started = true
            let spine: [[String: Any]] = view.package.spine.enumerated().map {
                ["path": $0.element.path, "title": $0.element.title ?? "", "index": $0.offset]
            }
            let marks: [[String: Any]] = view.store.payload.bookmarks
                .filter { $0.bookID == view.book.id && $0.web == true }
                .map { ["id": $0.id.uuidString, "chapter": $0.position, "start": $0.location,
                        "length": $0.length, "color": $0.color.rawValue] }
            var options: [String: Any] = ["spine": spine, "marks": marks, "dark": view.dark, "percent": view.percent]
            if let jump = view.jump {
                options["jumpMark"] = ["id": jump.id.uuidString, "chapter": jump.position]
                options["restore"] = ["chapter": jump.position, "frac": 0.0]
            } else {
                let p = view.book.position
                options["restore"] = ["chapter": p / 1000, "frac": Double(p % 1000) / 999.0]
            }
            if let data = try? JSONSerialization.data(withJSONObject: options),
               let json = String(data: data, encoding: .utf8) {
                webView.evaluateJavaScript("brStart(\(json))", completionHandler: nil)
            }
        }

        // Nothing but the book itself may load in this view.
        func webView(_ webView: WKWebView, decidePolicy navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(navigationAction.request.url?.scheme == "epub" ? .allow : .cancel)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "first":
                view.onFirst()
            case "progress":
                let chapter = body["chapter"] as? Int ?? 0
                let frac = body["frac"] as? Double ?? 0
                let progress = body["progress"] as? Double ?? 0
                view.onChapter(chapter)
                view.report(progress, chapter * 1000 + min(Int(frac * 999), 999))
            case "ready":
                let raw = body["heads"] as? [[String: Any]] ?? []
                let heads: [(Int, String)] = raw.compactMap {
                    guard let index = $0["index"] as? Int, let title = $0["title"] as? String else { return nil }
                    return (index, title)
                }
                view.onHeads(heads)
            case "markTap":
                if let id = (body["id"] as? String).flatMap(UUID.init(uuidString:)) { view.onMarkTap(id) }
            case "link":
                if let text = body["url"] as? String, let url = URL(string: text) { UIApplication.shared.open(url) }
            default:
                break
            }
        }

        /// Marks the selected words in the chosen colour.
        func mark(_ color: BRMarkColor) {
            guard let web else { return }
            Task { @MainActor in
                guard let json = try? await web.evaluateJavaScript("brSelection()") as? String,
                      let data = json.data(using: .utf8),
                      let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let chapter = info["chapter"] as? Int, let start = info["start"] as? Int,
                      let length = info["length"] as? Int else { return }
                let text = (info["text"] as? String) ?? ""
                let count = Double(max(view.package.spine.count - 1, 1))
                var mark = BRBookmark(bookID: view.book.id, color: color,
                                      snippet: String(BRFormat.clean(text).prefix(140)),
                                      position: chapter, location: start, length: length,
                                      progress: Double(chapter) / count)
                mark.web = true
                for old in view.store.addBookmark(mark) { view.handle.run("brRemoveMark('\(old.id.uuidString)')") }
                let payload: [String: Any] = ["id": mark.id.uuidString, "chapter": chapter, "start": start,
                                              "length": length, "color": color.rawValue]
                if let data = try? JSONSerialization.data(withJSONObject: payload),
                   let json = String(data: data, encoding: .utf8) {
                    view.handle.run("brAddMark(\(json)); brClearSelection()")
                }
                Haptics.adding()
            }
        }
    }
}
