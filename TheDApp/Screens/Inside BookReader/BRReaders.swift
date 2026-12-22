//
//  BRReaders.swift
//  TheDApp
//
//  The reading screen. Every book scrolls continuously, top to bottom, with no page turning.
//  PDF: PDFKit in continuous vertical mode. TXT / EPUB / DOCX: one long scrolling text. DOC: web view.
//  Light / dark mode, a full-screen mode (no buttons, scrolling only) and coloured bookmarks.
//

import SwiftUI
import PDFKit
import WebKit

/// Lets the reading screen reach the PDF view (to read what is selected).
final class BRPDFHandle {
    weak var view: PDFView?
}

struct BRReaderScreen: View {
    let store: BRStore
    let bookID: UUID
    let jumpID: UUID?

    @Environment(\.dismiss) private var dismiss
    @AppStorage("brFontSize") private var fontSize = 18.0
    @AppStorage("brTheme") private var theme = "system"     // system, light, dark
    @State private var immersive = false
    @State private var showOptions = false
    @State private var showChapters = false
    @State private var showSearch = false
    @State private var nav = BRReaderHandle()
    @State private var quietUntil = Date.distantPast

    // Chapters (table of contents) of text books
    @State private var chapters: [BRChapter] = []
    @State private var currentBlock = 0
    @State private var scrollRequest: Int?

    /// True when the book was opened from a bookmark: the saved reading progress must not move.
    @State private var browsing: Bool
    @State private var asked = false
    @State private var askChange = false
    @State private var moved = (progress: 0.0, position: 0)
    @State private var pdfHandle = BRPDFHandle()

    init(store: BRStore, bookID: UUID, jump: UUID? = nil) {
        self.store = store
        self.bookID = bookID
        self.jumpID = jump
        _browsing = State(initialValue: jump != nil)
    }

    private var book: BRBook? { store.book(bookID) }
    private var jumpMark: BRBookmark? { jumpID.flatMap { store.bookmark($0) } }

    private var scheme: ColorScheme? {
        switch theme {
        case "light": return .light
        case "dark":  return .dark
        default:      return nil
        }
    }

    private var isTextBook: Bool { book?.kind == .txt || book?.kind == .epub || book?.kind == .docx }

    /// The chapter being read now.
    private var currentChapterTitle: String? {
        chapters.last(where: { $0.blockIndex <= currentBlock })?.title
    }

    var body: some View {
        GeometryReader { geo in
            content(insets: immersive ? geo.safeAreaInsets : EdgeInsets())
        }
    }

