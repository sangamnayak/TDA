//
//  BRReaders.swift
//  TheDApp
//
//  The reading screen. Every book scrolls continuously, top to bottom, with no page turning.
//  PDF: PDFKit in continuous vertical mode. TXT / EPUB / DOCX: one long scrolling text. DOC: web view.
//  Light / dark mode and a full-screen mode (no buttons, scrolling only).
//

import SwiftUI
import PDFKit
import WebKit

struct BRReaderScreen: View {
    let store: BRStore
    let bookID: UUID

    @Environment(\.dismiss) private var dismiss
    @AppStorage("brFontSize") private var fontSize = 18.0
    @AppStorage("brTheme") private var theme = "system"     // system, light, dark
    @State private var immersive = false

    private var book: BRBook? { store.book(bookID) }

    private var scheme: ColorScheme? {
        switch theme {
        case "light": return .light
        case "dark":  return .dark
        default:      return nil
        }
    }

    private var themeIcon: String {
        switch theme {
        case "light": return "sun.max.fill"
        case "dark":  return "moon.fill"
        default:      return "circle.lefthalf.filled"
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if !immersive {
                    header
                    HStack(spacing: 8) {
                        ProgressView(value: book?.progress ?? 0)
                            .progressViewStyle(.linear)
                            .tint(.indigo)
                        Text(BRFormat.percent(book?.progress ?? 0))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                }

                if let book {
                    switch book.kind {
                    case .pdf:
                        BRDarkAware { BRPDFReader(store: store, book: book) }
                    case .txt, .epub, .docx:
                        BRTextReader(store: store, book: book, fontSize: fontSize)
                    case .doc:
                        BRDarkAware { BRWebReader(store: store, book: book) }
                    }
                } else {
                    Spacer()
                    Text("This book is no longer available.").foregroundStyle(.secondary)
                    Spacer()
                }
            }

            if immersive {
                // Full screen: no buttons except this one. Scrolling still works.
                Button {
                    Haptics.selection()
                    withAnimation { immersive = false }
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .opacity(0.7)
                .padding(10)
                .accessibilityLabel("Exit full screen")
            }
        }
        .overlay(alignment: .bottom) {
            if immersive {
                ProgressView(value: book?.progress ?? 0)
                    .progressViewStyle(.linear)
                    .tint(.indigo)
                    .allowsHitTesting(false)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .background(BRPopLock(locked: immersive))
        .preferredColorScheme(scheme)
        .statusBarHidden(immersive)
        .persistentSystemOverlays(immersive ? .hidden : .automatic)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: immersive) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onAppear { store.markOpened(bookID) }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            store.flush()
            store.publishWidget()
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Text(book?.title ?? "Book")
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()

            Menu {
                Picker("Appearance", selection: $theme) {
                    Label("Match phone", systemImage: "circle.lefthalf.filled").tag("system")
                    Label("Light", systemImage: "sun.max").tag("light")
                    Label("Dark", systemImage: "moon").tag("dark")
                }
            } label: {
                Image(systemName: themeIcon)
            }
            .accessibilityLabel("Light or dark")

            if book?.kind == .txt || book?.kind == .epub || book?.kind == .docx {
                Button { fontSize = max(12, fontSize - 2) } label: { Image(systemName: "textformat.size.smaller") }
                    .accessibilityLabel("Smaller text")
                Button { fontSize = min(34, fontSize + 2) } label: { Image(systemName: "textformat.size.larger") }
                    .accessibilityLabel("Larger text")
            }

            Button {
                Haptics.selection()
                withAnimation { immersive = true }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .accessibilityLabel("Full screen")
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }
}

/// In dark mode the PDF (and .doc) pages are inverted, so white paper becomes dark.
private struct BRDarkAware<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        if scheme == .dark {
            content().colorInvert()
        } else {
            content()
        }
    }
}

/// While full screen is on, the swipe-from-the-edge "go back" gesture is turned off so nothing leaves by accident.
private struct BRPopLock: UIViewControllerRepresentable {
    let locked: Bool

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ vc: UIViewController, context: Context) {
        let locked = locked
        vc.navigationController?.interactivePopGestureRecognizer?.isEnabled = !locked
        // The navigation controller is sometimes not attached yet on the first pass.
        Task { @MainActor [weak vc] in
            vc?.navigationController?.interactivePopGestureRecognizer?.isEnabled = !locked
        }
    }

    static func dismantleUIViewController(_ vc: UIViewController, coordinator: ()) {
        vc.navigationController?.interactivePopGestureRecognizer?.isEnabled = true
    }
}

// MARK: - Text books (TXT, EPUB, DOCX)

private struct BRTextReader: View {
    let store: BRStore
    let book: BRBook
    let fontSize: Double

    @State private var blocks: [BRBlock] = []
    @State private var loading = true
    @State private var top: Int?
    @State private var restored = false

