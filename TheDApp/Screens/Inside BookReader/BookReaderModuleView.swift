//
//  BookReaderModuleView.swift
//  TheDApp
//
//  Book Reader home (list of libraries), create / edit library, importing, and the library screen.
//  Same look as the Projects screen: custom header, cards, big buttons at the bottom.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Header (same as the other modules)

struct BRHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var icon: String = AppModule.bookReader.icon
    var color: Color = AppModule.bookReader.color
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .accessibilityLabel("Back")

            Image(systemName: icon).foregroundStyle(color)

            Text(title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)

            Spacer()
            trailing()
        }
        .font(.title3)
        .padding()
        .background(.bar)
    }
}

extension BRHeader where Trailing == EmptyView {
    init(title: String, icon: String = AppModule.bookReader.icon, color: Color = AppModule.bookReader.color) {
        self.init(title: title, icon: icon, color: color) { EmptyView() }
    }
}

// MARK: - Module home

private enum BRSheet: Identifiable {
    case create
    case edit(BRLibrary)
    case choose

    var id: String {
        switch self {
        case .create: return "create"
        case .edit(let l): return "edit-\(l.id)"
        case .choose: return "choose"
        }
    }
}

struct BookReaderModuleView: View {
    @State private var store = BRStore()
    @State private var router = BRRouter.shared

    @State private var sheet: BRSheet?
    @State private var showPicker = false
    @State private var staged: [URL] = []
    @State private var message: String?
    @State private var libraryToDelete: BRLibrary?

    @State private var openLibrary: BRID?
    @State private var autoOpenBook: UUID?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BRHeader(title: "Book Reader")

