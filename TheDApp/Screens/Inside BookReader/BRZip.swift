//
//  BRZip.swift
//  TheDApp
//
//  A small ZIP reader (used for EPUB and DOCX books).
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
