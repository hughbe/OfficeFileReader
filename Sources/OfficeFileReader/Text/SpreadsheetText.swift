//
//  SpreadsheetText.swift
//
//
//  Created by Hugh Bellamy on 22/12/2026.
//

import CodePages
import CompoundFileReader
import Foundation

/// The text of an Excel 5.0-2003 workbook (.xls), sheet by sheet, for searching or showing without its layout.
///
/// This reads only the records that hold cells and comments, so it reads workbooks whose other records are damaged. Use it for
/// files from an unknown source, such as email attachments, and give it a limit: every cell can refer to the same long string, so
/// a small file can have a very long text.
public struct SpreadsheetText {
    /// One sheet's text.
    public struct Sheet {
        public let name: String
        /// Whether Excel leaves the sheet out of its tabs.
        public let isHidden: Bool
        /// The cells that aren't empty, with a tab between two cells and a newline after each row. A number is written in full,
        /// without the cell's format. A date or time is written as `SpreadsheetNumberFormat` gives it, such as "2026-12-22 14:30". A
        /// formula gives its result.
        public let cells: String
        /// The text of the sheet's comments and text boxes.
        public let comments: [String]
    }

    /// The sheets, in the order of their tabs. A chart sheet has a name and no cells.
    public let sheets: [Sheet]

    /// Whether all the text was read. False if there was more than the limit.
    public let isComplete: Bool