    private func content(insets: EdgeInsets) -> some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if !immersive {
                    header
                    VStack(spacing: 2) {
                        HStack(spacing: 8) {
                            ProgressView(value: book?.progress ?? 0)
                                .progressViewStyle(.linear)
                                .tint(.indigo)
                            Text(BRFormat.percent(book?.progress ?? 0))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if browsing {
                            Text("You are away from your reading place. Your reading progress is not changing.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                }

                if let book {
                    switch book.kind {
                    case .pdf:
                        BRDarkAware {
                            BRPDFReader(store: store, book: book, jump: jumpMark, handle: pdfHandle, nav: nav, report: report)
                        }
                    case .epub:
                        BRWebEPUBReader(store: store, book: book, fontSize: fontSize, jump: jumpMark, report: report, nav: nav,
                                        chapters: $chapters, current: $currentBlock, request: $scrollRequest)
                    case .txt, .docx:
                        BRTextReader(store: store, book: book, fontSize: fontSize, jump: jumpMark, report: report, nav: nav,
                                     chapters: $chapters, current: $currentBlock, request: $scrollRequest)
                    case .doc:
                        BRDarkAware { BRWebReader(store: store, book: book, report: report) }
                    }
                } else {
                    Spacer()
                    Text("This book is no longer available.").foregroundStyle(.secondary)
                    Spacer()
                }
            }
            // In full screen the reading area covers the whole screen, notch and home bar included.
            .ignoresSafeArea(.container, edges: immersive ? .all : [])
            .environment(\.brSafeInsets, insets)

            if immersive {
                // Full screen: no progress, no buttons except these. Scrolling and marking text still work.
                VStack(spacing: 10) {
                    floatingButton("arrow.down.right.and.arrow.up.left", label: "Exit full screen") {
                        Haptics.selection()
                        withAnimation { immersive = false }
                    }
                    if book?.kind == .pdf {
                        Menu { pdfMarkMenu } label: { floatingIcon("bookmark.fill") }
                            .accessibilityLabel("Bookmark")
                    }
                }
                .opacity(0.75)
                .padding(10)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .background(BRPopLock(locked: immersive))
        .preferredColorScheme(scheme)
        .statusBarHidden(immersive)
        .persistentSystemOverlays(immersive ? .hidden : .automatic)
        .toolbar(.hidden, for: .navigationBar)
        .alert("Change reading progress?", isPresented: $askChange) {
            Button("Update to here") {
                browsing = false
                store.setProgress(bookID, progress: moved.progress, position: moved.position)
            }
            Button("Keep my place", role: .cancel) { }
        } message: {
            Text("You opened a bookmark and moved away from it. Your saved reading progress is still where you left it. Move it to this place?")
        }
        .sheet(isPresented: $showChapters) {
            if let book {
                BRContentsSheet(store: store, book: book, chapters: chapters, currentBlock: currentBlock,
                                onChapter: { chapter in
                                    showChapters = false
                                    scrollRequest = chapter.blockIndex
                                },
                                onMark: { mark in
                                    showChapters = false
                                    openMark(mark)
                                },
                                onDelete: { mark in
                                    store.deleteBookmark(mark.id)
                                    nav.removeMark?(mark)
                                })
            }
        }
        .sheet(isPresented: $showSearch) {
            BRSearchSheet(nav: nav) { hit in
                showSearch = false
                openHit(hit)
            }
        }
        .onChange(of: immersive) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onAppear { store.markOpened(bookID) }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            store.flush()
            store.publishWidget()
        }
    }

    // MARK: Progress

    /// Every reader reports where it is. After a bookmark was opened, the saved progress is left alone
    /// and the reader is asked once whether it should move.
    private func report(_ progress: Double, _ position: Int) {
        if browsing {
            moved = (progress, position)
            if !asked && Date() >= quietUntil {
                asked = true
                askChange = true
            }
        } else {
            store.setProgress(bookID, progress: progress, position: position)
        }
    }

    // MARK: Going to a bookmark or a search result

    /// Goes there without touching the saved reading progress. Scrolling away afterwards asks about it.
    private func openMark(_ mark: BRBookmark) {
        browsing = true
        asked = false
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            quietUntil = Date().addingTimeInterval(1.5)
            nav.openMark?(mark)
        }
    }

    private func openHit(_ hit: BRSearchHit) {
        browsing = true
        asked = false
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            quietUntil = Date().addingTimeInterval(1.5)
            nav.open?(hit)
        }
    }

    // MARK: Pieces

    private func floatingIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(width: 40, height: 40)
            .background(.ultraThinMaterial, in: Circle())
    }

    private func floatingButton(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { floatingIcon(name) }
            .accessibilityLabel(label)
    }

