//
//  DocumentText.swift
//
//
//  Created by Hugh Bellamy on 22/12/2026.
//

import CodePages
import CompoundFileReader
import Foundation

/// The text of a Word 97-2003 document (.doc), for searching or showing without its formatting.
///
/// This reads only the piece table and the text it points to, so it's quicker than `DocFile` and reads documents whose other
/// structures are damaged. Use it for files from an unknown source, such as email attachments.
public struct DocumentText {
    /// The main text, then the footnotes, headers, comments, endnotes and text boxes, in the order the file stores them.
    /// Paragraphs, line breaks and page breaks end with a newline, and table cells with a tab. A field gives its result, and
    /// not its instructions.
    public let text: String

    /// Whether the whole text was read. False if it was longer than the limit.
    public let isComplete: Bool

    /// Reads a document's text.
    /// - Parameters:
    ///   - data: The .doc file.
    ///   - limit: The most UTF-16 code units to read.
    /// - Throws: `OfficeFileError.encrypted` if the document needs a password, or another error if it can't be read.
    public init(data: Data, limit: Int = .max) throws {
        let root = try CompoundFile(data: data).rootStorage
        guard let documentStorage = root["WordDocument"] else {
            throw OfficeFileError.missingStream(name: "WordDocument")
        }
        let document = UncheckedInput(try documentStorage.readData())

        /// [MS-DOC] 2.5.2 FibBase. wIdent MUST be 0xA5EC. A version before Word 97 (0x00C1) stores its text differently.
        guard try document.uint16(at: 0) == 0xA5EC, try document.uint16(at: 2) >= 0x00C1 else {
            throw OfficeFileError.corrupted
        }
        let flags = try document.uint16(at: 10)
        guard flags & 0x0100 == 0 else {
            throw OfficeFileError.encrypted
        }

        let tableName = flags & 0x0200 != 0 ? "1Table" : "0Table"
        guard let tableStorage = root[tableName] else {
            throw OfficeFileError.missingStream(name: tableName)
        }
        let table = UncheckedInput(try tableStorage.readData())

        /// [MS-DOC] 2.5.6 FibRgFcLcb97. fcClx and lcbClx give the Clx's place in the table stream.
        let pieces = try DocumentText.pieceTable(in: table, at: try document.offset(at: 0x01A2), count: try document.offset(at: 0x01A6))

        var cleaner = Cleaner()
        var remaining = max(limit, 0)
        for index in 0..<pieces.count {
            /// [MS-DOC] 2.9.177 PlcPcd. The character positions come first, then the 8-byte Pcds.
            let start = try table.offset(at: pieces.offset + index * 4)
            let end = try table.offset(at: pieces.offset + (index + 1) * 4)
            guard end >= start else {
                throw OfficeFileError.corrupted
            }
            let count = min(end - start, remaining)

            /// [MS-DOC] 2.9.73 FcCompressed. Compressed text is 8-bit, at half the offset.
            let fc = try table.uint32(at: pieces.offset + (pieces.count + 1) * 4 + index * 8 + 2)
            let isCompressed = fc & 0x4000_0000 != 0
            let offset = Int(fc & 0x3FFF_FFFF) / (isCompressed ? 2 : 1)
            let width = isCompressed ? 1 : 2
            guard offset <= document.count, count <= (document.count - offset) / width else {
                throw OfficeFileError.corrupted
            }

            let range = offset..<offset + count * width
            cleaner.append(isCompressed ? CodePages.decodeWindows1252(Array(document.bytes[range])) : document.utf16(range))
            remaining -= count
            if count < end - start {
                break
            }
        }

        text = cleaner.text
        isComplete = try pieces.count == 0 || remaining > 0 || table.offset(at: pieces.offset + pieces.count * 4) <= limit
    }

    /// [MS-DOC] 2.9.38 Clx: any number of Prcs, then a Pcdt that holds the piece table.
    private static func pieceTable(in table: UncheckedInput, at start: Int, count: Int) throws -> (offset: Int, count: Int) {
        guard start <= table.count, count <= table.count - start else {
            throw OfficeFileError.corrupted
        }

        let end = start + count
        var position = start
        while position < end {
            switch table.bytes[position] {
            case 0x01:
                position += 3 + Int(try table.uint16(at: position + 1))
            case 0x02:
                let size = try table.offset(at: position + 1)
                guard size >= 4, size <= end - position - 5 else {
                    throw OfficeFileError.corrupted
                }
                return (position + 5, (size - 4) / 12)
            default:
                throw OfficeFileError.corrupted
            }
        }
        throw OfficeFileError.corrupted
    }

    /// Turns Word's special characters ([MS-DOC] 2.8.25 and 2.4.1) into plain text. A field can start in one piece and end in
    /// another, so this keeps its place between them.
    private struct Cleaner {
        private var scalars = String.UnicodeScalarView()
        /// For each field the text is inside, whether its instructions are being read, which aren't shown.
        private var fields: [Bool] = []
        /// How many of `fields` are true.
        private var hidden = 0

        var text: String { String(scalars) }

        mutating func append(_ text: String) {
            for scalar in text.unicodeScalars {
                switch scalar.value {
                case 0x13:
                    fields.append(true)
                    hidden += 1
                case 0x14:
                    if fields.last == true {
                        fields[fields.count - 1] = false
                        hidden -= 1
                    }
                case 0x15:
                    if fields.popLast() == true {
                        hidden -= 1
                    }
                case _ where hidden > 0:
                    break
                case 0x07:
                    scalars.append("\t")
                case 0x0A...0x0E:
                    scalars.append("\n")
                case 0x1E:
                    scalars.append("-")
                case 0x09, 0x20...:
                    scalars.append(scalar)
                default:
                    break
                }
            }
        }
    }
}
