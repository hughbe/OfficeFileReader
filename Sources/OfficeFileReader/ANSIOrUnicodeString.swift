//
//  ANSIOrUnicodeString.swift
//
//
//  Created by Hugh Bellamy on 17/12/2026.
//

import DataStream

/// Text that a structure stores as either 8-bit text or UTF-16, depending on another of its fields. Examples are an STTB,
/// which uses UTF-16 if fExtend is 0xFFFF, and a PBString, which uses 8-bit text if fAnsiString is set.
public enum ANSIOrUnicodeString: Hashable, Sendable, CustomStringConvertible {
    /// 8-bit text in a code page the file doesn't record.
    case ansi(ANSIString)
    /// UTF-16 text.
    case unicode(String)

    /// The text. 8-bit text is decoded as Windows-1252.
    public var string: String {
        switch self {
        case let .ansi(value):
            return value.string
        case let .unicode(value):
            return value
        }
    }

    /// The text, with 8-bit text decoded with a Windows code page. Returns nil if CodePages doesn't support the code page or
    /// the bytes aren't valid in it. UTF-16 text is returned as it is.
    public func string(codePage: UInt32) -> String? {
        switch self {
        case let .ansi(value):
            return value.string(codePage: codePage)
        case let .unicode(value):
            return value
        }
    }

    public var description: String {
        return string
    }
}

extension ANSIOrUnicodeString: STTBData {
    /// Reads a string from an STTB, which is UTF-16 if the STTB is extended and 8-bit text if it isn't ([MS-DOC] 2.2.4).
    public init(dataStream: inout DataStream, size: UInt16, extend: Bool) throws {
        if extend {
            self = .unicode(try dataStream.readUTF16Text(count: Int(size) * 2))
        } else {
            self = .ansi(try dataStream.readANSIString(count: Int(size)))
        }
    }
}