    @ViewBuilder
    private var pdfMarkMenu: some View {
        Section("Bookmark the selected text, or this page") {
            ForEach(BRMarkColor.allCases) { c in
                Button("\(c.emoji) \(c.title)") { addPDFBookmark(c) }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            VStack(alignment: .leading, spacing: 1) {
                Text(book?.title ?? "Book")
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                if isTextBook, let chapter = currentChapterTitle {
                    Text(chapter)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if book?.kind == .pdf {
                Menu { pdfMarkMenu } label: { Image(systemName: "bookmark.fill") }
                    .accessibilityLabel("Bookmark")
            }

            if book?.kind != .doc {
                Button {
                    Haptics.selection()
                    showChapters = true
                } label: {
                    Image(systemName: "list.bullet")
                }
                .accessibilityLabel("Chapters and bookmarks")

                Button {
                    Haptics.selection()
                    showSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search")
            }

            Button {
                showOptions = true
            } label: {
                Image(systemName: "textformat.size")
            }
            .accessibilityLabel("Text and appearance")
            .popover(isPresented: $showOptions) { optionsPanel }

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

    /// Light / dark and text size.
    private var optionsPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Appearance").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Picker("Appearance", selection: $theme) {
                Text("Phone").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.segmented)

            if isTextBook {
                Text("Text size").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Image(systemName: "textformat.size.smaller")
                    Slider(value: $fontSize, in: 12...34, step: 1)
                    Image(systemName: "textformat.size.larger")
                }
            }
        }
        .padding(20)
        .frame(width: 300)
        .presentationCompactAdaptation(.popover)
    }

    // MARK: PDF bookmarks

    /// Marks the selected text (with a coloured highlight), or the page being read when nothing is selected.
    private func addPDFBookmark(_ color: BRMarkColor) {
        guard let view = pdfHandle.view, let doc = view.document else { return }
        var rects: [[Double]] = []
        var snippet = ""
        var pageIndex = 0

        if let selection = view.currentSelection,
           let text = selection.string,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = selection.selectionsByLine()
            if let page = lines.first?.pages.first {
                pageIndex = doc.index(for: page)
                for line in lines where line.pages.contains(page) {
                    let b = line.bounds(for: page)
                    if !b.isEmpty { rects.append([Double(b.origin.x), Double(b.origin.y), Double(b.width), Double(b.height)]) }
                }
            } else if let page = view.currentPage {
                pageIndex = doc.index(for: page)
            }
            snippet = String(BRFormat.clean(text).prefix(140))
        } else if let page = view.currentPage {
            pageIndex = doc.index(for: page)
            snippet = "Page \(pageIndex + 1)"
        }

        let mark = BRBookmark(bookID: bookID, color: color, snippet: snippet, position: pageIndex,
                              rects: rects, progress: Double(pageIndex) / Double(max(doc.pageCount - 1, 1)))
        for old in store.addBookmark(mark) { BRPDFHighlight.remove(old, from: doc, view: nil) }
        BRPDFHighlight.apply(mark, to: doc, view: view)
        view.clearSelection()
        Haptics.adding()
    }
}

/// In dark mode the PDF (and .doc) pages are inverted, so white paper becomes dark.
private struct BRDarkAware<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        // The colour behind the pages is drawn outside the inverted view, so it stays dark in dark mode.
        Group {
            if scheme == .dark {
                content().colorInvert()
            } else {
                content()
            }
        }
        .background(scheme == .dark ? Color(.systemBackground) : Color(.secondarySystemBackground))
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

extension BRFormat {
    /// One line of text: line breaks and repeated spaces become single spaces.
    static func clean(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }
}

// MARK: - Text books (TXT, EPUB, DOCX)

private struct BRTextReader: View {
    let store: BRStore
    let book: BRBook
    let fontSize: Double
    let jump: BRBookmark?
    let report: (Double, Int) -> Void
    let nav: BRReaderHandle
    @Binding var chapters: [BRChapter]
    @Binding var current: Int
    @Binding var request: Int?

    @Environment(\.brSafeInsets) private var safeInsets
    @State private var blocks: [BRBlock] = []
    @State private var loading = true
    @State private var top: Int?
    @State private var restored = false

