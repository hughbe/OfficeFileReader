import XCTest
import DataStream
@testable import OfficeFileReader

final class TextTests: XCTestCase {
    func testUTF16Text() throws {
        var dataStream = DataStream(Data([0x48, 0x00, 0x69, 0x00, 0x00, 0xD8, 0x21, 0x00, 0xFF]))
        // An unpaired surrogate becomes U+FFFD, and a final odd byte is ignored.
        XCTAssertEqual("Hi\u{FFFD}!", try dataStream.readUTF16Text(count: 9))
        XCTAssertEqual(0, dataStream.remainingCount)

        dataStream = DataStream(Data([0x48, 0x00, 0x00, 0x00, 0x00, 0xD8, 0x21, 0x00]))
        XCTAssertEqual("H", try dataStream.readNullTerminatedUTF16Text(count: 8))
        XCTAssertEqual(0, dataStream.remainingCount)

        dataStream = DataStream(Data([0x48, 0x00]))
        XCTAssertThrowsError(try dataStream.readUTF16Text(count: 4))
        XCTAssertThrowsError(try dataStream.readUTF16Text(count: -2))
    }

    func testANSIText() throws {
        // Windows-1252, including 0x80-0x9F.
        var dataStream = DataStream(Data([0x93, 0x63, 0x61, 0x66, 0xE9, 0x94, 0x20, 0x97, 0x20, 0x80]))
        XCTAssertEqual("\u{201C}caf\u{E9}\u{201D} \u{2014} \u{20AC}", try dataStream.readANSIText(count: 10))
        XCTAssertThrowsError(try dataStream.readANSIText(count: 1))
    }

    func testUTF8Text() throws {
        var dataStream = DataStream(Data([0x63, 0x61, 0x66, 0xC3, 0xA9, 0xFF]))
        XCTAssertEqual("caf\u{E9}\u{FFFD}", try dataStream.readUTF8Text(count: 6))
    }

    /// [MS-PPT] 2.13.8 FontEntityAtom: lfFaceName is a char2 of 64 bytes, and the name ends at its first null character.
    func testFontEntityAtomFaceName() throws {
        var faceName = [UInt8](repeating: 0, count: 64)
        for (index, byte) in "Arial".utf8.enumerated() {
            faceName[index * 2] = byte
        }
        // Bytes left over after the terminating null, including an unpaired surrogate.
        faceName[20] = 0x00
        faceName[21] = 0xD8
        faceName[22] = 0x41

        let header: [UInt8] = [0x00, 0x00, 0xB7, 0x0F, 0x44, 0x00, 0x00, 0x00]
        var dataStream = DataStream(Data(header + faceName + [0x00, 0x04, 0x00, 0x22]))
        let atom = try FontEntityAtom(dataStream: &dataStream)
        XCTAssertEqual("Arial", atom.lfFaceName)
        XCTAssertEqual(0, dataStream.remainingCount)
    }
}