                if store.libraries.isEmpty {
                    BGEmptyState(icon: "books.vertical", title: "No libraries yet",
                                 message: "Create a library, then import PDF, TXT, EPUB or DOC books into it.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(store.libraries) { lib in
                                Button { openLibrary = BRID(id: lib.id) } label: { card(lib) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                }

                VStack(spacing: 10) {
                    BGPrimaryButton(title: "Create Library", icon: "plus") { sheet = .create }
                    BGSecondaryButton(title: "Import Books", icon: "square.and.arrow.down") { showPicker = true }
                }
                .padding()
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $openLibrary) { route in
                BRLibraryScreen(store: store, libraryID: route.id, autoOpen: $autoOpenBook)
            }
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: BRKind.pickerTypes,
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let files = BRStore.stage(urls)
            if files.isEmpty { message = "None of the selected files can be opened. Choose PDF, TXT, EPUB, DOC or DOCX."; return }
            staged = files
            sheet = store.libraries.isEmpty ? .create : .choose
        }
        .sheet(item: $sheet, onDismiss: { }) { which in
            switch which {
            case .create:
                BRLibraryForm(store: store, existing: nil) { id in
                    if !staged.isEmpty { finishImport(into: id) }
                }
            case .edit(let lib):
                BRLibraryForm(store: store, existing: lib) { _ in }
            case .choose:
                BRChooseLibrarySheet(store: store, count: staged.count) { choice in
                    switch choice {
                    case .library(let id): sheet = nil; finishImport(into: id)
                    case .createNew: sheet = .create
                    }
                }
            }
        }
        .alert("Book Reader", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { }
        } message: { Text(message ?? "") }
        .confirmationDialog("Delete this library and all its books?", isPresented: Binding(
            get: { libraryToDelete != nil }, set: { if !$0 { libraryToDelete = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let l = libraryToDelete { store.deleteLibrary(l.id); Haptics.wrong() }
                libraryToDelete = nil
            }
        }
        .onAppear { consumeLink() }
        .onChange(of: router.pendingBookID) { _, _ in consumeLink() }
    }

    private func card(_ lib: BRLibrary) -> some View {
        let count = store.books(in: lib.id).count
        return BGCard(icon: lib.symbol, color: lib.genre.color, title: lib.name,
                      subtitle: "\(lib.genre.title) · \(count) book\(count == 1 ? "" : "s")",
                      actions: [
                        BGAction(title: "Edit", icon: "pencil") { sheet = .edit(lib) },
                        BGAction(title: "Delete", icon: "trash", role: .destructive) { libraryToDelete = lib }
                      ],
                      showsChevron: false, tint: lib.genre.color)
    }

    private func finishImport(into id: UUID) {
        let added = store.importStaged(staged, into: id)
        staged = []
        Haptics.adding(); Sounds.adding()
        message = added == 0 ? "No books could be imported." : "Imported \(added) book\(added == 1 ? "" : "s")."
    }

    /// A tap on the widget: open the library and then the book straight away.
    private func consumeLink() {
        router.pendingOpenModule = false
        guard let id = router.pendingBookID else { return }
        router.pendingBookID = nil
        guard let book = store.book(id) else { return }
        autoOpenBook = book.id
        openLibrary = BRID(id: book.libraryID)
    }
}

// MARK: - Choose where to import

private enum BRChoice { case library(UUID), createNew }

private struct BRChooseLibrarySheet: View {
    let store: BRStore
    let count: Int
    let onChoose: (BRChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    BGSectionTitle(text: "Import \(count) file\(count == 1 ? "" : "s") into…")
                    ForEach(store.libraries) { lib in
                        Button { onChoose(.library(lib.id)) } label: {
                            BGCard(icon: lib.symbol, color: lib.genre.color, title: lib.name,
                                   subtitle: lib.genre.title, showsChevron: true, tint: lib.genre.color)
                        }
                        .buttonStyle(.plain)
                    }
                    BGSecondaryButton(title: "Create new library", icon: "plus") { onChoose(.createNew) }
                        .padding(.top, 6)
                }
                .padding()
            }
            .navigationTitle("Choose Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Create / edit a library

private struct BRLibraryForm: View {
    let store: BRStore
    let existing: BRLibrary?
    let onDone: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var symbol: String
    @State private var genre: BRGenre

    init(store: BRStore, existing: BRLibrary?, onDone: @escaping (UUID) -> Void) {
        self.store = store
        self.existing = existing
        self.onDone = onDone
        _name = State(initialValue: existing?.name ?? "")
        _symbol = State(initialValue: existing?.symbol ?? "books.vertical.fill")
        _genre = State(initialValue: existing?.genre ?? .fiction)
    }

    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField("e.g. Bedtime stories", text: $name) }
                Section("Genre") {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(BRGenre.allCases) { g in
                            Button { genre = g; Haptics.selection() } label: {
                                Text(g.title)
                                    .font(.footnote.weight(.semibold))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(genre == g ? Color.white : g.color)
                                    .background(genre == g ? g.color : g.color.opacity(0.15), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Symbol") { SymbolPicker(selection: $symbol) }
            }
            .navigationTitle(existing == nil ? "Create Library" : "Edit Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Create" : "Save") {
                        let n = name.trimmingCharacters(in: .whitespaces)
                        if let existing {
                            store.updateLibrary(existing.id, name: n, symbol: symbol, genre: genre)
                            onDone(existing.id)
                        } else {
                            onDone(store.createLibrary(name: n, symbol: symbol, genre: genre))
                        }
                        Haptics.adding(); Sounds.adding()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
        }
    }
}

// MARK: - Inside a library

struct BRLibraryScreen: View {
    let store: BRStore
    let libraryID: UUID
    @Binding var autoOpen: UUID?

    @Environment(\.dismiss) private var dismiss
    @State private var openBook: BRReadRoute?
    @State private var bookmarksOf: BRBook?
    @State private var showPicker = false
    @State private var message: String?
    @State private var renaming: BRBook?
    @State private var newTitle = ""
    @State private var bookToDelete: BRBook?

    private var library: BRLibrary? { store.library(libraryID) }

    var body: some View {
        let books = store.books(in: libraryID)
        let genreColor = library?.genre.color ?? .indigo

        VStack(spacing: 0) {
            BRHeader(title: library?.name ?? "Library", icon: library?.symbol ?? "books.vertical.fill", color: genreColor)

            if books.isEmpty {
                BGEmptyState(icon: "book.closed", title: "No books here",
                             message: "Import PDF, TXT, EPUB or DOC files from the Files app.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(books) { book in
                            Button { openBook = BRReadRoute(id: book.id) } label: { bookCard(book, genreColor) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    .animation(.default, value: books.map(\.id))
                }
            }

            BGPrimaryButton(title: "Import Books", icon: "square.and.arrow.down") { showPicker = true }
                .padding()
        }
        .background(genreColor.opacity(0.10).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $openBook) { route in
            BRReaderScreen(store: store, bookID: route.id, jump: route.jump)
        }
        .onAppear {
            if let id = autoOpen { autoOpen = nil; openBook = BRReadRoute(id: id) }
            if library == nil { dismiss() }
        }
        .sheet(item: $bookmarksOf) { book in
            BRBookmarksSheet(store: store, book: book) { mark in
                bookmarksOf = nil
                // Let the sheet close first, then open the book at the bookmark.
                Task {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    openBook = BRReadRoute(id: book.id, jump: mark.id)
                }
            }
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: BRKind.pickerTypes,
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let files = BRStore.stage(urls)
            let added = files.isEmpty ? 0 : store.importStaged(files, into: libraryID)
            if added > 0 { Haptics.adding(); Sounds.adding() }
            message = added == 0 ? "None of the selected files can be opened. Choose PDF, TXT, EPUB, DOC or DOCX."
                                 : "Imported \(added) book\(added == 1 ? "" : "s")."
        }
        .alert("Book Reader", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { }
        } message: { Text(message ?? "") }
        .alert("Rename book", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Book name", text: $newTitle)
            Button("Save") {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                if let b = renaming, !t.isEmpty { store.rename(b.id, to: t) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete this book?", isPresented: Binding(
            get: { bookToDelete != nil }, set: { if !$0 { bookToDelete = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let b = bookToDelete { store.deleteBook(b.id); Haptics.wrong() }
                bookToDelete = nil
            }
        }
    }

    private func bookCard(_ book: BRBook, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: book.kind.icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 6) {
                Text(book.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                Text("\(book.kind.title) · \(BRFormat.size(book.size))")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ProgressView(value: book.progress).tint(color)
                    Text(BRFormat.percent(book.progress))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            VStack(spacing: 0) {
                Button { Haptics.selection(); store.toggleStar(book.id) } label: {
                    Image(systemName: book.starred ? "star.fill" : "star")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(book.starred ? Color.yellow : Color.secondary)
                        .frame(width: 44, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(book.starred ? "Remove from top" : "Start: keep at the top")

                Menu {
                    Button(book.starred ? "Unstar" : "Star", systemImage: book.starred ? "star.slash" : "star") {
                        store.toggleStar(book.id)
                    }
                    if book.kind != .doc {
                        Button("Bookmarks (\(store.bookmarks(for: book.id).count))", systemImage: "bookmark") {
                            bookmarksOf = book
                        }
                    }
                    Button("Rename", systemImage: "pencil") { newTitle = book.title; renaming = book }
                    Button("Delete", systemImage: "trash", role: .destructive) { bookToDelete = book }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 40)
                        .contentShape(Rectangle())
                }
            }
            .padding(.trailing, -8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}


// MARK: - Bookmarks of a book

struct BRBookmarksSheet: View {
    let store: BRStore
    let book: BRBook
    let onOpen: (BRBookmark) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let marks = store.bookmarks(for: book.id)

        NavigationStack {
            Group {
                if marks.isEmpty {
                    BGEmptyState(icon: "bookmark", title: "No bookmarks yet",
                                 message: book.kind == .pdf
                                 ? "While reading, select text and tap the bookmark button, and pick a colour."
                                 : "While reading, select some text and choose Bookmark from the menu, then pick a colour.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            BGSectionTitle(text: "Tap a bookmark to go there. Your reading progress stays where it is.")
                            ForEach(marks) { mark in
                                Button { Haptics.selection(); onOpen(mark) } label: {
                                    BGCard(icon: "bookmark.fill", color: mark.color.color,
                                           title: mark.snippet.isEmpty ? "Bookmark" : mark.snippet,
                                           subtitle: detail(mark), actions: [
                                            BGAction(title: "Delete", icon: "trash", role: .destructive) {
                                                store.deleteBookmark(mark.id)
                                            }
                                           ], showsChevron: false, tint: mark.color.color)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func detail(_ mark: BRBookmark) -> String {
        let place = book.kind == .pdf ? "Page \(mark.position + 1)" : "At \(BRFormat.percent(mark.progress))"
        return "\(place) · \(mark.createdAt.formatted(date: .abbreviated, time: .shortened))"
    }
}