    /// The name of every sheet, followed by its cells and comments.
    public var text: String {
        return sheets.flatMap { [$0.name, $0.cells] + $0.comments }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Reads a workbook's text.
    /// - Parameters:
    ///   - data: The .xls file.
    ///   - limit: The most UTF-16 code units of cells and comments to read.
    /// - Throws: `OfficeFileError.encrypted` if the workbook needs a password, or another error if it can't be read.
    public init(data: Data, limit: Int = .max) throws {
        let root = try CompoundFile(data: data).rootStorage
        // Excel 97 and later name the stream Workbook, and Excel 5.0 and 95 name it Book. A file saved for both has both.
        guard let storage = root["Workbook"] ?? root["Book"] else {
            throw OfficeFileError.missingStream(name: "Workbook")
        }

        var reader = Reader(input: UncheckedInput(try storage.readData()), remaining: max(limit, 0))
        sheets = try reader.sheets()
        isComplete = !reader.reachedLimit
    }

    private struct Reader {
        /// [MS-XLS] 2.3 Record Enumeration: the records that lead to text.
        private enum RecordType {
            static let formula: UInt16 = 0x0006
            static let eof: UInt16 = 0x000A
            static let note: UInt16 = 0x001C
            static let date1904: UInt16 = 0x0022
            static let filePass: UInt16 = 0x002F
            static let `continue`: UInt16 = 0x003C
            static let codePage: UInt16 = 0x0042
            static let boundSheet: UInt16 = 0x0085
            static let mulRk: UInt16 = 0x00BD
            static let rString: UInt16 = 0x00D6
            static let xf: UInt16 = 0x00E0
            static let sst: UInt16 = 0x00FC
            static let labelSst: UInt16 = 0x00FD
            static let txO: UInt16 = 0x01B6
            static let number: UInt16 = 0x0203
            static let label: UInt16 = 0x0204
            static let string: UInt16 = 0x0207
            static let rk: UInt16 = 0x027E
            static let format: UInt16 = 0x041E
            static let bof: UInt16 = 0x0809
        }

        private struct Record {
            let type: UInt16
            let body: Range<Int>
        }

        let input: UncheckedInput
        var remaining: Int
        var reachedLimit = false
        /// Whether the file is from Excel 97 or later (BIFF8), whose text is Unicode. Earlier text is in the file's code page.
        private var isUnicode = true
        private var codePage: UInt32 = 1252
        private var strings: [String] = []
        /// The number format of each of the workbook's cell formats, which cells refer to by index.
        private var cellFormats: [SpreadsheetNumberFormat] = []
        private var isFrom1904 = false
        /// How many more records to read. A real file reads each record once, so this ends a file whose sheets are all in the same
        /// place.
        private var recordsLeft: Int

        init(input: UncheckedInput, remaining: Int) {
            self.input = input
            self.remaining = remaining
            recordsLeft = input.count / 2
        }

        /// [MS-XLS] 2.1.4: a record's type and size, then its data.
        private mutating func record(at offset: Int) -> Record? {
            guard recordsLeft > 0, let type = try? input.uint16(at: offset), let size = try? input.uint16(at: offset + 2),
                  Int(size) <= input.count - offset - 4 else {
                return nil
            }
            recordsLeft -= 1
            return Record(type: type, body: offset + 4..<offset + 4 + Int(size))
        }

        /// The bodies of a record and of the Continue records after it, which hold what didn't fit.
        private mutating func continued(_ record: Record) -> [Range<Int>] {
            var bodies = [record.body]
            while let next = self.record(at: bodies[bodies.count - 1].upperBound), next.type == RecordType.continue {
                bodies.append(next.body)
            }
            return bodies
        }

        mutating func sheets() throws -> [Sheet] {
            guard let bof = record(at: 0), bof.type == RecordType.bof else {
                throw OfficeFileError.corrupted
            }
            /// [MS-XLS] 2.4.21 BOF. vers is 0x0600 in Excel 97 and later, and 0x0500 in Excel 5.0 and 95.
            isUnicode = try input.uint16(at: bof.body.lowerBound) >= 0x0600

            var places: [(offset: Int, isHidden: Bool, type: UInt8, name: Range<Int>)] = []
            var formats: [UInt16: SpreadsheetNumberFormat] = [:]
            var formatIDs: [UInt16] = []
            var position = bof.body.upperBound
            globals: while let record = self.record(at: position) {
                position = record.body.upperBound
                switch record.type {
                case RecordType.filePass:
                    throw OfficeFileError.encrypted
                case RecordType.codePage where record.body.count >= 2:
                    let value = UInt32(try input.uint16(at: record.body.lowerBound))
                    // Excel's own numbers for the Mac's code page and for Windows Latin 1.
                    codePage = value == 0x8000 ? 10000 : value == 0x8001 ? 1252 : value
                case RecordType.boundSheet where record.body.count >= 7:
                    let start = record.body.lowerBound
                    places.append((try input.offset(at: start), input.bytes[start + 4] & 3 != 0, input.bytes[start + 5], start + 6..<record.body.upperBound))
                case RecordType.sst:
                    let bodies = continued(record)
                    strings = sharedStrings(in: bodies)
                    position = bodies[bodies.count - 1].upperBound
                case RecordType.date1904 where record.body.count >= 2:
                    isFrom1904 = try input.uint16(at: record.body.lowerBound) == 1
                case RecordType.format where record.body.count >= 3:
                    /// [MS-XLS] 2.4.126 Format: the number that cell formats use for it, and its code.
                    formats[try input.uint16(at: record.body.lowerBound)] = SpreadsheetNumberFormat(code: formatCode(in: record.body))
                case RecordType.xf where record.body.count >= 4:
                    /// [MS-XLS] 2.4.353 XF: a font, then a number format.
                    formatIDs.append(try input.uint16(at: record.body.lowerBound + 2))
                case RecordType.eof:
                    break globals
                default:
                    break
                }
            }
            cellFormats = formatIDs.map { formats[$0] ?? SpreadsheetNumberFormat(builtIn: Int($0)) }

            var sheets: [Sheet] = []
            for place in places where !reachedLimit {
                /// [MS-XLS] 2.4.28 BoundSheet8: a type of 0 is a worksheet, 1 a macro sheet, 2 a chart and 6 a Visual Basic module.
                var content = (cells: "", comments: [String]())
                if place.type <= 1 {
                    content = sheet(at: place.offset)
                }
                sheets.append(Sheet(name: sheetName(in: place.name), isHidden: place.isHidden, cells: content.cells, comments: content.comments))
            }
            return sheets
        }

        /// [MS-XLS] 2.5.240 ShortXLUnicodeString, or in Excel 5.0 and 95, a length and that many bytes.
        private func sheetName(in range: Range<Int>) -> String {
            let count = Int(input.bytes[range.lowerBound])
            if isUnicode {
                guard range.count >= 2 else {
                    return ""
                }
                var text = ContinuedInput(input: input, bodies: [range.lowerBound + 1..<range.upperBound])
                let flags = text.byte() ?? 0
                return text.characters(count, isWide: flags & 1 != 0)
            }
            return decode(range.lowerBound + 1..<min(range.lowerBound + 1 + count, range.upperBound))
        }

        /// [MS-XLS] 2.5.294 XLUnicodeString, or in Excel 5.0 and 95, a one-byte length and that many bytes.
        private func formatCode(in range: Range<Int>) -> String {
            if isUnicode {
                return string(in: [range], skipping: 2)
            }
            let start = range.lowerBound + 3
            return decode(start..<min(start + Int(input.bytes[start - 1]), range.upperBound))
        }

        /// A number, or the date or time it stands for in its cell's format.
        private func text(of value: Double, cellFormat: UInt16?) -> String {
            guard let index = cellFormat.map(Int.init), index < cellFormats.count,
                  let date = cellFormats[index].text(of: value, isFrom1904: isFrom1904) else {
                return SpreadsheetText.plain(value)
            }
            return date
        }

        private func decode(_ range: Range<Int>) -> String {
            return CodePages.decodeLeniently(input.bytes[range], codePage: codePage)
        }

        // MARK: - Shared strings

        /// [MS-XLS] 2.4.265 SST: each different string in the workbook's cells. A damaged table gives the strings before the damage.
        private func sharedStrings(in bodies: [Range<Int>]) -> [String] {
            var text = ContinuedInput(input: input, bodies: bodies)
            guard text.skip(4), let count = text.uint32() else {
                return []
            }

            var strings: [String] = []
            while strings.count < count, let string = text.richString() {
                strings.append(string)
            }
            return strings
        }

        // MARK: - Sheets

        /// The cells and comments of the sheet that starts at `offset`.
        private mutating func sheet(at offset: Int) -> (cells: String, comments: [String]) {
            guard let bof = record(at: offset), bof.type == RecordType.bof else {
                return ("", [])
            }

            var cells = CellWriter()
            var comments: [String] = []
            /// A chart in the sheet is a substream of its own, whose numbers repeat the sheet's.
            var depth = 1
            /// The row of the last formula, whose text is in the String record after it.
            var formulaRow: UInt16?
            var position = bof.body.upperBound
            while depth > 0, !reachedLimit, let record = self.record(at: position) {
                position = record.body.upperBound
                let start = record.body.lowerBound
                let size = record.body.count
                switch record.type {
                case RecordType.bof:
                    depth += 1
                case RecordType.eof:
                    depth -= 1
                case _ where depth > 1:
                    break
                case RecordType.labelSst where size >= 10:
                    if let index = try? input.offset(at: start + 6), index < strings.count, let row = try? input.uint16(at: start) {
                        cells.append(limited(strings[index]), row: row)
                    }
                case RecordType.label where size >= 8, RecordType.rString where size >= 8:
                    if let row = try? input.uint16(at: start) {
                        let bodies = continued(record)
                        position = bodies[bodies.count - 1].upperBound
                        cells.append(limited(string(in: bodies, skipping: 6)), row: row)
                    }
                case RecordType.number where size >= 14:
                    if let row = try? input.uint16(at: start), let value = double(at: start + 6) {
                        cells.append(limited(text(of: value, cellFormat: try? input.uint16(at: start + 4))), row: row)
                    }
                case RecordType.rk where size >= 10:
                    if let row = try? input.uint16(at: start), let value = try? input.uint32(at: start + 6) {
                        cells.append(limited(text(of: SpreadsheetText.number(rk: value), cellFormat: try? input.uint16(at: start + 4))), row: row)
                    }
                case RecordType.mulRk where size >= 6:
                    /// [MS-XLS] 2.4.175 MulRk: a row and column, a format and number for each cell, and the last column.
                    if let row = try? input.uint16(at: start) {
                        for index in 0..<(size - 6) / 6 where !reachedLimit {
                            if let value = try? input.uint32(at: start + 6 + index * 6) {
                                let format = try? input.uint16(at: start + 4 + index * 6)
                                cells.append(limited(text(of: SpreadsheetText.number(rk: value), cellFormat: format)), row: row)
                            }
                        }
                    }
                case RecordType.formula where size >= 14:
                    /// [MS-XLS] 2.5.133 FormulaValue: a number, unless the last two bytes are 0xFFFF.
                    formulaRow = nil
                    guard let row = try? input.uint16(at: start) else {
                        break
                    }
                    if (try? input.uint16(at: start + 12)) != 0xFFFF {
                        if let value = double(at: start + 6) {
                            cells.append(limited(text(of: value, cellFormat: try? input.uint16(at: start + 4))), row: row)
                        }
                    } else if input.bytes[start + 6] == 0 {
                        formulaRow = row
                    } else if input.bytes[start + 6] == 1 {
                        cells.append(limited(input.bytes[start + 8] == 0 ? "FALSE" : "TRUE"), row: row)
                    }
                case RecordType.string where size >= 2:
                    let bodies = continued(record)
                    position = bodies[bodies.count - 1].upperBound
                    if let row = formulaRow {
                        cells.append(limited(string(in: bodies, skipping: 0)), row: row)
                        formulaRow = nil
                    }
                case RecordType.txO where size >= 14 && isUnicode:
                    /// [MS-XLS] 2.4.329 TxO: the length of the text, which is in the Continue records, before its formatting.
                    let bodies = continued(record)
                    position = bodies[bodies.count - 1].upperBound
                    if let count = try? input.uint16(at: start + 10), count > 0, bodies.count > 1 {
                        var text = ContinuedInput(input: input, bodies: Array(bodies.dropFirst()))
                        let flags = text.byte() ?? 0
                        comments.append(limited(SpreadsheetText.cleaned(text.characters(Int(count), isWide: flags & 1 != 0))))
                    }
                case RecordType.note where size >= 6 && !isUnicode:
                    // Later versions keep a comment's text in a TxO, and only its author here.
                    if let count = try? input.uint16(at: start + 4) {
                        comments.append(limited(SpreadsheetText.cleaned(decode(start + 6..<min(start + 6 + Int(count), record.body.upperBound)))))
                    }
                default:
                    break
                }
            }
            return (cells.text, comments.filter { !$0.isEmpty })
        }

        /// A string that has a 16-bit length, after the first bytes of a record: [MS-XLS] 2.5.294 XLUnicodeString, or in Excel 5.0
        /// and 95, that many bytes.
        private func string(in bodies: [Range<Int>], skipping: Int) -> String {
            var text = ContinuedInput(input: input, bodies: bodies)
            guard text.skip(skipping), let count = text.uint16() else {
                return ""
            }
            if isUnicode {
                let flags = text.byte() ?? 0
                return text.characters(Int(count), isWide: flags & 1 != 0)
            }
            let start = bodies[0].lowerBound + skipping + 2
            return decode(start..<min(start + Int(count), bodies[0].upperBound))
        }

        private func double(at offset: Int) -> Double? {
            guard let low = try? input.uint32(at: offset), let high = try? input.uint32(at: offset + 4) else {
                return nil
            }
            return Double(bitPattern: UInt64(high) << 32 | UInt64(low))
        }

        /// As much of the text as the limit leaves.
        private mutating func limited(_ text: String) -> String {
            let count = text.utf16.count
            guard count > remaining else {
                remaining -= count
                return text
            }
            reachedLimit = true
            let start = String(decoding: text.utf16.prefix(remaining), as: UTF16.self)
            remaining = 0
            return start
        }
    }

    /// Puts tabs between the cells of a row, and a newline after it.
    private struct CellWriter {
        private(set) var text = ""
        private var row: UInt16?

        mutating func append(_ cell: String, row: UInt16) {
            let cell = SpreadsheetText.cleaned(cell)
            guard !cell.isEmpty else {
                return
            }
            if let last = self.row {
                text += last == row ? "\t" : "\n"
            }
            self.row = row
            text += cell
        }
    }

    /// Text without control characters. A line break in a cell is a newline.
    private static func cleaned(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { $0.value < 0x20 && $0 != "\n" && $0 != "\t" }) else {
            return text
        }
        let unix = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: unix.unicodeScalars.filter { $0.value >= 0x20 || $0 == "\n" || $0 == "\t" })
        return String(scalars)
    }

    /// [MS-XLS] 2.5.217 RkNumber: the high 30 bits of a floating-point number or a 30-bit integer, which may be a hundred times the
    /// value.
    private static func number(rk: UInt32) -> Double {
        let isInteger = rk & 2 != 0
        let value = isInteger ? Double(Int32(bitPattern: rk) >> 2) : Double(bitPattern: UInt64(rk & 0xFFFF_FFFC) << 32)
        return rk & 1 != 0 ? value / 100 : value
    }

    /// A number without a decimal point if it's whole.
    private static func plain(_ value: Double) -> String {
        guard value.isFinite else {
            return ""
        }
        return value == value.rounded() && abs(value) < 1e15 ? String(Int64(value)) : "\(value)"
    }
}

