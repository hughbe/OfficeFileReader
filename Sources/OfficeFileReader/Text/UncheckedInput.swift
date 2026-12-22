//
//  UncheckedInput.swift
//
//
//  Created by Hugh Bellamy on 22/12/2026.
//

import Foundation

/// A stream's bytes, for the text readers. Every read is checked against the end of the stream, so a file that's damaged, or
/// made to cause trouble, throws `OfficeFileError.corrupted`.
internal struct UncheckedInput {
    let bytes: [UInt8]

    init(_ data: Data) {
        bytes = [UInt8](data)
    }

    var count: Int { bytes.count }

    func uint16(at offset: Int) throws -> UInt16 {
        guard offset >= 0, offset <= bytes.count - 2 else {
            throw OfficeFileError.corrupted
        }
        return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    func uint32(at offset: Int) throws -> UInt32 {
        return UInt32(try uint16(at: offset)) | UInt32(try uint16(at: offset + 2)) << 16
    }

    /// An offset or a length: a 32-bit unsigned integer that fits in an `Int` on every platform.
    func offset(at offset: Int) throws -> Int {
        guard let value = Int(exactly: try uint32(at: offset)) else {
            throw OfficeFileError.corrupted
        }
        return value
    }

    /// UTF-16LE text. An unpaired surrogate becomes U+FFFD, and a final odd byte is ignored.
    func utf16(_ range: Range<Int>) -> String {
        let units = stride(from: range.lowerBound, to: range.upperBound - 1, by: 2).map {
            UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8
        }
        return String(decoding: units, as: UTF16.self)
    }
}
