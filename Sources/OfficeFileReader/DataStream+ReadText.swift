//
//  DataStream+ReadText.swift
//
//
//  Created by Hugh Bellamy on 17/12/2026.
//

import CodePages
import DataStream

/// Text readers that always return a string. A count larger than the remaining data throws `OfficeFileError.corrupted`.
internal extension DataStream {
    /// Reads `count` bytes of UTF-16LE text. An unpaired surrogate becomes U+FFFD, and a final odd byte is ignored.
    mutating func readUTF16Text(count: Int) throws -> String {
        return String(decoding: try readUTF16Units(count: count), as: UTF16.self)
    }

    /// Reads `count` bytes of UTF-16LE text that ends at its first null character, such as a char2 field ([MS-PPT] 2.2.3).
    mutating func readNullTerminatedUTF16Text(count: Int) throws -> String {
        let units = try readUTF16Units(count: count)
        return String(decoding: units.prefix(while: { $0 != 0 }), as: UTF16.self)
    }

    /// Reads `count` bytes of 8-bit text as Windows-1252, which decodes any bytes. This is the ANSI code page of text that
    /// names no other, and [MS-DOC] 2.9.73 FcCompressed maps bytes 0x82 to 0x9F to the same characters.
    mutating func readANSIText(count: Int) throws -> String {
        try checkTextCount(count)
        return CodePages.decodeWindows1252(try readBytes(count: count))
    }

    /// Reads `count` bytes of UTF-8 text. Invalid sequences become U+FFFD.
    mutating func readUTF8Text(count: Int) throws -> String {
        try checkTextCount(count)
        return String(decoding: try readBytes(count: count), as: UTF8.self)
    }

    private mutating func readUTF16Units(count: Int) throws -> [UInt16] {
        try checkTextCount(count)
        let bytes = try readBytes(count: count)
        var units = [UInt16]()
        units.reserveCapacity(count / 2)
        var index = 0
        while index + 1 < bytes.count {
            units.append(UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8)
            index += 2
        }

        return units
    }

    private func checkTextCount(_ count: Int) throws {
        guard count >= 0 && count <= remainingCount else {
            throw OfficeFileError.corrupted
        }
    }
}
