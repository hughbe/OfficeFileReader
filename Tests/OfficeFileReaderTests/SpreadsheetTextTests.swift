import CompoundFileReader
import Foundation
import XCTest
@testable import OfficeFileReader

/// Resources/spreadsheet97.xls was made for these tests, and saved by LibreOffice.
final class SpreadsheetTextTests: XCTestCase {
    func testExcel97() throws {
        let workbook = try SpreadsheetText(data: getData(name: "spreadsheet97", fileExtension: "xls"))
        XCTAssertEqual(workbook.sheets.map(\.name), ["Rechnungen", "Notes & terms"])
        XCTAssertEqual(workbook.sheets.map(\.isHidden), [false, false])
        XCTAssertEqual(workbook.sheets[0].cells.components(separatedBy: "\n"), [
            "Invoice\tKundennummer\tBetrag",
            "Contoso Ltd\tK-20461\t1234.5",
            "Zürich GmbH\tK-20462\t-42",
            "Ελλάδα 日本語 😀\tK-20463\t0.1",
            "Total\t1192.6"
        ])
        XCTAssertEqual(workbook.sheets[1].comments, ["Checked by Anna"])
        XCTAssertTrue(workbook.isComplete)

        // The strings of the second sheet don't fit in one record.
        let rows = workbook.sheets[1].cells.components(separatedBy: "\n")
        XCTAssertEqual(rows.count, 121)
        for index in 0..<120 {
            XCTAssertEqual(rows[index + 1], "Line \(index) of a long list: " + String(repeating: "lorem ipsum dolor sit amet ", count: 8) + "ß\(index)")
        }
    }

    func testStopsAtTheLimit() throws {
        let data = try getData(name: "spreadsheet97", fileExtension: "xls")
        let start = try SpreadsheetText(data: data, limit: 10)
        XCTAssertEqual(start.sheets.map(\.cells), ["Invoice\tKun"])
        XCTAssertFalse(start.isComplete)
        XCTAssertEqual(try SpreadsheetText(data: data, limit: 0).sheets.map(\.cells), [""])
    }

    /// Excel 5.0 and 95 keep text in the file's code page, and each string in its cell.
    func testExcel95() throws {
        let greek: [UInt8] = [0xC5, 0xEB, 0xEB, 0xDC, 0xE4, 0xE1]
        let sheet = record(0x0809, u16(0x0500) + u16(0x0010) + [0, 0, 0, 0])
            + record(0x0204, u16(0) + u16(0) + u16(0) + u16(6) + greek)
            + record(0x0203, u16(0) + u16(1) + u16(0) + f64(2.5))
            // 7, then 1.23 stored as 123 hundredths.
            + record(0x00BD, u16(1) + u16(0) + u16(0) + u32(7 << 2 | 2) + u16(0) + u32(123 << 2 | 3) + u16(1))
            + record(0x0006, u16(2) + u16(0) + u16(0) + [0, 0, 0, 0, 0, 0, 0xFF, 0xFF] + [UInt8](repeating: 0, count: 8))
            + record(0x0207, u16(6) + greek)
            + record(0x0006, u16(2) + u16(1) + u16(0) + [1, 0, 1, 0, 0, 0, 0xFF, 0xFF] + [UInt8](repeating: 0, count: 8))
            + record(0x001C, u16(0) + u16(0) + u16(6) + greek)
            + record(0x000A, [])
        let start = record(0x0809, u16(0x0500) + u16(0x0005) + [0, 0, 0, 0]) + record(0x0042, u16(1253))
        let end = record(0x000A, [])
        let offset = start.count + 4 + 7 + 6 + end.count
        let stream = start + record(0x0085, u32(UInt32(offset)) + [1, 0, 6] + greek) + end + sheet

        let workbook = try SpreadsheetText(data: file("Book", stream))
        XCTAssertEqual(workbook.sheets.map(\.name), ["Ελλάδα"])
        XCTAssertEqual(workbook.sheets.map(\.isHidden), [true])
        XCTAssertEqual(workbook.sheets[0].cells, "Ελλάδα\t2.5\n7\t1.23\nΕλλάδα\tTRUE")
        XCTAssertEqual(workbook.sheets[0].comments, ["Ελλάδα"])
        XCTAssertEqual(workbook.text, "Ελλάδα\nΕλλάδα\t2.5\n7\t1.23\nΕλλάδα\tTRUE\nΕλλάδα")
    }

