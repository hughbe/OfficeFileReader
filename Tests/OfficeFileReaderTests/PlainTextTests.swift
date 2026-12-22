import XCTest
@testable import OfficeFileReader

final class PlainTextTests: XCTestCase {
    func testDocumentText() throws {
        let hello = try DocumentText(data: getData(name: "Hello World", fileExtension: "doc"))
        XCTAssertEqual(hello.text, "Hello World\nWhat is up\n")
        XCTAssertTrue(hello.isComplete)

        // Links and fields give their result, not their instructions.
        let report = try DocumentText(data: getData(name: "poWEr.prelim", fileExtension: "doc")).text
        XCTAssertTrue(report.contains("Report 2006 of the Rowntree Trusts’ Power Commission"))
        XCTAssertFalse(report.contains("HYPERLINK"))
        XCTAssertFalse(report.unicodeScalars.contains { $0.value < 0x20 && $0 != "\n" && $0 != "\t" })
    }

    func testDocumentTextStopsAtTheLimit() throws {
        let data = try getData(name: "Hello World", fileExtension: "doc")
        let start = try DocumentText(data: data, limit: 5)
        XCTAssertEqual(start.text, "Hello")
        XCTAssertFalse(start.isComplete)
        XCTAssertEqual(try DocumentText(data: data, limit: 0).text, "")
    }

    func testPresentationText() throws {
        let hello = try PresentationText(data: getData(name: "Hello World", fileExtension: "ppt"))
        XCTAssertEqual(hello.slides.count, 2)
        XCTAssertTrue(hello.slides[0].text.hasPrefix("Hello World"))
        XCTAssertTrue(hello.slides.contains { $0.notes.contains("Notes: Introduction") })
        XCTAssertTrue(hello.text.contains("Notes: Introduction"))
        XCTAssertTrue(hello.isComplete)

        // PptFile can't read this one, because one of its other records is unusual.
        let plain = try PresentationText(data: getData(name: "plain", fileExtension: "ppt"))
        XCTAssertEqual(plain.slides.map(\.text), ["Lorem ipsum"])

        let start = try PresentationText(data: getData(name: "Hello World", fileExtension: "ppt"), limit: 5)
        XCTAssertEqual(start.text, "Hello")
        XCTAssertFalse(start.isComplete)
    }

    func testEncryptedPresentation() throws {
        XCTAssertThrowsError(try PresentationText(data: getData(name: "rc4cryptoapi_password", fileExtension: "ppt"))) { error in
            guard case OfficeFileError.encrypted = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testAnotherKindOfFile() throws {
        XCTAssertThrowsError(try DocumentText(data: getData(name: "Hello World", fileExtension: "ppt")))
        XCTAssertThrowsError(try PresentationText(data: getData(name: "Hello World", fileExtension: "doc")))
        XCTAssertThrowsError(try DocumentText(data: Data()))
        XCTAssertThrowsError(try PresentationText(data: Data("Hello".utf8)))
    }

    /// Changes the samples at random places. The text may be wrong or missing, but reading it must not crash or hang.
    func testDamagedFiles() throws {
        var state: UInt64 = 88172645463325252
        func random(_ bound: Int) -> Int {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state % UInt64(bound))
        }

        for (name, fileExtension) in [("Hello World", "doc"), ("sample2", "doc"), ("plain", "ppt"), ("Hello World", "ppt")] {
            let original = [UInt8](try getData(name: name, fileExtension: fileExtension))
            for _ in 0..<150 {
                var bytes = original
                for _ in 0..<20 {
                    bytes[random(bytes.count)] = [0x00, 0x01, 0x7F, 0x80, 0xFF][random(5)]
                }
                _ = try? DocumentText(data: Data(bytes), limit: 100_000)
                _ = try? PresentationText(data: Data(bytes), limit: 100_000)
            }
        }
    }
}
