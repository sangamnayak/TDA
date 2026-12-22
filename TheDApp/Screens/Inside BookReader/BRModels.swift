//
//  BRModels.swift
//  TheDApp
//
//  Book Reader: libraries (name, symbol, genre) that hold books (PDF, TXT, EPUB, DOC, DOCX).
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Genre (each one has its own colour)

enum BRGenre: String, Codable, CaseIterable, Identifiable {
    case fiction, fantasy, scifi, mystery, romance, history, biography, selfHelp
    case science, technology, business, children, poetry, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fiction:    return "Fiction"
        case .fantasy:    return "Fantasy"
        case .scifi:      return "Sci-Fi"
        case .mystery:    return "Mystery"
        case .romance:    return "Romance"
        case .history:    return "History"
        case .biography:  return "Biography"
        case .selfHelp:   return "Self-help"
        case .science:    return "Science"
        case .technology: return "Technology"
        case .business:   return "Business"
        case .children:   return "Children"
        case .poetry:     return "Poetry"
        case .other:      return "Other"
        }
    }

    /// Red, green, blue (0...1). Also sent to the home-screen widget.
    var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .fiction:    return (0.35, 0.45, 0.85)
        case .fantasy:    return (0.60, 0.35, 0.85)
        case .scifi:      return (0.10, 0.65, 0.80)
        case .mystery:    return (0.30, 0.32, 0.45)
        case .romance:    return (0.90, 0.35, 0.55)
        case .history:    return (0.65, 0.45, 0.25)
        case .biography:  return (0.85, 0.60, 0.20)
        case .selfHelp:   return (0.95, 0.50, 0.25)
        case .science:    return (0.20, 0.70, 0.50)
        case .technology: return (0.20, 0.55, 0.95)
        case .business:   return (0.15, 0.55, 0.45)
        case .children:   return (0.95, 0.75, 0.20)
        case .poetry:     return (0.80, 0.45, 0.75)
        case .other:      return (0.50, 0.55, 0.60)
        }
    }

    var color: Color { Color(red: rgb.r, green: rgb.g, blue: rgb.b) }
}

// MARK: - File kinds

enum BRKind: String, Codable, CaseIterable {
    case pdf, txt, epub, docx, doc

    init?(fileExtension: String) {
        switch fileExtension.lowercased() {
        case "pdf":           self = .pdf
        case "txt", "text":   self = .txt
        case "epub":          self = .epub
        case "docx":          self = .docx
        case "doc":           self = .doc
        default:              return nil
        }
    }

    var title: String { rawValue.uppercased() }

    var icon: String {
        switch self {
        case .pdf:  return "doc.richtext.fill"
        case .txt:  return "doc.plaintext.fill"
        case .epub: return "book.fill"
        case .docx, .doc: return "doc.text.fill"
        }
    }

    /// What the Files picker should offer.
    static var pickerTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .epub]
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        if let doc = UTType(filenameExtension: "doc") { types.append(doc) }
        return types
    }
}

// MARK: - Data

struct BRLibrary: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String
    var genre: BRGenre
    var createdAt = Date()
}

struct BRBook: Identifiable, Codable, Hashable {
    var id = UUID()
    var libraryID: UUID
    var title: String
    var fileName: String           // the copy kept inside the app
    var kind: BRKind
    var size: Int64
    var progress = 0.0             // 0...1
    var position = 0               // PDF page, or paragraph number for text books
    var starred = false            // starred books are listed first
    var addedAt = Date()
    var lastReadAt: Date?
}

/// The colour of a bookmark / highlight.
enum BRMarkColor: String, Codable, CaseIterable, Identifiable {
    case yellow, green, blue, pink, orange

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    /// Menus cannot be tinted, so the colour is shown as an emoji.
    var emoji: String {
        switch self {
        case .yellow: return "\u{1F7E1}"
        case .green:  return "\u{1F7E2}"
        case .blue:   return "\u{1F535}"
        case .pink:   return "\u{1FA77}"
        case .orange: return "\u{1F7E0}"
        }
    }

    var ui: UIColor {
        switch self {
        case .yellow: return .systemYellow
        case .green:  return .systemGreen
        case .blue:   return .systemBlue
        case .pink:   return .systemPink
        case .orange: return .systemOrange
        }
    }

    var color: Color { Color(ui) }
}

/// A marked place in a book. Text books: block number + the marked characters.
/// PDF: page number + the rectangles of the marked lines (empty = the whole page).
struct BRBookmark: Identifiable, Codable, Hashable {
    var id = UUID()
    var bookID: UUID
    var color: BRMarkColor
    var snippet: String
    var position: Int
    var location = 0
    var length = 0
    var rects: [[Double]] = []     // PDF only: x, y, width, height
    var progress = 0.0             // 0...1, where in the book this is
    var createdAt = Date()
    var web: Bool?                 // EPUB shown as web pages: position is the chapter, location counts characters in it
}

struct BRPayload: Codable {
    var libraries: [BRLibrary] = []
    var books: [BRBook] = []
    var bookmarks: [BRBookmark] = []

    init() {}

    private enum CodingKeys: String, CodingKey { case libraries, books, bookmarks }

    // Older saved files have no bookmarks: they must still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        libraries = try c.decodeIfPresent([BRLibrary].self, forKey: .libraries) ?? []
        books = try c.decodeIfPresent([BRBook].self, forKey: .books) ?? []
        bookmarks = try c.decodeIfPresent([BRBookmark].self, forKey: .bookmarks) ?? []
    }
}

struct BRID: Identifiable, Hashable { let id: UUID }

/// Opening a book. `jump` is a bookmark to open it at (the reading progress then stays as it was).
struct BRReadRoute: Identifiable, Hashable {
    let id: UUID
    var jump: UUID?
}

enum BRFormat {
    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
    static func percent(_ p: Double) -> String { "\(Int((min(max(p, 0), 1) * 100).rounded()))%" }
}
