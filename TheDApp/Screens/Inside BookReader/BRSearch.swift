//
//  BRSearch.swift
//  TheDApp
//
//  Search inside a book, and the "Contents" sheet (chapters and bookmarks) of the reading screen.
//

import SwiftUI
import PDFKit

// MARK: - Results

nonisolated struct BRSearchHit: Identifiable {
    nonisolated enum Place {
        case block(Int)                                   // TXT / DOCX: the block
        case epub(chapter: Int, start: Int, length: Int)  // EPUB: chapter and the characters in it
        case pdf(page: Int, rect: [Double])               // PDF: page and the rectangle of the words
    }

    let id = UUID()
    var title: String       // chapter or page
    var snippet: String     // the words around the match
    var place: Place
}

/// Each reader tells the reading screen how to search it, how to go to a result and how to go to a bookmark.
final class BRReaderHandle {
    var search: ((String) async -> [BRSearchHit])?
    var open: ((BRSearchHit) -> Void)?
    var openMark: ((BRBookmark) -> Void)?
    var removeMark: ((BRBookmark) -> Void)?
}

// MARK: - Searching text

nonisolated enum BRBlockSearch {
    static func run(query: String, blocks: [BRBlock], chapters: [BRChapter]) -> [BRSearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        var hits: [BRSearchHit] = []
        for block in blocks {
            let text = block.runs.map(\.text).joined()
            var from = text.startIndex
            var perBlock = 0
            while from < text.endIndex,
                  let r = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive], range: from..<text.endIndex) {
                let before = text[..<r.lowerBound].suffix(45)
                let after = text[r.upperBound...].prefix(70)
                let snippet = BRFormatText.clean(String(before) + String(text[r]) + String(after))
                let title = chapters.last(where: { $0.blockIndex <= block.id })?.title ?? "In the book"
                hits.append(BRSearchHit(title: title, snippet: snippet, place: .block(block.id)))
                if hits.count >= 300 { return hits }
                perBlock += 1
                if perBlock >= 6 { break }
                from = r.upperBound
            }
        }
        return hits
    }
}

nonisolated enum BRPDFSearch {
    /// Runs on its own copy of the PDF, so the page on screen is not disturbed.
    static func run(url: URL, query: String) -> [BRSearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2, let doc = PDFDocument(url: url) else { return [] }
        var hits: [BRSearchHit] = []
        for selection in doc.findString(q, withOptions: [.caseInsensitive, .diacriticInsensitive]).prefix(300) {
            guard let page = selection.pages.first else { continue }
            let b = selection.bounds(for: page)
            var line = selection.string ?? q
            if let wide = selection.copy() as? PDFSelection {
                wide.extendForLineBoundaries()
                line = wide.string ?? line
            }
            hits.append(BRSearchHit(title: "Page \(doc.index(for: page) + 1)", snippet: BRFormatText.clean(line),
                                    place: .pdf(page: doc.index(for: page),
                                                rect: [Double(b.origin.x), Double(b.origin.y), Double(b.width), Double(b.height)])))
        }
        return hits
    }
}

// MARK: - Search sheet

