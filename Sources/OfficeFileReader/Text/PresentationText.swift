//
//  PresentationText.swift
//
//
//  Created by Hugh Bellamy on 22/12/2026.
//

import CompoundFileReader
import Foundation

/// The text of a PowerPoint 97-2003 presentation (.ppt), slide by slide, for searching or showing without its layout.
///
/// This reads only the records that hold text, so it's quicker than `PptFile` and reads presentations whose other records are
/// damaged. Use it for files from an unknown source, such as email attachments.
public struct PresentationText {
    /// One slide's text.
    public struct Slide {
        /// The text of the slide's title, body and other shapes. Paragraphs end with a newline.
        public let text: String
        /// The text of the slide's notes page, or an empty string if it has none.
        public let notes: String
    }

    /// The slides, in the order they're shown.
    public let slides: [Slide]

    /// Whether all the text was read. False if there was more than the limit.
    public let isComplete: Bool

    /// The text of every slide followed by its notes.
    public var text: String {
        return slides.flatMap { [$0.text, $0.notes] }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Reads a presentation's text.
    /// - Parameters:
    ///   - data: The .ppt file.
    ///   - limit: The most UTF-16 code units to read.
    /// - Throws: `OfficeFileError.encrypted` if the presentation needs a password, or another error if it can't be read.
    public init(data: Data, limit: Int = .max) throws {
        let root = try CompoundFile(data: data).rootStorage
        guard let userStorage = root["Current User"] else {
            throw OfficeFileError.missingStream(name: "Current User")
        }
        guard let documentStorage = root["PowerPoint Document"] else {
            throw OfficeFileError.missingStream(name: "PowerPoint Document")
        }

        /// [MS-PPT] 2.3.2 CurrentUserAtom. The header token says whether the document is encrypted.
        let user = UncheckedInput(try userStorage.readData())
        guard try user.uint32(at: 12) != 0xF3D1_C4DF else {
            throw OfficeFileError.encrypted
        }

        var reader = Reader(input: UncheckedInput(try documentStorage.readData()), remaining: max(limit, 0))
        slides = try reader.slides(from: try user.offset(at: 16))
        isComplete = !reader.reachedLimit
    }

    /// The records of the PowerPoint Document stream.
    private struct Reader {
        /// [MS-PPT] 2.13.24 RecordType: the records that lead to text.
        private enum RecordType {
            static let document: UInt16 = 0x03E8
            static let slide: UInt16 = 0x03EE
            static let slideAtom: UInt16 = 0x03EF
            static let notes: UInt16 = 0x03F0
            static let slidePersistAtom: UInt16 = 0x03F3
            static let slideListWithText: UInt16 = 0x0FF0
            static let textCharsAtom: UInt16 = 0x0FA0
            static let textBytesAtom: UInt16 = 0x0FA8
            static let userEditAtom: UInt16 = 0x0FF5
            static let persistDirectoryAtom: UInt16 = 0x1772
        }

        private struct Record {
            let version: UInt16
            let instance: UInt16
            let type: UInt16
            let body: Range<Int>

            var isContainer: Bool { version == 0xF }
        }

        let input: UncheckedInput
        var remaining: Int
        var reachedLimit = false
        /// How many more records to read. A real file reads each record once or twice, so this ends a file whose slides all
        /// refer to the same records.
        private var recordsLeft: Int

        init(input: UncheckedInput, remaining: Int) {
            self.input = input
            self.remaining = remaining
            recordsLeft = input.count / 2
        }

        /// [MS-PPT] 2.3.1 RecordHeader. The body ends no later than `end`.
        private func record(at offset: Int, end: Int) throws -> Record {
            let flags = try input.uint16(at: offset)
            let type = try input.uint16(at: offset + 2)
            let count = try input.offset(at: offset + 4)
            let start = offset + 8
            guard start <= end, count <= end - start else {
                throw OfficeFileError.corrupted
            }
            return Record(version: flags & 0xF, instance: flags >> 4, type: type, body: start..<start + count)
        }

        /// The records in `range`, as far as they can be read.
        private mutating func records(in range: Range<Int>) -> [Record] {
            var records: [Record] = []
            var position = range.lowerBound
            while position < range.upperBound, recordsLeft > 0, let record = try? record(at: position, end: range.upperBound) {
                recordsLeft -= 1
                records.append(record)
                position = record.body.upperBound
            }
            return records
        }

        mutating func slides(from currentEdit: Int) throws -> [Slide] {
            let (offsets, documentID) = try persistDirectory(from: currentEdit)
            func object(_ id: UInt32, _ type: UInt16) -> Record? {
                guard let offset = offsets[id], let record = try? record(at: offset, end: input.count), record.type == type else {
                    return nil
                }
                return record
            }

            guard let document = object(documentID, RecordType.document) else {
                throw OfficeFileError.corrupted
            }

            /// [MS-PPT] 2.4.14.3 SlideListWithTextContainer: instance 0 lists the slides, 1 the masters and 2 the notes. Each
            /// SlidePersistAtom is followed by the text of that slide's title and body placeholders.
            var entries: [(persistID: UInt32, outline: [Record])] = []
            var notes: [UInt32: UInt32] = [:]
            for list in records(in: document.body) where list.type == RecordType.slideListWithText && list.isContainer {
                for child in records(in: list.body) {
                    switch (list.instance, child.type) {
                    case (0, RecordType.slidePersistAtom):
                        entries.append((try input.uint32(at: child.body.lowerBound), []))
                    case (0, RecordType.textCharsAtom), (0, RecordType.textBytesAtom):
                        if !entries.isEmpty {
                            entries[entries.count - 1].outline.append(child)
                        }
                    case (2, RecordType.slidePersistAtom) where child.body.count >= 16:
                        notes[try input.uint32(at: child.body.lowerBound + 12)] = try input.uint32(at: child.body.lowerBound)
                    default:
                        break
                    }
                }
            }

            var slides: [Slide] = []
            for entry in entries where !reachedLimit {
                var paragraphs = entry.outline.compactMap { text(of: $0) }
                var notesText: [String] = []
                if let slide = object(entry.persistID, RecordType.slide) {
                    paragraphs += texts(in: slide.body)
                    /// [MS-PPT] 2.5.2 SlideAtom. notesIdRef follows the geometry, placeholders and master.
                    if let atom = records(in: slide.body).first(where: { $0.type == RecordType.slideAtom }), atom.body.count >= 20,
                       let notesID = notes[try input.uint32(at: atom.body.lowerBound + 16)],
                       let page = object(notesID, RecordType.notes) {
                        notesText = texts(in: page.body)
                    }
                }
                slides.append(Slide(text: paragraphs.joined(separator: "\n"), notes: notesText.joined(separator: "\n")))
            }
            return slides
        }

        /// [MS-PPT] 2.1.2: where each persist object is, and the document's ID. The newest edit comes first, and links to the
        /// one before it. A damaged file can link an edit to itself, so each is read once.
        private func persistDirectory(from currentEdit: Int) throws -> (offsets: [UInt32: Int], documentID: UInt32) {
            var offsets: [UInt32: Int] = [:]
            var documentID: UInt32?
            var visited: Set<Int> = []
            var position = currentEdit
            while visited.insert(position).inserted {
                let edit = try record(at: position, end: input.count)
                guard edit.type == RecordType.userEditAtom, edit.body.count >= 28 else {
                    throw OfficeFileError.corrupted
                }
                if documentID == nil {
                    // An edit of an encrypted presentation also refers to its CryptSession10Container.
                    guard edit.body.count < 32 else {
                        throw OfficeFileError.encrypted
                    }
                    documentID = try input.uint32(at: edit.body.lowerBound + 16)
                }

                let directory = try record(at: try input.offset(at: edit.body.lowerBound + 12), end: input.count)
                guard directory.type == RecordType.persistDirectoryAtom else {
                    throw OfficeFileError.corrupted
                }
                var entry = directory.body.lowerBound
                while entry <= directory.body.upperBound - 4 {
                    let header = try input.uint32(at: entry)
                    let first = header & 0xF_FFFF
                    let count = Int(header >> 20)
                    entry += 4
                    guard count <= (directory.body.upperBound - entry) / 4 else {
                        throw OfficeFileError.corrupted
                    }
                    for index in 0..<count where offsets[first + UInt32(index)] == nil {
                        offsets[first + UInt32(index)] = try input.offset(at: entry + index * 4)
                    }
                    entry += count * 4
                }

                position = try input.offset(at: edit.body.lowerBound + 8)
                if position == 0 {
                    break
                }
            }

            guard let documentID = documentID else {
                throw OfficeFileError.corrupted
            }
            return (offsets, documentID)
        }

        /// The text in `range` and in the containers it holds, in order. Every byte belongs to one container at each depth, and
        /// a real file nests only a few deep.
        private mutating func texts(in range: Range<Int>, depth: Int = 0) -> [String] {
            var found: [String] = []
            for record in records(in: range) where !reachedLimit {
                if record.isContainer {
                    if depth < 32 {
                        found += texts(in: record.body, depth: depth + 1)
                    }
                } else if let text = text(of: record) {
                    found.append(text)
                }
            }
            return found
        }

        /// The text of a TextCharsAtom or TextBytesAtom, or nil for another record or one with no text.
        private mutating func text(of record: Record) -> String? {
            let width: Int
            switch record.type {
            case RecordType.textCharsAtom: width = 2
            case RecordType.textBytesAtom: width = 1
            default: return nil
            }
            let count = min(record.body.count / width, remaining)
            if count < record.body.count / width {
                reachedLimit = true
            }
            remaining -= count

            let start = record.body.lowerBound
            var scalars = String.UnicodeScalarView()
            if width == 2 {
                scalars = input.utf16(start..<start + count * 2).unicodeScalars
            } else {
                // Each byte is the low byte of a UTF-16 character.
                scalars.append(contentsOf: input.bytes[start..<start + count].map { Unicode.Scalar($0) })
            }
            var text = String.UnicodeScalarView()
            for scalar in scalars {
                switch scalar.value {
                case 0x0A...0x0D: text.append("\n")
                case 0x09, 0x20...: text.append(scalar)
                default: break
                }
            }
            return text.isEmpty ? nil : String(text)
        }
    }
}
