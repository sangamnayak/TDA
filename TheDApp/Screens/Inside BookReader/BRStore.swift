//
//  BRStore.swift
//  TheDApp
//
//  Keeps the libraries and books. The book files are copied into the app's own folder.
//  The library list is plain JSON. It also tells the home-screen widget which book is being read.
//

import SwiftUI
import WidgetKit

/// What the widget needs to know about the book being read. The widget has its own copy of this type.
struct BRFeed: Codable {
    var id: String
    var title: String
    var library: String
    var kind: String
    var progress: Double
    var r: Double
    var g: Double
    var b: Double
}

enum BRPaths {
    static let widgetKind = "BookReaderWidget"
    static let feedName = "bookreader-widget.json"

    static var folder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("BookReader", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var dataURL: URL { folder.appendingPathComponent("library.json") }

    static var feedURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetShare.appGroup)?
            .appendingPathComponent(feedName)
    }

    /// Erases every book and library (used when the account is erased).
    static func erase() {
        try? FileManager.default.removeItem(at: folder)
        if let feedURL { try? FileManager.default.removeItem(at: feedURL) }
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}

/// A link from the widget (TDA://book/<id>) waits here until the Book Reader opens it.
@Observable
final class BRRouter {
    static let shared = BRRouter()
    var pendingBookID: UUID?
    var pendingOpenModule = false

    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "tda" else { return }
        switch url.host?.lowercased() {
        case "book":
            if let id = UUID(uuidString: url.lastPathComponent) { pendingBookID = id }
            pendingOpenModule = true
        case "books":
            pendingOpenModule = true
        default:
            break
        }
    }
}

@Observable
final class BRStore {
    private(set) var payload: BRPayload
    @ObservationIgnored private var lastSave = Date.distantPast
    @ObservationIgnored private var dirty = false

    init() {
        if let data = try? Data(contentsOf: BRPaths.dataURL),
           let saved = try? JSONDecoder().decode(BRPayload.self, from: data) {
            payload = saved
        } else {
            payload = BRPayload()
        }
    }

    var libraries: [BRLibrary] { payload.libraries }

    func library(_ id: UUID) -> BRLibrary? { payload.libraries.first { $0.id == id } }
    func book(_ id: UUID) -> BRBook? { payload.books.first { $0.id == id } }

    /// Starred first, then the most recently read, then the newest.
    func books(in library: UUID) -> [BRBook] {
        payload.books.filter { $0.libraryID == library }.sorted { a, b in
            if a.starred != b.starred { return a.starred }
            let x = a.lastReadAt ?? .distantPast, y = b.lastReadAt ?? .distantPast
            if x != y { return x > y }
            return a.addedAt > b.addedAt
        }
    }

    func fileURL(_ book: BRBook) -> URL { BRPaths.folder.appendingPathComponent(book.fileName) }

    // MARK: Saving

    private func save() {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: BRPaths.dataURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        lastSave = Date()
        dirty = false
    }

    /// Writes any reading progress that has not been saved yet.
    func flush() { if dirty { save() } }

    // MARK: Libraries

    @discardableResult
    func createLibrary(name: String, symbol: String, genre: BRGenre) -> UUID {
        let lib = BRLibrary(name: name, symbol: symbol, genre: genre)
        payload.libraries.append(lib)
        save()
        return lib.id
    }

    func updateLibrary(_ id: UUID, name: String, symbol: String, genre: BRGenre) {
        guard let i = payload.libraries.firstIndex(where: { $0.id == id }) else { return }
        payload.libraries[i].name = name
        payload.libraries[i].symbol = symbol
        payload.libraries[i].genre = genre
        save()
        publishWidget()
    }

    func deleteLibrary(_ id: UUID) {
        for b in payload.books where b.libraryID == id { try? FileManager.default.removeItem(at: fileURL(b)) }
        let gone = Set(payload.books.filter { $0.libraryID == id }.map(\.id))
        payload.bookmarks.removeAll { gone.contains($0.bookID) }
        payload.books.removeAll { $0.libraryID == id }
        payload.libraries.removeAll { $0.id == id }
        save()
        publishWidget()
    }

    // MARK: Importing

