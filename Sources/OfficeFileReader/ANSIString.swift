//
//  ANSIString.swift
//
//
//  Created by Hugh Bellamy on 17/12/2026.
//

import CodePages

/// 8-bit text in a code page that the file doesn't record. This is usually the ANSI code page of the computer that wrote
/// the file, such as 1252 for Western European languages or 932 for Japanese.
public struct ANSIString: Hashable, Sendable, CustomStringConvertible {
    /// The bytes of the text, without a null terminator.
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// The text decoded as Windows-1252. Every byte decodes to a character, so this never fails. The five bytes that
    /// Windows-1252 leaves undefined decode to the C1 control characters with the same values, as they do on Windows.
    public var string: String {
        return CodePages.decodeWindows1252(bytes)
    }

    /// The text decoded with a Windows code page, or nil if CodePages doesn't support the code page or the bytes aren't
    /// valid in it.
    public func string(codePage: UInt32) -> String? {
        return CodePages.decode(bytes, codePage: codePage)
    }

    public var description: String {
        return string
    }
}
