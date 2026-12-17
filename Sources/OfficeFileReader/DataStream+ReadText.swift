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

    /// Reads `count` bytes of 8-bit text in a code page the file doesn't record.
    mutating func readANSIString(count: Int) throws -> ANSIString {
        try checkTextCount(count)
        return ANSIString(bytes: try readBytes(count: count))
    }

    /// Reads 8-bit text in a code page the file doesn't record, up to its null terminator, and moves past the terminator.
    /// Throws `OfficeFileError.corrupted` if there is no terminator.
    mutating func readNullTerminatedANSIString() throws -> ANSIString {
        return ANSIString(bytes: try readUntilTerminator(unitSize: 1))
    }

    /// Reads `count` bytes of text in the code page of the enclosing property set ([MS-OLEPS] 2.18.2 CodePage Property),
    /// ending it at its first null character. CP_WINUNICODE (1200) is UTF-16LE. A nil or unsupported code page, or bytes
    /// that aren't valid in it, fall back to UTF-8 and then Windows-1252.
    mutating func readCodePageText(count: Int, codePage: UInt16?) throws -> String {
        try checkTextCount(count)
        var bytes = try readBytes(count: count)
        if codePage == 1200 {
            var end = 0
            while end + 1 < bytes.count && (bytes[end] != 0 || bytes[end + 1] != 0) {
                end += 2
            }
            bytes.removeSubrange(min(end, bytes.count)...)
        } else if let end = bytes.firstIndex(of: 0) {
            bytes.removeSubrange(end...)
        }

        return CodePages.decodeLeniently(bytes, codePage: codePage.map(UInt32.init))
    }

    /// Reads 8-bit text up to its null terminator as Windows-1252, and moves past the terminator. Throws
    /// `OfficeFileError.corrupted` if there is no terminator.
    mutating func readNullTerminatedANSIText() throws -> String {
        let bytes = try readUntilTerminator(unitSize: 1)
        return CodePages.decodeWindows1252(bytes)
    }

    /// Reads UTF-16LE text up to its null terminator, and moves past the terminator. An unpaired surrogate becomes
    /// U+FFFD. Throws `OfficeFileError.corrupted` if there is no terminator.
    mutating func readNullTerminatedUTF16Text() throws -> String {
        let bytes = try readUntilTerminator(unitSize: 2)
        var units = [UInt16]()
        units.reserveCapacity(bytes.count / 2)
        var index = 0
        while index + 1 < bytes.count {
            units.append(UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8)
            index += 2
        }

        return String(decoding: units, as: UTF16.self)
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

    /// Returns the bytes before the first all-zero unit of `unitSize` bytes, and moves past that unit.
    private mutating func readUntilTerminator(unitSize: Int) throws -> [UInt8] {
        let start = position
        var bytes = [UInt8]()
        while true {
            guard remainingCount >= unitSize else {
                position = start
                throw OfficeFileError.corrupted
            }
            let unit = try readBytes(count: unitSize)
            if unit.allSatisfy({ $0 == 0 }) {
                return bytes
            }
            bytes.append(contentsOf: unit)
        }
    }

    private func checkTextCount(_ count: Int) throws {
        guard count >= 0 && count <= remainingCount else {
            throw OfficeFileError.corrupted
        }
    }
}