    var body: some View {
        let marks = Dictionary(grouping: store.payload.bookmarks.filter { $0.bookID == book.id }, by: \.position)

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
                    LazyVStack(alignment: .leading, spacing: fontSize * 0.6) {
                        ForEach(blocks) { block in
                            BRBlockView(block: block, fontSize: fontSize, marks: marks[block.id] ?? [],
                                        onMark: { range, color, text in addMark(block, range, color, text) },
                                        onRemove: { id in store.deleteBookmark(id); Haptics.selection() })
                            .id(block.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.leading, 22 + safeInsets.leading)
                    .padding(.trailing, 22 + safeInsets.trailing)
                    .padding(.top, 24 + safeInsets.top)
                    .padding(.bottom, 24 + safeInsets.bottom)
                }
                .scrollPosition(id: $top, anchor: .top)
                .onChange(of: request) { _, wanted in
                    guard let wanted else { return }
                    top = min(max(wanted, 0), blocks.count - 1)
                    request = nil
                }
                .onChange(of: top) { _, newValue in
                    if let newValue { current = newValue }
                    guard restored, let newValue else { return }
                    let last = max(blocks.count - 1, 1)
                    report(Double(newValue) / Double(last), newValue)
                }
            }
        }
        .task(id: book.id) {
            let url = store.fileURL(book)
            let kind = book.kind
            let start = jump?.position ?? book.position
            let loaded = await Task.detached(priority: .userInitiated) {
                BRTextLoader.load(url: url, kind: kind)
            }.value
            blocks = loaded.blocks
            chapters = loaded.chapters
            loading = false
            let all = loaded.blocks, chapterList = loaded.chapters
            nav.search = { query in
                await Task.detached(priority: .userInitiated) {
                    BRBlockSearch.run(query: query, blocks: all, chapters: chapterList)
                }.value
            }
            nav.open = { hit in
                if case .block(let index) = hit.place { top = min(index, max(all.count - 1, 0)) }
            }
            nav.openMark = { mark in top = min(mark.position, max(all.count - 1, 0)) }
            if !loaded.blocks.isEmpty {
                top = min(start, loaded.blocks.count - 1)
                current = top ?? 0
                // Let the first layout happen before moving is reported as reading.
                try? await Task.sleep(nanoseconds: 600_000_000)
                restored = true
            }
        }
    }

    private func addMark(_ block: BRBlock, _ range: NSRange, _ color: BRMarkColor, _ text: String) {
        let last = max(blocks.count - 1, 1)
        store.addBookmark(BRBookmark(bookID: book.id, color: color,
                                     snippet: String(BRFormat.clean(text).prefix(140)),
                                     position: block.id, location: range.location, length: range.length,
                                     progress: Double(block.id) / Double(last)))
        Haptics.adding()
    }
}

/// One heading, paragraph, image or rule, laid out the way the book wrote it.
private struct BRBlockView: View {
    let block: BRBlock
    let fontSize: Double
    let marks: [BRBookmark]
    let onMark: (NSRange, BRMarkColor, String) -> Void
    let onRemove: (UUID) -> Void

    var body: some View {
        content
            .padding(.leading, block.indented ? 20 : 0)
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
        case .chapter(let title):
            // The break between two chapters: a divider with an ornament, and the title when needed.
            VStack(spacing: fontSize * 0.9) {
                HStack(spacing: 12) {
                    Rectangle().fill(Color.secondary.opacity(0.35)).frame(height: 1)
                    Image(systemName: "diamond.fill")
                        .font(.system(size: fontSize * 0.5))
                        .foregroundStyle(.secondary)
                    Rectangle().fill(Color.secondary.opacity(0.35)).frame(height: 1)
                }
                if let title {
                    Text(title)
                        .font(.system(size: fontSize * 1.5, weight: .bold, design: .serif))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, fontSize * 3)
            .padding(.bottom, fontSize * 0.8)
        case .heading(let level):
            let scale = [1.7, 1.45, 1.25, 1.12, 1.0, 1.0][min(max(level, 1), 6) - 1]
            BRTextView(runs: block.runs, size: fontSize * scale, heading: true, align: block.align,
                       marks: marks, onMark: onMark, onRemove: onRemove)
                .padding(.top, fontSize * 0.4)
        case .paragraph:
            BRTextView(runs: block.runs, size: fontSize, heading: false, align: block.align,
                       marks: marks, onMark: onMark, onRemove: onRemove)
        }
    }
}

/// Selectable text. Selecting words shows "Bookmark" in the menu, with a choice of colour.
private struct BRTextView: UIViewRepresentable {
    let runs: [BRRun]
    let size: Double
    let heading: Bool
    let align: BRAlign
    let marks: [BRBookmark]
    let onMark: (NSRange, BRMarkColor, String) -> Void
    let onRemove: (UUID) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.delegate = context.coordinator