/// Reads the text of a record that goes on in Continue records. Where characters are cut by the end of a record, the next one starts
/// with a byte that says whether the rest have one byte or two ([MS-XLS] 2.5.293).
private struct ContinuedInput {
    private let input: UncheckedInput
    private let bodies: [Range<Int>]
    private var index = 0
    private var position: Int

    init(input: UncheckedInput, bodies: [Range<Int>]) {
        self.input = input
        self.bodies = bodies
        position = bodies.first?.lowerBound ?? 0
    }

    /// Moves to the next record if this one is finished. False at the end.
    private mutating func advance() -> Bool {
        while index < bodies.count, position >= bodies[index].upperBound {
            index += 1
            position = index < bodies.count ? bodies[index].lowerBound : position
        }
        return index < bodies.count
    }

    mutating func byte() -> UInt8? {
        guard advance() else {
            return nil
        }
        position += 1
        return input.bytes[position - 1]
    }

    mutating func uint16() -> UInt16? {
        guard let low = byte(), let high = byte() else {
            return nil
        }
        return UInt16(low) | UInt16(high) << 8
    }

    mutating func uint32() -> UInt32? {
        guard let low = uint16(), let high = uint16() else {
            return nil
        }
        return UInt32(low) | UInt32(high) << 16
    }