    var body: some View {
        Group {
            if loading {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView()
                    Text("Opening book…").foregroundStyle(.secondary)
                    Spacer()
                }
            } else if blocks.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.secondary)
                    Text("This book has no readable text.").font(.headline)
                    Text("It may be protected, damaged or made only of images.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: fontSize * 0.8) {
                        ForEach(blocks) { block in
                            BRBlockView(block: block, fontSize: fontSize).id(block.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .scrollPosition(id: $top, anchor: .top)
                .onChange(of: top) { _, newValue in
                    guard restored, let newValue else { return }
                    let last = max(blocks.count - 1, 1)
                    store.setProgress(book.id, progress: Double(newValue) / Double(last), position: newValue)
                }
            }
        }
        .task(id: book.id) {
            let url = store.fileURL(book)
            let kind = book.kind
            let saved = book.position
            let loaded = await Task.detached(priority: .userInitiated) {
                BRTextLoader.blocks(url: url, kind: kind)
            }.value
            blocks = loaded
            loading = false
            if !loaded.isEmpty {
                top = min(saved, loaded.count - 1)
                // Let the first layout happen before progress starts being recorded.
                try? await Task.sleep(nanoseconds: 400_000_000)
                restored = true
            }
        }
    }
}

/// One heading, paragraph, image or rule, laid out the way the book wrote it.
private struct BRBlockView: View {
    let block: BRBlock
    let fontSize: Double

    var body: some View {
        content
            .padding(.leading, block.indented ? 20 : 0)
            .padding(.top, block.chapterStart && block.id > 0 ? fontSize * 2 : 0)
    }

    private var textAlignment: TextAlignment {
        switch block.align {
        case .leading:  return .leading
        case .center:   return .center
        case .trailing: return .trailing
        }
    }

    private var frameAlignment: Alignment {
        switch block.align {
        case .leading:  return .leading
        case .center:   return .center
        case .trailing: return .trailing
        }
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        for run in block.runs {
            var piece = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { piece.inlinePresentationIntent = intent }
            out += piece
        }
        return out
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
        case .rule:
            Divider().padding(.vertical, 8)
        case .image(let data):
            if let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            }
        case .heading(let level):
            let scale = [1.7, 1.45, 1.25, 1.12, 1.0, 1.0][min(max(level, 1), 6) - 1]
            Text(attributed)
                .font(.system(size: fontSize * scale, weight: .bold, design: .serif))
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
                .padding(.top, fontSize * 0.4)
        case .paragraph:
            Text(attributed)
                .font(.system(size: fontSize, design: .serif))
                .lineSpacing(fontSize * 0.35)
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
    }
}

// MARK: - PDF

private struct BRPDFReader: UIViewRepresentable {
    let store: BRStore
    let book: BRBook

    func makeCoordinator() -> Coordinator { Coordinator(store: store, bookID: book.id) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.displaysPageBreaks = true
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: store.fileURL(book))

        if let doc = view.document, book.position > 0, book.position < doc.pageCount,
           let page = doc.page(at: book.position) {
            view.go(to: page)
        }
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}

    static func dismantleUIView(_ uiView: PDFView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject {
        let store: BRStore
        let bookID: UUID
        private var observer: NSObjectProtocol?

        init(store: BRStore, bookID: UUID) {
            self.store = store
            self.bookID = bookID
        }

        func attach(to view: PDFView) {
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged, object: view, queue: .main
            ) { [weak self, weak view] _ in
                MainActor.assumeIsolated {
                    guard let self, let view, let doc = view.document,
                          let page = view.currentPage else { return }
                    let index = doc.index(for: page)
                    let last = max(doc.pageCount - 1, 1)
                    self.store.setProgress(self.bookID, progress: Double(index) / Double(last), position: index)
                }
            }
        }

        func detach() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}

// MARK: - Legacy .doc (shown by the system web view)

private struct BRWebReader: UIViewRepresentable {
    let store: BRStore
    let book: BRBook

    func makeCoordinator() -> Coordinator { Coordinator(store: store, bookID: book.id, startAt: book.progress) }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero)
        web.navigationDelegate = context.coordinator
        context.coordinator.watch(web.scrollView)
        let url = store.fileURL(book)
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let store: BRStore
        let bookID: UUID
        let startAt: Double
        private var observation: NSKeyValueObservation?
        private var ready = false

        init(store: BRStore, bookID: UUID, startAt: Double) {
            self.store = store
            self.bookID = bookID
            self.startAt = startAt
        }

        func watch(_ scroll: UIScrollView) {
            observation = scroll.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                MainActor.assumeIsolated {
                    guard let self, self.ready else { return }
                    let range = scroll.contentSize.height - scroll.bounds.height
                    guard range > 0 else { return }
                    let progress = min(max(scroll.contentOffset.y / range, 0), 1)
                    self.store.setProgress(self.bookID, progress: progress, position: 0)
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let scroll = webView.scrollView
            let range = scroll.contentSize.height - scroll.bounds.height
            if range > 0, startAt > 0 {
                scroll.setContentOffset(CGPoint(x: 0, y: range * startAt), animated: false)
            }
            ready = true
        }
    }
}