        // Tapping marked text offers "Remove bookmark".
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)
        let menu = UIEditMenuInteraction(delegate: context.coordinator)
        tv.addInteraction(menu)
        context.coordinator.menuInteraction = menu
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.onMark = onMark
        context.coordinator.onRemove = onRemove
        context.coordinator.marks = marks
        // Only rebuild the text when something changed, so a selection is not lost while scrolling.
        var hasher = Hasher()
        hasher.combine(runs)
        hasher.combine(size)
        hasher.combine(heading)
        hasher.combine(align)
        for m in marks { hasher.combine(m.id); hasher.combine(m.color) }
        let key = hasher.finalize()
        if context.coordinator.key != key {
            context.coordinator.key = key
            tv.attributedText = attributed()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fit = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fit.height))
    }

    private func attributed() -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        switch align {
        case .leading:  paragraph.alignment = .natural
        case .center:   paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        case .justified:
            paragraph.alignment = .justified
            paragraph.hyphenationFactor = 0.9
        }
        paragraph.lineSpacing = heading ? 2 : size * 0.35

        let out = NSMutableAttributedString()
        for run in runs {
            out.append(NSAttributedString(string: run.text, attributes: [
                .font: BRTextView.font(size: size, bold: run.bold || heading, italic: run.italic),
                .foregroundColor: UIColor.label,
                .paragraphStyle: paragraph
            ]))
        }
        for m in marks {
            let start = min(max(m.location, 0), out.length)
            let length = min(m.length, out.length - start)
            if length > 0 {
                out.addAttribute(.backgroundColor, value: m.color.ui.withAlphaComponent(0.45),
                                 range: NSRange(location: start, length: length))
            }
        }
        return out
    }

    private static func font(size: Double, bold: Bool, italic: Bool) -> UIFont {
        let base = UIFont.systemFont(ofSize: size).fontDescriptor
        var descriptor = base.withDesign(.serif) ?? base
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        if !traits.isEmpty, let withTraits = descriptor.withSymbolicTraits(traits) { descriptor = withTraits }
        return UIFont(descriptor: descriptor, size: size)
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate, UIEditMenuInteractionDelegate {
        var key = 0
        var onMark: ((NSRange, BRMarkColor, String) -> Void)?
        var onRemove: ((UUID) -> Void)?
        var marks: [BRBookmark] = []
        var menuInteraction: UIEditMenuInteraction?
        private var hitMarks: [BRBookmark] = []

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let tv = gesture.view as? UITextView, !marks.isEmpty, tv.textStorage.length > 0 else { return }
            let point = gesture.location(in: tv)
            let layout = tv.layoutManager
            let container = tv.textContainer
            var fraction: CGFloat = 0
            let index = layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: &fraction)
            guard index < tv.textStorage.length else { return }
            // The tap must really be on the text, not on empty space beside it.
            let glyph = layout.glyphIndexForCharacter(at: index)
            let box = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
            guard box.insetBy(dx: -6, dy: -6).contains(point) else { return }
            let hits = marks.filter { index >= $0.location && index < $0.location + $0.length }
            guard !hits.isEmpty else { return }
            hitMarks = hits
            menuInteraction?.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
        }

        func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                                 suggestedActions: [UIMenuElement]) -> UIMenu? {
            let single = hitMarks.count == 1
            let actions: [UIAction] = hitMarks.map { mark in
                UIAction(title: single ? "Remove bookmark" : "Remove \(mark.color.emoji) \(String(mark.snippet.prefix(20)))",
                         image: UIImage(systemName: "bookmark.slash"), attributes: .destructive) { [weak self] _ in
                    self?.onRemove?(mark.id)
                }
            }
            return UIMenu(children: actions)
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return UIMenu(children: suggestedActions) }
            let text = (textView.text as NSString).substring(with: range)
            let actions: [UIAction] = BRMarkColor.allCases.map { color in
                UIAction(title: "\(color.emoji) \(color.title)") { [weak self, weak textView] _ in
                    self?.onMark?(range, color, text)
                    textView?.selectedRange = NSRange(location: 0, length: 0)
                }
            }
            var items: [UIMenuElement] = [UIMenu(title: "Bookmark", image: UIImage(systemName: "bookmark.fill"),
                                                 children: actions)]
            items.append(contentsOf: suggestedActions)
            return UIMenu(children: items)
        }
    }
}

