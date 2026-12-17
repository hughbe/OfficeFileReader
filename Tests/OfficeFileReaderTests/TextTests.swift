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

    func testNullTerminatedText() throws {
        var dataStream = DataStream(Data([0x63, 0x61, 0x66, 0xE9, 0x00, 0x41, 0x00]))
        XCTAssertEqual("caf\u{E9}", try dataStream.readNullTerminatedANSIText())
        XCTAssertEqual(5, dataStream.position)
        XCTAssertEqual("A", try dataStream.readNullTerminatedANSIText())
        dataStream = DataStream(Data([0x41, 0x42]))
        XCTAssertThrowsError(try dataStream.readNullTerminatedANSIText())
        XCTAssertEqual(0, dataStream.position)

        dataStream = DataStream(Data([0x48, 0x00, 0x00, 0xD8, 0x00, 0x00, 0x41, 0x00]))
        XCTAssertEqual("H\u{FFFD}", try dataStream.readNullTerminatedUTF16Text())
        XCTAssertEqual(6, dataStream.position)
        XCTAssertThrowsError(try dataStream.readNullTerminatedUTF16Text())
        XCTAssertEqual(6, dataStream.position)
    }

    func testHyperlinkString() throws {
        // length counts characters, including the null character.
        var dataStream = DataStream(Data([0x03, 0x00, 0x00, 0x00, 0x61, 0x00, 0x62, 0x00, 0x00, 0x00]))
        let string = try HyperlinkString(dataStream: &dataStream)
        XCTAssertEqual("ab", string.string)
        XCTAssertEqual(0, dataStream.remainingCount)

        dataStream = DataStream(Data([0x00, 0x00, 0x00, 0x00, 0x00, 0x00]))
        XCTAssertThrowsError(try HyperlinkString(dataStream: &dataStream))
    }

    func testItemMoniker() throws {
        var dataStream = DataStream(Data([
            0x01, 0x00, 0x00, 0x00, // delimiterLength
            0x00, // delimiterAnsi
            0x05, 0x00, 0x00, 0x00, // itemLength
            0x61, 0x62, 0x00, // itemAnsi
            0x63, 0x00 // itemUnicode
        ]))
        let moniker = try ItemMoniker(dataStream: &dataStream)
        XCTAssertEqual("", moniker.delimiterAnsi)
        XCTAssertEqual("", moniker.delimiterUnicode)
        XCTAssertEqual("ab", moniker.itemAnsi)
        XCTAssertEqual("c", moniker.itemUnicode)
        XCTAssertEqual(0, dataStream.remainingCount)
    }

    func testFSDAPCountDoesNotOverflow() throws {
        // A cch of 0x8000 doubled doesn't fit in 16 bits.
        var dataStream = DataStream(Data([0, 0, 0, 0, 0, 0, 0, 0, 0x00, 0x80, 0x41, 0x00]))
        XCTAssertThrowsError(try FSDAP(dataStream: &dataStream))
    }

    func testXSDR() throws {
        let emptySTTB: [UInt8] = [0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        var dataStream = DataStream(Data([
            0x01, 0x00, 0x61, 0x00, // wzURI
            0x02, 0x00, 0x62, 0x00, 0x63, 0x00 // wzManifestLocation
        ] + emptySTTB + emptySTTB))
        let xsdr = try XSDR(dataStream: &dataStream)
        XCTAssertEqual("a", xsdr.wzURI)
        XCTAssertEqual("bc", xsdr.wzManifestLocation)
        XCTAssertEqual(0, dataStream.remainingCount)

        // A length of 0x8000 doubled doesn't fit in 16 bits.
        dataStream = DataStream(Data([0x00, 0x80, 0x61, 0x00]))
        XCTAssertThrowsError(try XSDR(dataStream: &dataStream))
    }
}
