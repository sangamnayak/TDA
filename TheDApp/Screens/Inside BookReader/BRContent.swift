//
//  BRContent.swift
//  TheDApp
//
//  Turns TXT, EPUB and DOCX books into blocks (headings, paragraphs, images, rules) that keep
//  the book's own formatting: centred and right-aligned text, headings, bold and italic.
//  Everything here is nonisolated so it can run on a background task.
//

import Foundation

nonisolated struct BRRun: Hashable {
    var text: String
    var bold = false
    var italic = false
}

nonisolated enum BRAlign { case leading, center, trailing, justified }

nonisolated enum BRBlockKind {
    case paragraph
    case heading(Int)
    case rule
    case image(Data)
    case chapter(String?)      // the divider that opens a chapter (with a title when the chapter has none of its own)
}

/// An entry of the table of contents.
nonisolated struct BRChapter: Identifiable {
    var title: String
    var blockIndex: Int
    var progress = 0.0
    var id: Int { blockIndex }
}

nonisolated struct BRSpineItem {
    var path: String
    var title: String?
}

nonisolated struct BREpubPackage {
    var zip: BRZip
    var spine: [BRSpineItem]
}

nonisolated struct BRLoadedBook {
    var blocks: [BRBlock] = []
    var chapters: [BRChapter] = []
}

nonisolated struct BRBlock: Identifiable {
    var id = 0
    var kind: BRBlockKind = .paragraph
    var runs: [BRRun] = []
    var align: BRAlign = .leading
    var indented = false        // quotes and list items
    var chapterStart = false    // first block of a chapter / file
}

// MARK: - Small regex helpers

nonisolated enum BRRegex {
    static func matches(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// The first capture group of the first match.
    static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// Every match with all of its capture groups.
    static func captures(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<max(m.numberOfRanges, 1)).map { g in
                m.range(at: g).location == NSNotFound ? "" : ns.substring(with: m.range(at: g))
            }
        }
    }

    static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                           withTemplate: template)
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var s = text
        let named: [(String, String)] = [("&nbsp;", "\u{00A0}"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
                                         ("&apos;", "'"), ("&ldquo;", "\u{201C}"), ("&rdquo;", "\u{201D}"),
                                         ("&lsquo;", "\u{2018}"), ("&rsquo;", "\u{2019}"), ("&mdash;", "\u{2014}"),
                                         ("&ndash;", "\u{2013}"), ("&hellip;", "\u{2026}")]
        for (k, v) in named { s = s.replacingOccurrences(of: k, with: v) }
        if let re = try? NSRegularExpression(pattern: #"&#(x?)([0-9A-Fa-f]+);"#) {
            let ns = s as NSString
            var out = ""
            var last = 0
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let hex = ns.substring(with: m.range(at: 1)) == "x"
                let digits = ns.substring(with: m.range(at: 2))
                if let code = UInt32(digits, radix: hex ? 16 : 10), let scalar = Unicode.Scalar(code) {
                    out += String(Character(scalar))
                }
                last = m.range.location + m.range.length
            }
            out += ns.substring(from: last)
            s = out
        }
        return s.replacingOccurrences(of: "&amp;", with: "&")
    }
}

// MARK: - CSS (just what matters for reading: alignment, bold, italic)

nonisolated struct BRStyle {
    var align: BRAlign?
    var bold: Bool?
    var italic: Bool?

    var isEmpty: Bool { align == nil && bold == nil && italic == nil }

    mutating func merge(_ other: BRStyle) {
        if let a = other.align { align = a }
        if let b = other.bold { bold = b }
        if let i = other.italic { italic = i }
    }
}