// MARK: - PDF

enum BRPDFHighlight {
    /// Draws a bookmark's coloured highlight on its page (page-only bookmarks have no rectangles).
    static func apply(_ mark: BRBookmark, to doc: PDFDocument, view: PDFView?) {
        guard !mark.rects.isEmpty, mark.position < doc.pageCount, let page = doc.page(at: mark.position) else { return }
        for r in mark.rects where r.count == 4 {
            let b = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
            let annotation = PDFAnnotation(bounds: b, forType: .highlight, withProperties: nil)
            annotation.color = mark.color.ui.withAlphaComponent(0.45)
            annotation.quadrilateralPoints = [
                NSValue(cgPoint: CGPoint(x: 0, y: b.height)), NSValue(cgPoint: CGPoint(x: b.width, y: b.height)),
                NSValue(cgPoint: .zero), NSValue(cgPoint: CGPoint(x: b.width, y: 0))
            ]
            page.addAnnotation(annotation)
        }
        view?.annotationsChanged(on: page)
    }

    /// Takes a bookmark's highlight off its page.
    static func remove(_ mark: BRBookmark, from doc: PDFDocument, view: PDFView?) {
        guard mark.position < doc.pageCount, let page = doc.page(at: mark.position) else { return }
        for r in mark.rects where r.count == 4 {
            for annotation in page.annotations where annotation.type?.contains("Highlight") == true {
                let b = annotation.bounds
                if abs(b.origin.x - r[0]) < 0.5, abs(b.origin.y - r[1]) < 0.5,
                   abs(b.width - r[2]) < 0.5, abs(b.height - r[3]) < 0.5 {
                    page.removeAnnotation(annotation)
                }
            }
        }
        view?.annotationsChanged(on: page)
    }
}

private struct BRPDFReader: UIViewRepresentable {
    let store: BRStore
    let book: BRBook
    let jump: BRBookmark?
    let handle: BRPDFHandle
    let nav: BRReaderHandle
    let report: (Double, Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(report: report, store: store, bookID: book.id) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.displaysPageBreaks = true
        view.backgroundColor = .clear      // the screen draws the colour behind the pages (see BRDarkAware)
        let doc = PDFDocument(url: store.fileURL(book))
        view.document = doc
        handle.view = view

        if let doc {
            for mark in store.payload.bookmarks where mark.bookID == book.id {
                BRPDFHighlight.apply(mark, to: doc, view: nil)
            }
            let startPage = jump?.position ?? book.position
            if startPage > 0 || jump != nil, startPage < doc.pageCount, let page = doc.page(at: startPage) {
                let target: CGRect? = jump?.rects.first.flatMap {
                    $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil
                }
                let go = { [weak view] in
                    guard let view else { return }
                    if let target { view.go(to: target, on: page) } else { view.go(to: page) }
                }
                go()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: go)
            }
        }
        context.coordinator.attach(to: view)

        // Search, bookmarks list and full screen: the pages reach under the notch and the home bar.
        if let scroll = view.subviews.compactMap({ $0 as? UIScrollView }).first {
            scroll.contentInsetAdjustmentBehavior = .always
        }
        let fileURL = store.fileURL(book)
        nav.search = { query in
            await Task.detached(priority: .userInitiated) { BRPDFSearch.run(url: fileURL, query: query) }.value
        }
        nav.open = { [weak view] hit in
            guard let view, let doc = view.document, case .pdf(let index, let r) = hit.place,
                  r.count == 4, let page = doc.page(at: index) else { return }
            let rect = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
            view.go(to: rect.insetBy(dx: 0, dy: -80), on: page)
            if let selection = page.selection(for: rect) {
                selection.color = .systemYellow
                view.highlightedSelections = [selection]
            }
        }
        nav.openMark = { [weak view] mark in
            guard let view, let doc = view.document, mark.position < doc.pageCount,
                  let page = doc.page(at: mark.position) else { return }
            if let r = mark.rects.first, r.count == 4 {
                view.go(to: CGRect(x: r[0], y: r[1], width: r[2], height: r[3]).insetBy(dx: 0, dy: -80), on: page)
            } else {
                view.go(to: page)
            }
        }
        nav.removeMark = { [weak view] mark in
            guard let view, let doc = view.document else { return }
            BRPDFHighlight.remove(mark, from: doc, view: view)
        }