    /// A string that goes on in a second record can change there from one byte a character to two.
    func testStringInTwoRecords() throws {
        let bof = record(0x0809, u16(0x0600) + u16(0x0005) + [UInt8](repeating: 0, count: 12))
        let offset = bof.count + 13 + 4
        let sheet = bof + record(0x0006, u16(0) + u16(0) + u16(0) + [0, 0, 0, 0, 0, 0, 0xFF, 0xFF] + [UInt8](repeating: 0, count: 8))
            + record(0x0207, u16(6) + [0] + Array("Paid".utf8)) + record(0x003C, [1] + u16(0x20AC) + u16(0x0031))
            // A formula whose result is an error has no text.
            + record(0x0006, u16(0) + u16(1) + u16(0) + [2, 0, 7, 0, 0, 0, 0xFF, 0xFF] + [UInt8](repeating: 0, count: 8))
            // A chart's numbers aren't the sheet's.
            + bof + record(0x0203, u16(0) + u16(1) + u16(0) + f64(99)) + record(0x000A, [])
            + record(0x0203, u16(1) + u16(0) + u16(0) + f64(0.05)) + record(0x000A, [])
        let stream = bof + record(0x0085, u32(UInt32(offset)) + [0, 0, 1, 0, 0x41]) + record(0x000A, []) + sheet
        XCTAssertEqual(try SpreadsheetText(data: file("Workbook", stream)).sheets.map(\.cells), ["Paid€1\n0.05"])
    }

    /// Dates and times are numbers whose cells have a date format, which is one of Excel's own or one in the workbook.
    func testDates() throws {
        for version: UInt16 in [0x0500, 0x0600] {
            for isFrom1904 in [false, true] {
                let code = Array("dd/mm/yyyy hh:mm".utf8)
                let length = version == 0x0600 ? u16(UInt16(code.count)) + [0] : [UInt8(code.count)]
                let globals = record(0x0809, u16(version) + u16(0x0005) + [UInt8](repeating: 0, count: 12))
                    + record(0x0022, u16(isFrom1904 ? 1 : 0)) + record(0x041E, u16(164) + length + code)
                    + [0, 14, 164, 20, 4].flatMap { record(0x00E0, u16(0) + u16($0) + [UInt8](repeating: 0, count: 16)) }
                let name: [UInt8] = version == 0x0600 ? [1, 0, 0x41] : [1, 0x41]
                let offset = globals.count + 4 + 6 + name.count + 4
                let day: UInt32 = isFrom1904 ? 44916 : 46378
                let sheet = record(0x0809, u16(version) + u16(0x0010) + [UInt8](repeating: 0, count: 12))
                    + record(0x0203, u16(0) + u16(0) + u16(2) + f64(Double(day) + 0.6041666667))
                    + record(0x027E, u16(0) + u16(1) + u16(1) + u32(day << 2 | 2))
                    + record(0x00BD, u16(1) + u16(0) + u16(0) + u32(day << 2 | 2) + u16(1) + u32(day << 2 | 2) + u16(1))
                    + record(0x0006, u16(2) + u16(0) + u16(3) + f64(0.75) + [UInt8](repeating: 0, count: 8))
                    // An amount, and a format that isn't in the workbook.
                    + record(0x0203, u16(2) + u16(1) + u16(4) + f64(1234.5)) + record(0x0203, u16(2) + u16(2) + u16(99) + f64(8))
                    + record(0x000A, [])
                let stream = globals + record(0x0085, u32(UInt32(offset)) + [0, 0] + name) + record(0x000A, []) + sheet
                let workbook = try SpreadsheetText(data: file(version == 0x0600 ? "Workbook" : "Book", stream))
                XCTAssertEqual(workbook.sheets.map(\.cells), ["2026-12-22 14:30\t2026-12-22\n\(day)\t2026-12-22\n18:00\t1234.5\t8"])
            }
        }
    }

