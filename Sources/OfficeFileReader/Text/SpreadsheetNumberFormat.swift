//
//  SpreadsheetNumberFormat.swift
//
//
//  Created by Hugh Bellamy on 22/12/2026.
//

/// Whether a cell's number format shows a date or a time, for turning the number a workbook stores into text.
///
/// Excel stores a date as the number of days since the start of 1900, or of 1904 in some workbooks from a Mac, and a time as a part of
/// a day. Only the cell's format says that the number is a date. This works for the formats of .xls and .xlsx files.
public struct SpreadsheetNumberFormat: Sendable, Equatable {
    /// Whether the format shows a day, a month or a year.
    public let hasDate: Bool
    /// Whether the format shows hours, minutes or seconds.
    public let hasTime: Bool
    /// Whether the hours, minutes or seconds go on past a day, as in "[h]:mm".
    public let isElapsedTime: Bool

    private init(hasDate: Bool, hasTime: Bool, isElapsedTime: Bool = false) {
        self.hasDate = hasDate
        self.hasTime = hasTime
        self.isElapsedTime = isElapsedTime
    }

    /// One of Excel's own formats, by its number ([ECMA-376] Part 1, 18.8.30, numFmtId). Formats 27 to 36 and 50 to 58 are dates in the
    /// East Asian versions of Excel. A workbook has the codes of its other formats.
    public init(builtIn id: Int) {
        switch id {
        case 14...17, 27...31, 36, 50...54, 57, 58: self.init(hasDate: true, hasTime: false)
        case 18...21, 32...35, 45, 47, 55, 56: self.init(hasDate: false, hasTime: true)
        case 22: self.init(hasDate: true, hasTime: true)
        case 46: self.init(hasDate: false, hasTime: true, isElapsedTime: true)
        default: self.init(hasDate: false, hasTime: false)
        }
    }

    /// A format's code, such as "dd/mm/yyyy hh:mm".
    public init(code: String) {
        var letters: Set<Character> = []
        var isElapsedTime = false
        var characters = code.lowercased()[...]
        // The codes after the first semicolon are for negative numbers, zero and text.
        loop: while let character = characters.popFirst() {
            switch character {
            case ";":
                break loop
            case "\"":
                // Text shown as it is.
                while let next = characters.popFirst(), next != "\"" {}
            case "\\", "_", "*":
                // The next character is shown as it is, or gives the width of a space, or fills the cell.
                _ = characters.popFirst()
            case "[":
                // A color, a condition, a language, or hours, minutes or seconds that go on past a day.
                var content = ""
                while let next = characters.popFirst(), next != "]" {
                    content.append(next)
                }
                if let unit = content.first, "hms".contains(unit), content.allSatisfy({ $0 == unit }) {
                    isElapsedTime = true
                    letters.insert("h")
                }
            case "g" where characters.hasPrefix("eneral"):
                characters = characters.dropFirst(6)
            case "y", "m", "d", "h", "s":
                letters.insert(character)
            default:
                break
            }
        }
        let hasTime = letters.contains("h") || letters.contains("s")
        // An "m" is minutes next to hours or seconds, and otherwise months.
        let hasDate = letters.contains("y") || letters.contains("d") || letters.contains("m") && !hasTime
        self.init(hasDate: hasDate, hasTime: hasTime, isElapsedTime: isElapsedTime && !hasDate)
    }

    /// A number as a date and time, such as "2026-12-22", "2026-12-22 14:30" or "14:30:15", whichever parts the format shows. Nil if the
    /// format isn't for dates or times, or if the number is outside the years Excel can show.
    public func text(of value: Double, isFrom1904: Bool = false) -> String? {
        guard hasDate || hasTime, value >= 0, value < 2_958_466 else {
            return nil
        }

        // Part of a day in seconds, which can round up to the next day.
        var day = Int(value.rounded(.down))
        var seconds = Int(((value - Double(day)) * 86_400).rounded())
        if seconds == 86_400 {
            day += 1
            seconds = 0
        }

        var parts: [String] = []
        if hasDate {
            parts.append(Self.date(day, isFrom1904: isFrom1904))
        }
        if hasTime {
            let hours = seconds / 3600 + (isElapsedTime ? day * 24 : 0)
            var time = "\(Self.padded(hours)):\(Self.padded(seconds / 60 % 60))"
            if seconds % 60 != 0 {
                time += ":\(Self.padded(seconds % 60))"
            }
            parts.append(time)
        }
        return parts.joined(separator: " ")
    }

    private static func date(_ day: Int, isFrom1904: Bool) -> String {
        // Excel counts 29 February 1900, which there wasn't, as day 60. Day 0 is shown as 0 January 1900.
        if !isFrom1904, day == 60 {
            return "1900-02-29"
        }
        if !isFrom1904, day == 0 {
            return "1900-01-00"
        }
        // Days since 1 March of the year 0, which starts a 400-year cycle with each leap day at the end of its year.
        let shifted = day + (isFrom1904 ? 695_361 : day < 60 ? 693_900 : 693_899)
        let era = shifted / 146_097
        let dayOfEra = shifted % 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let month = (5 * dayOfYear + 2) / 153
        let year = era * 400 + yearOfEra + (month >= 10 ? 1 : 0)
        return "\(year)-\(padded(month < 10 ? month + 3 : month - 9))-\(padded(dayOfYear - (153 * month + 2) / 5 + 1))"
    }

    private static func padded(_ value: Int) -> String {
        return value < 10 ? "0\(value)" : "\(value)"
    }
}