        // Tapping a highlight offers "Remove bookmark".
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        let menu = UIEditMenuInteraction(delegate: context.coordinator)
        view.addInteraction(menu)
        context.coordinator.menuInteraction = menu
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        context.coordinator.report = report
    }

    static func dismantleUIView(_ uiView: PDFView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate, UIEditMenuInteractionDelegate {
        var report: (Double, Int) -> Void
        let store: BRStore
        let bookID: UUID
        var menuInteraction: UIEditMenuInteraction?
        private var hitMarks: [BRBookmark] = []
        private weak var pdfView: PDFView?
        private var observer: NSObjectProtocol?
        private var enabled = false

        init(report: @escaping (Double, Int) -> Void, store: BRStore, bookID: UUID) {
            self.report = report
            self.store = store
            self.bookID = bookID
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PDFView, let doc = view.document else { return }
            let point = gesture.location(in: view)
            guard let page = view.page(for: point, nearest: false) else { return }
            let onPage = view.convert(point, to: page)
            let index = doc.index(for: page)
            let hits = store.bookmarks(for: bookID).filter { mark in
                mark.position == index && mark.rects.contains { r in
                    r.count == 4 && CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
                        .insetBy(dx: -2, dy: -2).contains(onPage)
                }
            }
            guard !hits.isEmpty else { return }
            hitMarks = hits
            menuInteraction?.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
        }

        func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                                 suggestedActions: [UIMenuElement]) -> UIMenu? {
            let single = hitMarks.count == 1
            let actions: [UIAction] = hitMarks.map { mark in
                UIAction(title: single ? "Remove bookmark" : "Remove \(mark.color.emoji) \(String(mark.snippet.prefix(20)))",
                         image: UIImage(systemName: "bookmark.slash"), attributes: .destructive) { [weak self] _ in
                    guard let self else { return }
                    self.store.deleteBookmark(mark.id)
                    if let view = self.pdfView, let doc = view.document {
                        BRPDFHighlight.remove(mark, from: doc, view: view)
                    }
                    Haptics.selection()
                }
            }
            return UIMenu(children: actions)
        }

        func attach(to view: PDFView) {
            pdfView = view
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged, object: view, queue: .main
            ) { [weak self, weak view] _ in
                MainActor.assumeIsolated {
                    guard let self, self.enabled, let view, let doc = view.document,
                          let page = view.currentPage else { return }
                    let index = doc.index(for: page)
                    let last = max(doc.pageCount - 1, 1)
                    self.report(Double(index) / Double(last), index)
                }
            }
            // Moving to the starting place is not "reading": wait until it has settled.
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 700_000_000)
                self?.enabled = true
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
    let report: (Double, Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(report: report, startAt: book.progress) }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero)
        web.navigationDelegate = context.coordinator
        context.coordinator.watch(web.scrollView)
        let url = store.fileURL(book)
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.report = report
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var report: (Double, Int) -> Void
        let startAt: Double
        private var observation: NSKeyValueObservation?
        private var ready = false

        init(report: @escaping (Double, Int) -> Void, startAt: Double) {
            self.report = report
            self.startAt = startAt
        }

        func watch(_ scroll: UIScrollView) {
            observation = scroll.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                MainActor.assumeIsolated {
                    guard let self, self.ready else { return }
                    let range = scroll.contentSize.height - scroll.bounds.height
                    guard range > 0 else { return }
                    let progress = min(max(scroll.contentOffset.y / range, 0), 1)
                    self.report(progress, 0)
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
