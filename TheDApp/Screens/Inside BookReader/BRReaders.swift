//
//  BRReaders.swift
//  TheDApp
//
//  The reading screen. Every book scrolls continuously, top to bottom, with no page turning.
//  PDF: PDFKit in continuous vertical mode. TXT / EPUB / DOCX: one long scrolling text. DOC: web view.
//

import SwiftUI
import PDFKit
import WebKit

struct BRReaderScreen: View {
    let store: BRStore
    let bookID: UUID

    @Environment(\.dismiss) private var dismiss
    @AppStorage("brFontSize") private var fontSize = 18.0

    private var book: BRBook? { store.book(bookID) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ProgressView(value: book?.progress ?? 0)
                .progressViewStyle(.linear)
                .tint(.indigo)

            if let book {
                switch book.kind {
                case .pdf:
                    BRPDFReader(store: store, book: book)
                case .txt, .epub, .docx:
                    BRTextReader(store: store, book: book, fontSize: fontSize)
                case .doc:
                    BRWebReader(store: store, book: book)
                }
            } else {
                Spacer()
                Text("This book is no longer available.").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { store.markOpened(bookID) }
        .onDisappear {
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

            if let book {
                Text(BRFormat.percent(book.progress))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if book?.kind == .txt || book?.kind == .epub || book?.kind == .docx {
                Button { fontSize = max(12, fontSize - 2) } label: { Image(systemName: "textformat.size.smaller") }
                    .accessibilityLabel("Smaller text")
                Button { fontSize = min(34, fontSize + 2) } label: { Image(systemName: "textformat.size.larger") }
                    .accessibilityLabel("Larger text")
            }
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }
}

// MARK: - Text books (TXT, EPUB, DOCX)

private struct BRTextReader: View {
    let store: BRStore
    let book: BRBook
    let fontSize: Double

    @State private var paragraphs: [String] = []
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
            } else if paragraphs.isEmpty {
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
                        ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, text in
                            Text(text)
                                .font(.system(size: fontSize, design: .serif))
                                .lineSpacing(fontSize * 0.35)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(index)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .scrollPosition(id: $top, anchor: .top)
                .onChange(of: top) { _, newValue in
                    guard restored, let newValue else { return }
                    let last = max(paragraphs.count - 1, 1)
                    store.setProgress(book.id, progress: Double(newValue) / Double(last), position: newValue)
                }
            }
        }
        .task(id: book.id) {
            let url = store.fileURL(book)
            let kind = book.kind
            let saved = book.position
            let loaded = await Task.detached(priority: .userInitiated) {
                BRTextLoader.paragraphs(url: url, kind: kind)
            }.value
            paragraphs = loaded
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