nonisolated struct BRCSS {
    private(set) var rules: [String: BRStyle] = [:]

    /// Reads simple rules: `tag`, `.class` and `tag.class`, separated by commas.
    mutating func add(_ css: String) {
        let clean = BRRegex.replace(#"(?s)/\*.*?\*/"#, in: css, with: "")
        guard let re = try? NSRegularExpression(pattern: #"([^{}]+)\{([^{}]*)\}"#) else { return }
        let ns = clean as NSString
        let bad = CharacterSet(charactersIn: " >+~:[#*()\n\t")
        for m in re.matches(in: clean, range: NSRange(location: 0, length: ns.length)) {
            let style = BRCSS.declarations(ns.substring(with: m.range(at: 2)))
            if style.isEmpty { continue }
            for part in ns.substring(with: m.range(at: 1)).split(separator: ",") {
                let key = part.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !key.isEmpty, !key.hasPrefix("@"), key.rangeOfCharacter(from: bad) == nil else { continue }
                var existing = rules[key] ?? BRStyle()
                existing.merge(style)
                rules[key] = existing
            }
        }
    }

    static func declarations(_ body: String) -> BRStyle {
        var style = BRStyle()
        for decl in body.split(separator: ";") {
            guard let colon = decl.firstIndex(of: ":") else { continue }
            let name = decl[decl.startIndex..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = decl[decl.index(after: colon)...]
                .replacingOccurrences(of: "!important", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch name {
            case "text-align":
                switch value {
                case "center": style.align = .center
                case "right", "end": style.align = .trailing
                case "justify": style.align = .justified
                case "left", "start": style.align = .leading
                default: break
                }
            case "font-weight":
                if value == "bold" || value == "bolder" { style.bold = true }
                else if value == "normal" || value == "lighter" { style.bold = false }
                else if let n = Int(value) { style.bold = n >= 600 }
            case "font-style":
                if value == "italic" || value == "oblique" { style.italic = true }
                else if value == "normal" { style.italic = false }
            default:
                break
            }
        }
        return style
    }

    func style(tag: String, classes: [String], inline: String?, alignAttribute: String?) -> BRStyle {
        var s = BRStyle()
        if let t = rules[tag] { s.merge(t) }
        for c in classes {
            if let r = rules["." + c] { s.merge(r) }
            if let r = rules[tag + "." + c] { s.merge(r) }
        }
        if let a = alignAttribute {
            s.merge(BRCSS.declarations("text-align:" + a))
        }
        if let inline { s.merge(BRCSS.declarations(inline)) }
        return s
    }
}

// MARK: - HTML (XHTML) to blocks

nonisolated struct BRHTMLParser {
    private var css: BRCSS
    private let image: (String) -> Data?

    private var blocks: [BRBlock] = []
    private var runs: [BRRun] = []
    private var stack: [(tag: String, style: BRStyle, isBlock: Bool)] = []
    private var skipTag: String?
    private var styleBuffer = ""
    private var pre = false
    private var chapterStart = true

    private static let blockTags: Set<String> = ["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "ul", "ol",
                                                  "blockquote", "pre", "section", "article", "aside", "header",
                                                  "footer", "body", "figure", "figcaption", "table", "tr", "dd",
                                                  "dt", "dl", "center", "nav", "main"]
    private static let voidTags: Set<String> = ["meta", "link", "br", "hr", "img", "input", "col", "area", "base",
                                                 "wbr", "source", "image"]
    private static let skipTags: Set<String> = ["head", "script", "style", "title"]

    init(css: BRCSS, image: @escaping (String) -> Data?) {
        self.css = css
        self.image = image
    }

    mutating func parse(_ html: String) -> [BRBlock] {
        let chars = Array(html.unicodeScalars)
        var i = 0
        var text = String.UnicodeScalarView()

        func isTagStart(_ p: Int) -> Bool {
            guard p + 1 < chars.count else { return false }
            let c = chars[p + 1]
            return c == "/" || c == "!" || c == "?" || (c.properties.isAlphabetic)
        }

        while i < chars.count {
            if chars[i] == "<", isTagStart(i) {
                if !text.isEmpty { handleText(String(text)); text = String.UnicodeScalarView() }
                // comments
                if i + 3 < chars.count, chars[i + 1] == "!", chars[i + 2] == "-", chars[i + 3] == "-" {
                    var j = i + 4
                    while j + 2 < chars.count, !(chars[j] == "-" && chars[j + 1] == "-" && chars[j + 2] == ">") { j += 1 }
                    i = j + 3
                    continue
                }
                // find the closing ">" (ignoring ">" inside quotes)
                var j = i + 1
                var quote: Unicode.Scalar?
                while j < chars.count {
                    let c = chars[j]
                    if let q = quote { if c == q { quote = nil } }
                    else if c == "\"" || c == "'" { quote = c }
                    else if c == ">" { break }
                    j += 1
                }
                var inner = String.UnicodeScalarView()
                inner.append(contentsOf: chars[(i + 1)..<min(j, chars.count)])
                let content = String(inner)
                if !content.hasPrefix("!") && !content.hasPrefix("?") { handleTag(content) }
                i = j + 1
            } else {
                text.append(chars[i])
                i += 1
            }
        }
        if !text.isEmpty { handleText(String(text)) }
        flush()
        return blocks
    }

    // MARK: Text

    private mutating func handleText(_ raw: String) {
        if let skip = skipTag {
            if skip == "style" { styleBuffer += raw }
            return
        }
        var t = BRRegex.decodeEntities(raw)
        if !pre {
            var out = ""
            var lastSpace = false
            for ch in t {
                if ch == " " || ch == "\n" || ch == "\t" || ch == "\r" {
                    if !lastSpace { out.append(" ") }
                    lastSpace = true
                } else {
                    out.append(ch)
                    lastSpace = false
                }
            }
            t = out
            if let last = runs.last?.text, last.hasSuffix(" ") || last.hasSuffix("\n"), t.hasPrefix(" ") { t.removeFirst() }
            if runs.isEmpty, t.hasPrefix(" ") { t.removeFirst() }
        }
        guard !t.isEmpty else { return }
        append(t)
    }

    private var currentBold: Bool {
        for e in stack.reversed() { if let b = e.style.bold { return b } }
        return false
    }
    private var currentItalic: Bool {
        for e in stack.reversed() { if let i = e.style.italic { return i } }
        return false
    }

    private mutating func append(_ text: String) {
        let bold = currentBold, italic = currentItalic
        if var last = runs.last, last.bold == bold, last.italic == italic {
            last.text += text
            runs[runs.count - 1] = last
        } else {
            runs.append(BRRun(text: text, bold: bold, italic: italic))
        }
    }

    // MARK: Tags

    private static func attribute(_ name: String, in tag: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "\\b\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')",
                                                options: [.caseInsensitive]) else { return nil }
        let ns = tag as NSString
        guard let m = re.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) else { return nil }
        for g in 1...2 where m.range(at: g).location != NSNotFound { return ns.substring(with: m.range(at: g)) }
        return nil
    }

    private mutating func handleTag(_ content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let closing = trimmed.hasPrefix("/")
        let body = closing ? String(trimmed.dropFirst()) : trimmed
        let nameEnd = body.firstIndex(where: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "/" || $0 == "\r" }) ?? body.endIndex
        let tag = String(body[body.startIndex..<nameEnd]).lowercased()
        guard !tag.isEmpty else { return }
        let selfClosing = trimmed.hasSuffix("/")

        // Content that is skipped (head, scripts, styles)
        if let skip = skipTag {
            if closing && tag == skip {
                if skip == "style" { css.add(styleBuffer); styleBuffer = "" }
                skipTag = nil
            }
            return
        }
        if !closing, BRHTMLParser.skipTags.contains(tag), !selfClosing {
            skipTag = tag
            return
        }

        if closing {
            if BRHTMLParser.blockTags.contains(tag) { flush() }
            if let idx = stack.lastIndex(where: { $0.tag == tag }) {
                stack.removeSubrange(idx...)
                pre = stack.contains { $0.tag == "pre" }
            }
            return
        }

        switch tag {
        case "br":
            if runs.isEmpty { return }
            append("\n")
            return
        case "hr":
            flush()
            blocks.append(BRBlock(kind: .rule, chapterStart: takeChapterStart()))
            return
        case "img", "image":
            let src = BRHTMLParser.attribute("src", in: body) ?? BRHTMLParser.attribute("href", in: body)
            flush()
            if let src, let data = image(src) {
                blocks.append(BRBlock(kind: .image(data), chapterStart: takeChapterStart()))
            }
            return
        default:
            break
        }
        if BRHTMLParser.voidTags.contains(tag) { return }

        // Style of this element
        var classes: [String] = []
        if let c = BRHTMLParser.attribute("class", in: body) {
            classes = c.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map { $0.lowercased() }
        }
        var style = css.style(tag: tag, classes: classes,
                              inline: BRHTMLParser.attribute("style", in: body),
                              alignAttribute: BRHTMLParser.attribute("align", in: body))
        var base = BRStyle()
        switch tag {
        case "b", "strong": base.bold = true
        case "i", "em", "cite", "dfn", "var": base.italic = true
        case "center": base.align = .center
        default: break
        }
        base.merge(style)
        style = base

        let isBlock = BRHTMLParser.blockTags.contains(tag)
        if isBlock {
            flush()
            if tag == "li" { runs.append(BRRun(text: "\u{2022} ")) }
        }
        if selfClosing { return }
        stack.append((tag, style, isBlock))
        if tag == "pre" { pre = true }
    }

    private mutating func takeChapterStart() -> Bool {
        let v = chapterStart
        chapterStart = false
        return v
    }

    // MARK: Finishing a block

    private mutating func flush() {
        while let first = runs.first {
            let t = first.text.drop(while: { $0.isWhitespace || $0 == "\n" })
            if t.isEmpty { runs.removeFirst() } else { runs[0].text = String(t); break }
        }
        while let last = runs.last {
            var t = last.text
            while let c = t.last, c.isWhitespace || c == "\n" { t.removeLast() }
            if t.isEmpty { runs.removeLast() } else { runs[runs.count - 1].text = t; break }
        }
        guard !runs.isEmpty else { return }

        var kind = BRBlockKind.paragraph
        for e in stack.reversed() {
            if e.tag.count == 2, e.tag.hasPrefix("h"), let n = Int(e.tag.dropFirst()), (1...6).contains(n) {
                kind = .heading(n)
                break
            }
        }
        // What the book says wins. Without it: big headings centred, body text justified, like a printed book.
        var align: BRAlign?
        for e in stack.reversed() where e.isBlock { if let a = e.style.align { align = a; break } }
        if align == nil {
            if case .heading(let level) = kind { align = level <= 2 ? .center : .leading } else { align = .justified }
        }
        let indented = stack.contains { $0.tag == "blockquote" || $0.tag == "li" }
        blocks.append(BRBlock(kind: kind, runs: runs, align: align ?? .leading, indented: indented, chapterStart: takeChapterStart()))
        runs = []
    }
}

// MARK: - Loader

nonisolated enum BRTextLoader {

    /// The book as blocks plus its chapters. No blocks means nothing could be read.
    static func load(url: URL, kind: BRKind) -> BRLoadedBook {
        var book: BRLoadedBook
        switch kind {
        case .txt:  book = BRLoadedBook(blocks: txt(url))
        case .epub: book = epub(url)
        case .docx: book = docx(url)
        default:    book = BRLoadedBook()
        }
        for i in book.blocks.indices { book.blocks[i].id = i }
        let last = Double(max(book.blocks.count - 1, 1))
        for i in book.chapters.indices { book.chapters[i].progress = Double(book.chapters[i].blockIndex) / last }
        return book
    }

    private static func plain(_ block: BRBlock) -> String {
        BRFormatText.clean(block.runs.map(\.text).joined())
    }

    // TXT

    private static func txt(_ url: URL) -> [BRBlock] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var paragraphs: [String] = []
        var current: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty { paragraphs.append(current.joined(separator: " ")); current = [] }
            } else {
                current.append(line.trimmingCharacters(in: .whitespaces))
            }
        }
        if !current.isEmpty { paragraphs.append(current.joined(separator: " ")) }
        // A file with no blank lines would be one huge paragraph: use one paragraph per line instead.
        if paragraphs.count < 3 {
            let lines = normalized.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if lines.count > paragraphs.count { paragraphs = lines }
        }
        return paragraphs.map { BRBlock(runs: [BRRun(text: $0)]) }
    }

    // EPUB

    private static func resolve(_ href: String, from file: String) -> String {
        var clean = href
        if let hash = clean.firstIndex(of: "#") { clean = String(clean[..<hash]) }
        if let q = clean.firstIndex(of: "?") { clean = String(clean[..<q]) }
        clean = clean.removingPercentEncoding ?? clean
        var parts: [String] = clean.hasPrefix("/") ? [] : (file as NSString).deletingLastPathComponent
            .split(separator: "/").map(String.init)
        for piece in clean.split(separator: "/") {
            if piece == "." { continue }
            if piece == ".." { if !parts.isEmpty { parts.removeLast() } } else { parts.append(String(piece)) }
        }
        return parts.joined(separator: "/")
    }

    private static func epub(_ url: URL) -> BRLoadedBook {
        guard let zip = BRZip(url: url),
              let container = zip.read("META-INF/container.xml"),
              let containerXML = String(data: container, encoding: .utf8),
              let opfPath = BRRegex.firstMatch(#"full-path\s*=\s*["']([^"']+)["']"#, in: containerXML),
              let opfData = zip.read(opfPath),
              let opf = String(data: opfData, encoding: .utf8) else { return BRLoadedBook() }

        var manifest: [String: String] = [:]
        for item in BRRegex.matches(#"<item\b[^>]*>"#, in: opf) {
            if let id = BRRegex.firstMatch(#"\bid\s*=\s*["']([^"']+)["']"#, in: item),
               let href = BRRegex.firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: item) {
                manifest[id] = href
            }
        }
        let titles = tableOfContents(zip: zip, opf: opf, opfPath: opfPath)

        var css = BRCSS()
        var loadedCSS = Set<String>()
        var book = BRLoadedBook()
        var sectionNumber = 0

        for ref in BRRegex.matches(#"<itemref\b[^>]*>"#, in: opf) {
            guard let idref = BRRegex.firstMatch(#"\bidref\s*=\s*["']([^"']+)["']"#, in: ref),
                  let href = manifest[idref] else { continue }
            let chapter = resolve(href, from: opfPath)
            guard let page = zip.read(chapter),
                  let html = String(data: page, encoding: .utf8) ?? String(data: page, encoding: .isoLatin1) else { continue }

            // Style sheets this chapter links to
            for link in BRRegex.matches(#"<link\b[^>]*>"#, in: html) {
                guard link.lowercased().contains("stylesheet"),
                      let cssHref = BRRegex.firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: link) else { continue }
                let path = resolve(cssHref, from: chapter)
                if loadedCSS.insert(path).inserted, let data = zip.read(path),
                   let text = String(data: data, encoding: .utf8) {
                    css.add(text)
                }
            }

            var parser = BRHTMLParser(css: css) { src in
                guard !src.hasPrefix("data:"), let data = zip.read(resolve(src, from: chapter)),
                      data.count < 4_000_000 else { return nil }
                return data
            }
            let fileBlocks = parser.parse(html)
            guard !fileBlocks.isEmpty else { continue }

            let hasText = fileBlocks.contains {
                if case .paragraph = $0.kind { return true }
                if case .heading = $0.kind { return true }
                return false
            }
            // Cover and picture pages: no chapter divider.
            guard hasText else { book.blocks.append(contentsOf: fileBlocks); continue }

            sectionNumber += 1
            var ownHeading: String?
            for b in fileBlocks.prefix(4) {
                if case .heading = b.kind { ownHeading = plain(b); break }
            }
            let title = titles[chapter] ?? ownHeading ?? "Section \(sectionNumber)"

            let start = book.blocks.count
            // A divider between chapters. When the chapter has no heading of its own, it shows the title.
            if !book.blocks.isEmpty {
                book.blocks.append(BRBlock(kind: .chapter(ownHeading == nil ? title : nil)))
            }
            book.chapters.append(BRChapter(title: title, blockIndex: start))
            book.blocks.append(contentsOf: fileBlocks)
        }
        return book
    }

    /// File path -> chapter title, from the book's own table of contents (EPUB 3 nav, or EPUB 2 NCX).
    private static func tableOfContents(zip: BRZip, opf: String, opfPath: String) -> [String: String] {
        var result: [String: String] = [:]

        func title(from html: String) -> String {
            BRFormatText.clean(BRRegex.decodeEntities(BRRegex.replace(#"<[^>]+>"#, in: html, with: " ")))
        }

        let items = BRRegex.matches(#"<item\b[^>]*>"#, in: opf)

        // EPUB 3: <nav epub:type="toc"> with links
        if let navItem = items.first(where: { BRRegex.firstMatch(#"\bproperties\s*=\s*["']([^"']*)["']"#, in: $0)?.contains("nav") == true }),
           let href = BRRegex.firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: navItem) {
            let navPath = resolve(href, from: opfPath)
            if let data = zip.read(navPath), let html = String(data: data, encoding: .utf8) {
                let scope = BRRegex.firstMatch(#"(?s)<nav\b[^>]*toc[^>]*>(.*?)</nav>"#, in: html) ?? html
                for g in BRRegex.captures(#"(?s)<a\b[^>]*?href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#, in: scope) where g.count == 2 {
                    let t = title(from: g[1])
                    let path = resolve(g[0], from: navPath)
                    if !t.isEmpty, result[path] == nil { result[path] = t }
                }
            }
        }

        // EPUB 2: toc.ncx
        if result.isEmpty,
           let ncxItem = items.first(where: { $0.contains("application/x-dtbncx+xml") }),
           let href = BRRegex.firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: ncxItem) {
            let ncxPath = resolve(href, from: opfPath)
            if let data = zip.read(ncxPath), let xml = String(data: data, encoding: .utf8) {
                for g in BRRegex.captures(#"(?s)<navPoint\b.*?<text>(.*?)</text>.*?<content\b[^>]*?src\s*=\s*["']([^"']+)["']"#, in: xml) where g.count == 2 {
                    let t = title(from: g[0])
                    let path = resolve(g[1], from: ncxPath)
                    if !t.isEmpty, result[path] == nil { result[path] = t }
                }
            }
        }
        return result
    }

    // EPUB, as pages for the web view

    /// Opens an EPUB and lists its files in reading order, with chapter titles from its table of contents.
    static func epubPackage(url: URL) -> BREpubPackage? {
        guard let zip = BRZip(url: url),
              let container = zip.read("META-INF/container.xml"),
              let containerXML = String(data: container, encoding: .utf8),
              let opfPath = BRRegex.firstMatch(#"full-path\s*=\s*["']([^"']+)["']"#, in: containerXML),
              let opfData = zip.read(opfPath),
              let opf = String(data: opfData, encoding: .utf8) else { return nil }

        var manifest: [String: String] = [:]
        for item in BRRegex.matches(#"<item\b[^>]*>"#, in: opf) {
            if let id = BRRegex.firstMatch(#"\bid\s*=\s*["']([^"']+)["']"#, in: item),
               let href = BRRegex.firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: item) {
                manifest[id] = href
            }
        }
        let titles = tableOfContents(zip: zip, opf: opf, opfPath: opfPath)
        var spine: [BRSpineItem] = []
        for ref in BRRegex.matches(#"<itemref\b[^>]*>"#, in: opf) {
            guard let idref = BRRegex.firstMatch(#"\bidref\s*=\s*["']([^"']+)["']"#, in: ref),
                  let href = manifest[idref] else { continue }
            let path = resolve(href, from: opfPath)
            guard zip.entries[path] != nil else { continue }
            spine.append(BRSpineItem(path: path, title: titles[path]))
        }
        return spine.isEmpty ? nil : BREpubPackage(zip: zip, spine: spine)
    }

    // DOCX

    private static func docx(_ url: URL) -> BRLoadedBook {
        guard let zip = BRZip(url: url),
              let data = zip.read("word/document.xml"),
              let xml = String(data: data, encoding: .utf8) else { return BRLoadedBook() }
        var result: [BRBlock] = []

        for para in xml.components(separatedBy: "</w:p>") {
            var runs: [BRRun] = []
            for run in BRRegex.matches(#"(?s)<w:r(?: [^>]*)?>.*?</w:r>"#, in: para) {
                let bold = run.range(of: #"<w:b(?:/>| w:val="(?!0|false)[^"]*"/>)"#, options: .regularExpression) != nil
                let italic = run.range(of: #"<w:i(?:/>| w:val="(?!0|false)[^"]*"/>)"#, options: .regularExpression) != nil
                var text = ""
                for token in BRRegex.matches(#"<w:t(?: [^>]*)?>[^<]*</w:t>|<w:tab/>|<w:br/>"#, in: run) {
                    if token.hasPrefix("<w:tab") { text += "    " }
                    else if token.hasPrefix("<w:br") { text += "\n" }
                    else if let inner = BRRegex.firstMatch(#"<w:t(?: [^>]*)?>([^<]*)</w:t>"#, in: token) { text += inner }
                }
                text = BRRegex.decodeEntities(text)
                if !text.isEmpty { runs.append(BRRun(text: text, bold: bold, italic: italic)) }
            }
            // trim the ends
            while let f = runs.first, f.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { runs.removeFirst() }
            while let l = runs.last, l.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { runs.removeLast() }
            guard !runs.isEmpty else { continue }

            var align = BRAlign.leading
            switch BRRegex.firstMatch(#"<w:jc w:val="(\w+)""#, in: para) {
            case "center": align = .center
            case "right", "end": align = .trailing
            default: break
            }
            var kind = BRBlockKind.paragraph
            if let style = BRRegex.firstMatch(#"<w:pStyle w:val="([^"]+)""#, in: para) {
                if style.lowercased() == "title" { kind = .heading(1) }
                else if style.lowercased().hasPrefix("heading"), let n = Int(style.dropFirst(7).trimmingCharacters(in: .whitespaces)), (1...6).contains(n) {
                    kind = .heading(n)
                }
            }
            result.append(BRBlock(kind: kind, runs: runs, align: align))
        }
        // Headings of level 1 and 2 make the table of contents.
        var chapters: [BRChapter] = []
        for (i, b) in result.enumerated() {
            if case .heading(let level) = b.kind, level <= 2 {
                let t = plain(b)
                if !t.isEmpty { chapters.append(BRChapter(title: t, blockIndex: i)) }
            }
        }
        return BRLoadedBook(blocks: result, chapters: chapters)
    }
}

nonisolated enum BRFormatText {
    /// One line of text: line breaks and repeated spaces become single spaces.
    static func clean(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }
}