    mutating func skip(_ count: Int) -> Bool {
        var left = count
        while left > 0 {
            guard advance() else {
                return false
            }
            let step = min(left, bodies[index].upperBound - position)
            position += step
            left -= step
        }
        return true
    }

    /// Up to `count` characters, or fewer if the records end first.
    mutating func characters(_ count: Int, isWide: Bool) -> String {
        var isWide = isWide
        var units: [UInt16] = []
        while units.count < count, index < bodies.count {
            if position >= bodies[index].upperBound {
                guard advance() else {
                    break
                }
                isWide = input.bytes[position] & 1 != 0
                position += 1
                continue
            }
            let available = bodies[index].upperBound - position
            if isWide {
                let read = min(count - units.count, available / 2)
                for unit in 0..<read {
                    units.append(UInt16(input.bytes[position + unit * 2]) | UInt16(input.bytes[position + unit * 2 + 1]) << 8)
                }
                // An odd byte at the end of a record isn't part of a character.
                position = read == 0 ? bodies[index].upperBound : position + read * 2
            } else {
                let read = min(count - units.count, available)
                units.append(contentsOf: input.bytes[position..<position + read].map { UInt16($0) })
                position += read
            }
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// [MS-XLS] 2.5.293 XLUnicodeRichExtendedString, without its formatting and phonetic text. Nil if the records end before it does.
    mutating func richString() -> String? {
        guard let count = uint16(), let flags = byte() else {
            return nil
        }
        var skipped = 0
        if flags & 0x08 != 0 {
            guard let runs = uint16() else {
                return nil
            }
            skipped += Int(runs) * 4
        }
        if flags & 0x04 != 0 {
            guard let size = uint32(), let value = Int(exactly: size), value <= input.count else {
                return nil
            }
            skipped += value
        }
        let text = characters(Int(count), isWide: flags & 1 != 0)
        return skip(skipped) ? text : nil
    }
}
