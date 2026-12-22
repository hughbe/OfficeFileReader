import Foundation
import XCTest
import OfficeFileReader

final class SpreadsheetNumberFormatTests: XCTestCase {
    func testCodes() {
        func kind(_ code: String) -> String {
            let format = SpreadsheetNumberFormat(code: code)
            return (format.hasDate ? "date" : "") + (format.hasTime ? "time" : "") + (format.isElapsedTime ? "+" : "")
        }
        for code in ["dd/mm/yyyy", "mmm-yy", "MMMM", "[$-F800]dddd, mmmm dd, yyyy", "yyyy\\-mm\\-dd;@", "d\".\" m\".\"", "[Red]d mmm"] {
            XCTAssertEqual(kind(code), "date", code)
        }
        for code in ["h:mm", "mm:ss.0", "[$-409]h:mm\\ AM/PM;@"] {
            XCTAssertEqual(kind(code), "time", code)
        }
        XCTAssertEqual(kind("m/d/yy h:mm"), "datetime")
        XCTAssertEqual(kind("[h]:mm:ss"), "time+")
        XCTAssertEqual(kind("[mm]:ss"), "time+")
        for code in ["General", "GENERAL", "0.00E+00", "#,##0.00", "\"days\" 0", "[Red]0", "[$USD] 0", "0\\d", "0_d", "@", "", "0;[h]", "\"open", "[h"] {
            XCTAssertEqual(kind(code), code == "[h" ? "time+" : "", code)
        }
    }

    func testDates() {
        let date = SpreadsheetNumberFormat(builtIn: 14)
        let dates: [(Double, String)] = [
            (1, "1900-01-01"), (59, "1900-02-28"), (60, "1900-02-29"), (61, "1900-03-01"), (36526, "2000-01-01"), (36585, "2000-02-29"),
            (46378, "2026-12-22"), (73050, "2099-12-31"), (73110, "2100-03-01"), (2_958_465, "9999-12-31")
        ]
        for (value, text) in dates {
            XCTAssertEqual(date.text(of: value), text)
        }
        XCTAssertEqual(date.text(of: 0, isFrom1904: true), "1904-01-01")
        XCTAssertEqual(date.text(of: 59, isFrom1904: true), "1904-02-29")
        for value in [-1, 2_958_466, .infinity, .nan] {
            XCTAssertNil(date.text(of: value))
        }
        XCTAssertNil(SpreadsheetNumberFormat(builtIn: 2).text(of: 46378))
    }

    /// Each day until 2100 against Foundation's calendar.
    func testEveryDay() throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let start = try XCTUnwrap(formatter.date(from: "1899-12-30"))
        let format = SpreadsheetNumberFormat(builtIn: 14)
        for day in 61..<73_051 {
            let expected = formatter.string(from: start.addingTimeInterval(Double(day) * 86_400))
            if format.text(of: Double(day)) != expected {
                return XCTFail("Day \(day) isn't \(expected)")
            }
        }
    }

    func testTimes() {
        let dateAndTime = SpreadsheetNumberFormat(builtIn: 22)
        XCTAssertEqual(dateAndTime.text(of: 46378.5), "2026-12-22 12:00")
        XCTAssertEqual(dateAndTime.text(of: 46378.604340277776), "2026-12-22 14:30:15")
        // Less than half a second before midnight.
        XCTAssertEqual(dateAndTime.text(of: 46378.999999), "2026-12-23 00:00")
        XCTAssertEqual(SpreadsheetNumberFormat(code: "h:mm").text(of: 46378.25), "06:00")
        XCTAssertEqual(SpreadsheetNumberFormat(code: "[h]:mm").text(of: 1.5), "36:00")
    }
}