struct BRSearchSheet: View {
    let nav: BRReaderHandle
    let onOpen: (BRSearchHit) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var hits: [BRSearchHit] = []
    @State private var searching = false
    @State private var searched = false
    @FocusState private var focused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search in this book", text: $query)
                        .submitLabel(.search)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { run() }
                    if !query.isEmpty {
                        Button {
                            query = ""; hits = []; searched = false
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Clear")
                    }
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                .padding([.horizontal, .top])

                if searching {
                    ProgressView().padding(.top, 40)
                    Spacer()
                } else if searched && hits.isEmpty {
                    BGEmptyState(icon: "magnifyingglass", title: "No results",
                                 message: "Nothing found for \"\(trimmed)\". Try a different word.")
                } else if hits.isEmpty {
                    BGEmptyState(icon: "text.magnifyingglass", title: "Search the book",
                                 message: "Type a word or a few words and tap Search on the keyboard.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            BGSectionTitle(text: hits.count >= 300 ? "First 300 results" : "\(hits.count) result\(hits.count == 1 ? "" : "s")")
                            ForEach(hits) { hit in
                                Button { Haptics.selection(); onOpen(hit) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(hit.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                                        Text(styled(hit.snippet)).font(.subheadline).multilineTextAlignment(.leading)
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                    .scrollDismissesKeyboard(.immediately)
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .onAppear { focused = true }
    }

    private func run() {
        let q = trimmed
        guard q.count >= 2 else { return }
        focused = false
        searching = true
        Task {
            let found = await nav.search?(q) ?? []
            hits = found
            searching = false
            searched = true
        }
    }

    /// The snippet with the searched words in bold.
    private func styled(_ snippet: String) -> AttributedString {
        var text = AttributedString(snippet)
        let q = trimmed
        guard !q.isEmpty else { return text }
        var from = text.startIndex
        while from < text.endIndex,
              let r = text[from...].range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[r].inlinePresentationIntent = .stronglyEmphasized
            from = r.upperBound
        }
        return text
    }
}

// MARK: - Contents: chapters and bookmarks

struct BRContentsSheet: View {
    let store: BRStore
    let book: BRBook
    let chapters: [BRChapter]
    let currentBlock: Int
    let onChapter: (BRChapter) -> Void
    let onMark: (BRBookmark) -> Void
    let onDelete: (BRBookmark) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tab: Int

    init(store: BRStore, book: BRBook, chapters: [BRChapter], currentBlock: Int,
         onChapter: @escaping (BRChapter) -> Void, onMark: @escaping (BRBookmark) -> Void,
         onDelete: @escaping (BRBookmark) -> Void) {
        self.store = store
        self.book = book
        self.chapters = chapters
        self.currentBlock = currentBlock
        self.onChapter = onChapter
        self.onMark = onMark
        self.onDelete = onDelete
        _tab = State(initialValue: chapters.isEmpty ? 1 : 0)
    }

    private var currentID: Int? { chapters.last(where: { $0.blockIndex <= currentBlock })?.blockIndex }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !chapters.isEmpty {
                    Picker("Contents", selection: $tab) {
                        Text("Chapters").tag(0)
                        Text("Bookmarks").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding([.horizontal, .top])
                }
                if tab == 0 && !chapters.isEmpty { chaptersList } else { bookmarksList }
            }
            .navigationTitle(chapters.isEmpty ? "Bookmarks" : "Contents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var chaptersList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array(chapters.enumerated()), id: \.element.id) { index, chapter in
                        let isCurrent = chapter.blockIndex == currentID
                        Button { Haptics.selection(); onChapter(chapter) } label: {
                            HStack(spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(isCurrent ? Color.white : Color.indigo)
                                    .frame(width: 34, height: 34)
                                    .background(isCurrent ? Color.indigo : Color.indigo.opacity(0.15), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(chapter.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                                    Text(isCurrent ? "You are here" : BRFormat.percent(chapter.progress))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(isCurrent ? Color.indigo.opacity(0.15) : Color(.secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .id(chapter.id)
                    }
                }
                .padding()
            }
            .onAppear { if let id = currentID { proxy.scrollTo(id, anchor: .center) } }
        }
    }

    private var bookmarksList: some View {
        let marks = store.bookmarks(for: book.id)
        return Group {
            if marks.isEmpty {
                BGEmptyState(icon: "bookmark", title: "No bookmarks yet",
                             message: book.kind == .pdf
                             ? "Select text and tap the bookmark button at the top, then pick a colour."
                             : "Select some words and choose Bookmark from the menu, then pick a colour.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        BGSectionTitle(text: "Tap a bookmark to go there. Your reading progress stays where it is.")
                        ForEach(marks) { mark in
                            Button { Haptics.selection(); onMark(mark) } label: {
                                BGCard(icon: "bookmark.fill", color: mark.color.color,
                                       title: mark.snippet.isEmpty ? "Bookmark" : mark.snippet,
                                       subtitle: detail(mark),
                                       actions: [BGAction(title: "Delete", icon: "trash", role: .destructive) { onDelete(mark) }],
                                       showsChevron: false, tint: mark.color.color)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
        }
    }

    private func detail(_ mark: BRBookmark) -> String {
        let place = book.kind == .pdf ? "Page \(mark.position + 1)" : "At \(BRFormat.percent(mark.progress))"
        return "\(place) · \(mark.createdAt.formatted(date: .abbreviated, time: .shortened))"
    }
}

// MARK: - Room for the notch and home bar in full screen

private struct BRSafeInsetsKey: EnvironmentKey {
    static let defaultValue = EdgeInsets()
}

extension EnvironmentValues {
    /// In full screen the reading area covers the whole screen: readers keep their text clear of the notch with this.
    var brSafeInsets: EdgeInsets {
        get { self[BRSafeInsetsKey.self] }
        set { self[BRSafeInsetsKey.self] = newValue }
    }
}
