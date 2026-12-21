//
//  BRZip.swift
//  TheDApp
//
//  A small ZIP reader plus text extraction for TXT, EPUB and DOCX books.
//  Everything here is nonisolated so it can run on a background task.
//

import Foundation
import Compression

nonisolated struct BRZipEntry {
    let name: String
    let method: UInt16
    let compressedSize: Int
    let uncompressedSize: Int
    let localOffset: Int
}

nonisolated struct BRZip {
    let data: Data
    private(set) var entries: [String: BRZipEntry] = [:]

    init?(url: URL) {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        data = d
        guard parse() else { return nil }
    }

    private func u16(_ o: Int) -> Int {
        guard o >= 0, o + 2 <= data.count else { return 0 }
        return Int(data[data.startIndex + o]) | (Int(data[data.startIndex + o + 1]) << 8)
    }
    private func u32(_ o: Int) -> Int {
        u16(o) | (u16(o + 2) << 16)
    }

    private mutating func parse() -> Bool {
        guard data.count > 22 else { return false }
        // End of central directory record: search backwards.
        var eocd = -1
        var i = data.count - 22
        let lowest = max(0, data.count - 22 - 65_535)
        while i >= lowest {
            if u32(i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return false }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        for _ in 0..<count {
            guard p + 46 <= data.count, u32(p) == 0x02014b50 else { break }
            let method = UInt16(u16(p + 10))
            let csize = u32(p + 20)
            let usize = u32(p + 24)
            let nameLen = u16(p + 28)
            let extraLen = u16(p + 30)
            let commentLen = u16(p + 32)
            let offset = u32(p + 42)
            let start = data.startIndex + p + 46
            guard start + nameLen <= data.endIndex else { break }
            let name = String(decoding: data[start..<(start + nameLen)], as: UTF8.self)
            entries[name] = BRZipEntry(name: name, method: method, compressedSize: csize,
                                       uncompressedSize: usize, localOffset: offset)
            p += 46 + nameLen + extraLen + commentLen
        }
        return !entries.isEmpty
    }

    func read(_ name: String) -> Data? {
        guard let e = entries[name] else { return nil }
        let p = e.localOffset
        guard p + 30 <= data.count, u32(p) == 0x04034b50 else { return nil }
        let nameLen = u16(p + 26)
        let extraLen = u16(p + 28)
        let start = data.startIndex + p + 30 + nameLen + extraLen
        guard start + e.compressedSize <= data.endIndex else { return nil }
        let raw = data[start..<(start + e.compressedSize)]
        switch e.method {
        case 0:
            return Data(raw)
        case 8:
            return BRZip.inflate(Data(raw), expected: e.uncompressedSize)
        default:
            return nil
        }
    }

    /// Raw deflate (what ZIP uses) through Apple's Compression framework.
    private static func inflate(_ input: Data, expected: Int) -> Data? {
        var capacity = max(expected, 1024)
        for _ in 0..<4 {
            var out = Data(count: capacity)
            let written: Int = out.withUnsafeMutableBytes { dst in
                input.withUnsafeBytes { src in
                    guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                          let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(d, capacity, s, input.count, nil, COMPRESSION_ZLIB)
                }
            }
            if written > 0 && written < capacity {
                out.removeSubrange(written..<out.count)
                return out
            }
            capacity *= 4
        }
        return nil
    }
}

// MARK: - Text extraction

nonisolated enum BRTextLoader {

    /// The book as a list of paragraphs. An empty list means nothing could be read.
    static func paragraphs(url: URL, kind: BRKind) -> [String] {
        switch kind {
        case .txt:  return txt(url)
        case .epub: return epub(url)
        case .docx: return docx(url)
        default:    return []
        }
    }

    // TXT

    private static func txt(_ url: URL) -> [String] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var result: [String] = []
        var current: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty { result.append(current.joined(separator: " ")); current = [] }
            } else {
                current.append(line.trimmingCharacters(in: .whitespaces))
            }
        }
        if !current.isEmpty { result.append(current.joined(separator: " ")) }
        // A file with no blank lines at all would be one huge paragraph: fall back to one paragraph per line.
        if result.count < 3 {
            let lines = normalized.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if lines.count > result.count { return lines }
        }
        return result
    }

    // EPUB

    private static func epub(_ url: URL) -> [String] {
        guard let zip = BRZip(url: url),
              let container = zip.read("META-INF/container.xml"),
              let containerXML = String(data: container, encoding: .utf8),
              let opfPath = firstMatch(#"full-path\s*=\s*["']([^"']+)["']"#, in: containerXML),
              let opfData = zip.read(opfPath),
              let opf = String(data: opfData, encoding: .utf8) else { return [] }

        let baseDir = (opfPath as NSString).deletingLastPathComponent

        // manifest: id -> href
        var manifest: [String: String] = [:]
        for item in matches(#"<item\b[^>]*>"#, in: opf) {
            if let id = firstMatch(#"\bid\s*=\s*["']([^"']+)["']"#, in: item),
               let href = firstMatch(#"\bhref\s*=\s*["']([^"']+)["']"#, in: item) {
                manifest[id] = href
            }
        }
        // spine: reading order
        var result: [String] = []
        for ref in matches(#"<itemref\b[^>]*>"#, in: opf) {
            guard let idref = firstMatch(#"\bidref\s*=\s*["']([^"']+)["']"#, in: ref),
                  let href = manifest[idref] else { continue }
            let decoded = href.removingPercentEncoding ?? href
            let path = baseDir.isEmpty ? decoded : baseDir + "/" + decoded
            let clean = (path as NSString).standardizingPath
            guard let page = zip.read(clean) ?? zip.read(path),
                  let html = String(data: page, encoding: .utf8) ?? String(data: page, encoding: .isoLatin1) else { continue }
            result.append(contentsOf: htmlParagraphs(html))
        }
        return result
    }

    private static func htmlParagraphs(_ html: String) -> [String] {
        var s = html
        s = replace(#"(?s)<head\b.*?</head>"#, in: s, with: "")
        s = replace(#"(?s)<script\b.*?</script>"#, in: s, with: "")
        s = replace(#"(?s)<style\b.*?</style>"#, in: s, with: "")
        s = replace(#"(?i)</(p|div|h[1-6]|li|tr|blockquote)\s*>"#, in: s, with: "\n")
        s = replace(#"(?i)<br\s*/?>"#, in: s, with: "\n")
        s = replace(#"<[^>]+>"#, in: s, with: "")
        s = decodeEntities(s)
        return s.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    // DOCX

    private static func docx(_ url: URL) -> [String] {
        guard let zip = BRZip(url: url),
              let data = zip.read("word/document.xml"),
              let xml = String(data: data, encoding: .utf8) else { return [] }
        var result: [String] = []
        for para in xml.components(separatedBy: "</w:p>") {
            var text = ""
            for m in matches(#"<w:t(?: [^>]*)?>([^<]*)</w:t>|<w:tab/>"#, in: para) {
                if m.hasPrefix("<w:tab") { text += "    "; continue }
                if let inner = firstMatch(#"<w:t(?: [^>]*)?>([^<]*)</w:t>"#, in: m) { text += inner }
            }
            let t = decodeEntities(text).trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { result.append(t) }
        }
        return result
    }

    // MARK: Helpers

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                           withTemplate: template)
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var s = text
        let named: [(String, String)] = [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
                                         ("&apos;", "'"), ("&ldquo;", "\u{201C}"), ("&rdquo;", "\u{201D}"),
                                         ("&lsquo;", "\u{2018}"), ("&rsquo;", "\u{2019}"), ("&mdash;", "\u{2014}"),
                                         ("&ndash;", "\u{2013}"), ("&hellip;", "\u{2026}")]
        for (k, v) in named { s = s.replacingOccurrences(of: k, with: v) }
        // numeric: &#8217; and &#x2019;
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