    /// Copies the picked files into a temporary folder right away, while the picker still allows access.
    /// Files that are not PDF, TXT, EPUB, DOC or DOCX are left out.
    static func stage(_ urls: [URL]) -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BookReaderInbox-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var staged: [URL] = []
        for url in urls {
            guard BRKind(fileExtension: url.pathExtension) != nil else { continue }
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            let target = dir.appendingPathComponent(url.lastPathComponent)
            if (try? FileManager.default.copyItem(at: url, to: target)) != nil { staged.append(target) }
        }
        return staged
    }

    /// Moves staged files into the app and the library. Returns how many books were added.
    @discardableResult
    func importStaged(_ urls: [URL], into library: UUID) -> Int {
        var added = 0
        for url in urls {
            guard let kind = BRKind(fileExtension: url.pathExtension) else { continue }
            let fileName = "\(UUID().uuidString).\(url.pathExtension.lowercased())"
            let target = BRPaths.folder.appendingPathComponent(fileName)
            do {
                try FileManager.default.moveItem(at: url, to: target)
            } catch {
                continue
            }
            let size = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? Int64) ?? 0
            payload.books.append(BRBook(libraryID: library,
                                        title: url.deletingPathExtension().lastPathComponent,
                                        fileName: fileName, kind: kind, size: size))
            added += 1
        }
        if added > 0 { save() }
        return added
    }

    // MARK: Books

    func toggleStar(_ id: UUID) {
        guard let i = payload.books.firstIndex(where: { $0.id == id }) else { return }
        payload.books[i].starred.toggle()
        save()
    }

    func rename(_ id: UUID, to title: String) {
        guard let i = payload.books.firstIndex(where: { $0.id == id }) else { return }
        payload.books[i].title = title
        save()
        publishWidget()
    }

    func deleteBook(_ id: UUID) {
        if let b = book(id) { try? FileManager.default.removeItem(at: fileURL(b)) }
        payload.books.removeAll { $0.id == id }
        payload.bookmarks.removeAll { $0.bookID == id }
        save()
        publishWidget()
    }

    /// Called when a book is opened: it becomes the book the widget continues.
    func markOpened(_ id: UUID) {
        guard let i = payload.books.firstIndex(where: { $0.id == id }) else { return }
        payload.books[i].lastReadAt = Date()
        save()
        publishWidget()
    }

    /// Reading progress. It is kept in memory straight away and written to disk every few seconds.
    func setProgress(_ id: UUID, progress: Double, position: Int) {
        guard let i = payload.books.firstIndex(where: { $0.id == id }) else { return }
        payload.books[i].progress = min(max(progress, 0), 1)
        payload.books[i].position = position
        payload.books[i].lastReadAt = Date()
        dirty = true
        if Date().timeIntervalSince(lastSave) > 3 { save() }
    }

    // MARK: Bookmarks

    /// In book order.
    func bookmarks(for bookID: UUID) -> [BRBookmark] {
        payload.bookmarks.filter { $0.bookID == bookID }
            .sorted { ($0.position, $0.location) < ($1.position, $1.location) }
    }

    /// EPUB books used to be shown another way. Bookmarks made then cannot be placed in the new view.
    func removeLegacyEPUBBookmarks(_ bookID: UUID) {
        let before = payload.bookmarks.count
        payload.bookmarks.removeAll { $0.bookID == bookID && $0.web != true }
        if payload.bookmarks.count != before { save() }
    }

    func bookmark(_ id: UUID) -> BRBookmark? { payload.bookmarks.first { $0.id == id } }

    /// Adds a bookmark. If the same place was already marked (even in another colour), the old mark is
    /// replaced. The replaced bookmarks are returned.
    @discardableResult
    func addBookmark(_ mark: BRBookmark) -> [BRBookmark] {
        let replaced = payload.bookmarks.filter { $0.bookID == mark.bookID && BRStore.replaces(mark, $0) }
        let ids = Set(replaced.map(\.id))
        payload.bookmarks.removeAll { ids.contains($0.id) }
        payload.bookmarks.append(mark)
        save()
        return replaced
    }

    /// True when `new` marks (nearly) all of what `old` marks.
    private static func replaces(_ new: BRBookmark, _ old: BRBookmark) -> Bool {
        guard new.position == old.position else { return false }

        if new.rects.isEmpty || old.rects.isEmpty {
            guard new.rects.isEmpty && old.rects.isEmpty else { return false }
            // The whole page, marked again.
            if new.length == 0 && old.length == 0 { return true }
            // Text: how much of the old characters does the new range cover?
            guard old.length > 0 else { return false }
            let low = max(new.location, old.location)
            let high = min(new.location + new.length, old.location + old.length)
            return Double(max(high - low, 0)) >= 0.8 * Double(old.length)
        }

        // PDF lines: how much of the old area does the new one cover?
        func rect(_ r: [Double]) -> CGRect? { r.count == 4 ? CGRect(x: r[0], y: r[1], width: r[2], height: r[3]) : nil }
        let olds = old.rects.compactMap(rect), news = new.rects.compactMap(rect)
        let total = olds.reduce(0.0) { $0 + Double($1.width * $1.height) }
        guard total > 0 else { return false }
        var shared = 0.0
        for o in olds {
            for n in news {
                let i = o.intersection(n)
                if !i.isNull { shared += Double(i.width * i.height) }
            }
        }
        return shared >= 0.8 * total
    }

    func deleteBookmark(_ id: UUID) {
        payload.bookmarks.removeAll { $0.id == id }
        save()
    }

    // MARK: Widget

    /// The book being read: the one opened most recently.
    var currentBook: BRBook? {
        payload.books.filter { $0.lastReadAt != nil }.max { ($0.lastReadAt ?? .distantPast) < ($1.lastReadAt ?? .distantPast) }
    }

    func publishWidget() {
        guard let url = BRPaths.feedURL else { return }
        guard let book = currentBook, let lib = library(book.libraryID) else {
            try? FileManager.default.removeItem(at: url)
            WidgetCenter.shared.reloadTimelines(ofKind: BRPaths.widgetKind)
            return
        }
        let c = lib.genre.rgb
        let feed = BRFeed(id: book.id.uuidString, title: book.title, library: lib.name, kind: book.kind.title,
                          progress: book.progress, r: c.r, g: c.g, b: c.b)
        if let data = try? JSONEncoder().encode(feed) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        WidgetCenter.shared.reloadTimelines(ofKind: BRPaths.widgetKind)
    }
}