    func testEncryptedWorkbook() throws {
        let stream = record(0x0809, u16(0x0600) + u16(0x0005) + [UInt8](repeating: 0, count: 12)) + record(0x002F, u16(1) + [UInt8](repeating: 0, count: 52))
        XCTAssertThrowsError(try SpreadsheetText(data: file("Workbook", stream))) { error in
            guard case OfficeFileError.encrypted = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    /// Every sheet is in the same place, and every cell has the same string.
    func testRepeatedSheetsEnd() throws {
        let bof = record(0x0809, u16(0x0600) + u16(0x0005) + [UInt8](repeating: 0, count: 12))
        let strings = record(0x00FC, u32(1) + u32(1) + u16(4000) + [0] + [UInt8](repeating: 0x41, count: 4000))
        let places = 2000
        let offset = bof.count + strings.count + places * 13 + 4
        let bounds = record(0x0085, u32(UInt32(offset)) + [0, 0, 1, 0, 0x41])
        XCTAssertEqual(bounds.count, 13)
        let cells = (0..<2000).flatMap { record(0x00FD, u16(UInt16($0)) + u16(0) + u16(0) + u32(0)) }
        let stream = bof + strings + (0..<places).flatMap { _ in bounds } + record(0x000A, []) + bof + cells + record(0x000A, [])
        let workbook = try SpreadsheetText(data: file("Workbook", stream), limit: 100_000)
        XCTAssertEqual(workbook.sheets.count, 1)
        XCTAssertFalse(workbook.isComplete)
    }

    func testAnotherKindOfFile() throws {
        XCTAssertThrowsError(try SpreadsheetText(data: getData(name: "Hello World", fileExtension: "doc")))
        XCTAssertThrowsError(try SpreadsheetText(data: Data()))
        XCTAssertThrowsError(try SpreadsheetText(data: file("Workbook", [])))
    }

    /// Changes the stream at random places. The text may be wrong or missing, but reading it must not crash or hang.
    func testDamagedFiles() throws {
        let root = try CompoundFile(data: getData(name: "spreadsheet97", fileExtension: "xls")).rootStorage
        let original = [UInt8](try XCTUnwrap(root["Workbook"]).readData())
        var state: UInt64 = 88172645463325252
        func random(_ bound: Int) -> Int {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state % UInt64(bound))
        }
        for round in 0..<300 {
            // Every other time, only the start, which has the sheets' places and the first strings.
            let end = round % 2 == 0 ? original.count : 6000
            var bytes = original
            for _ in 0..<20 {
                bytes[random(end)] = [0x00, 0x01, 0x7F, 0x80, 0xFF][random(5)]
            }
            _ = try? SpreadsheetText(data: file("Workbook", bytes), limit: 100_000)
        }
    }

    // MARK: - Making files

    private func file(_ name: String, _ stream: [UInt8]) throws -> Data {
        var writer = CompoundFileWriter()
        writer.root.addStream(name, data: Data(stream))
        return try writer.data()
    }

    private func record(_ type: UInt16, _ body: [UInt8]) -> [UInt8] {
        return u16(type) + u16(UInt16(body.count)) + body
    }

    private func u16(_ value: UInt16) -> [UInt8] {
        return [UInt8(value & 0xFF), UInt8(value >> 8)]
    }

    private func u32(_ value: UInt32) -> [UInt8] {
        return u16(UInt16(value & 0xFFFF)) + u16(UInt16(value >> 16))
    }

    private func f64(_ value: Double) -> [UInt8] {
        return u32(UInt32(truncatingIfNeeded: value.bitPattern)) + u32(UInt32(value.bitPattern >> 32))
    }
}
