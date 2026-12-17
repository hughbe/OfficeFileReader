import XCTest
import DataStream
import CompoundFileReader
@testable import OfficeFileReader

final class DocFileTests: XCTestCase {
    func testExample() throws {
        do {
            /* hughbe */
            let data = try getData(name: "Hello World", fileExtension: "doc")
            let file = try DocFile(data: data)

            XCTAssertEqual("Hello World\rWhat is up\r", try file.getText(at: 0)!)
            XCTAssertEqual("ello World\rWhat is up\r", try file.getText(at: 1)!)
            XCTAssertEqual("\r", try file.getText(at: 22)!)
            XCTAssertNil(try file.getText(at: 23))
            
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 0)!
                XCTAssertEqual(0, start)
                XCTAssertEqual(11, end)
            }
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 1)!
                XCTAssertEqual(0, start)
                XCTAssertEqual(11, end)
            }
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 11)!
                XCTAssertEqual(0, start)
                XCTAssertEqual(11, end)
            }
            
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 12)!
                XCTAssertEqual(12, start)
                XCTAssertEqual(22, end)
            }
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 20)!
                XCTAssertEqual(12, start)
                XCTAssertEqual(22, end)
            }
            do {
                let (start, end) = try file.getParagraphBoundaries(containing: 22)!
                XCTAssertEqual(12, start)
                XCTAssertEqual(22, end)
            }
            do {
                XCTAssertNil(try file.getParagraphBoundaries(containing: 23))
            }
            
            XCTAssertNotNil(file.wordDocumentStream.fib)
            XCTAssertNotNil(file.dop)
            XCTAssertNotNil(file.stshf)
            XCTAssertNil(file.plcffndRef)
            XCTAssertNil(file.plcffndTxt)
            XCTAssertNil(file.plcfandRef)
            XCTAssertNil(file.plcfandTxt)
            XCTAssertNotNil(file.plcfSed)
            
            for sed in file.plcfSed!.aSed {
                var dataStream = file.wordDocumentStream.dataStream
                dataStream.position = Int(sed.fcSepx)
                
                let sepx = try Sepx(dataStream: &dataStream)
                XCTAssertEqual(44, sepx.cb)
                XCTAssertEqual(11, sepx.grpprl.count)
            }
        
            XCTAssertNil(file.sttbfGlsy)
            XCTAssertNil(file.plcfGlsy)
            XCTAssertNil(file.plcfhdd)
            XCTAssertNotNil(file.plcfBteChpx)
            XCTAssertNotNil(file.plcfBtePapx)
            XCTAssertNotNil(file.sttbfFfn)
            XCTAssertEqual(["Times New Roman", "Symbol", "Arial", "Calibri", "Calibri Light", "Cambria Math"], file.sttbfFfn?.sttb.data.map { $0.xszFfn })
            XCTAssertNil(file.plcfFldMom)
            XCTAssertNil(file.plcfFldHdr)
            XCTAssertNil(file.plcfFldFtn)
            XCTAssertNil(file.plcfFldAtn)
            XCTAssertNil(file.sttbfBkmk)
            XCTAssertNil(file.plcfBkf)
            XCTAssertNil(file.plcfBkl)
            XCTAssertNotNil(file.cmds)
            XCTAssertEqual(0, file.cmds!.tcg.rgtcgData.count)
            XCTAssertNil(file.prDrvr)
            XCTAssertNil(file.prEnvPort)
            XCTAssertNil(file.prEnvLand)
            XCTAssertNotNil(file.wss)
            XCTAssertEqual(["", "", "", "", "", "", "Hugh Bellamy", "Hugh Bellamy", "", "", "", "", "", "", "", "", "", ""], file.sttbfAssoc!.sttb.data.map { $0.string })
            XCTAssertNotNil(file.clx)
            XCTAssertNil(file.grpXstAtnOwners)
            XCTAssertNil(file.sttbfAtnBkmk)
            XCTAssertNil(file.plcSpaMom)
            XCTAssertNil(file.plcSpaHdr)
            XCTAssertNil(file.plcfAtnBkf)
            XCTAssertNil(file.plcfAtnBkl)
            XCTAssertNil(file.pms)
            XCTAssertNil(file.plcfendRef)
            XCTAssertNil(file.plcfendTxt)
            XCTAssertNil(file.plcfFldEdn)
            XCTAssertNotNil(file.dggInfo)
            XCTAssertNotNil(file.sttbfRMark)
            XCTAssertEqual(["Unknown"], file.sttbfRMark!.sttb.data.map { $0.string })
            XCTAssertNil(file.sttbfCaption)
            XCTAssertNil(file.sttbfAutoCaption)
            XCTAssertNil(file.plcfWkb)
            XCTAssertNotNil(file.plcfSpl)
            XCTAssertEqual(1, file.plcfSpl!.aSpellingSpls.count)
            XCTAssertNil(file.plcftxbxTxt)
            XCTAssertNil(file.plcfFldTxbx)
            XCTAssertNil(file.plcfHdrtxbxTxt)
            XCTAssertNil(file.plcffldHdrTxbx)
            XCTAssertNil(file.stwUser)
            XCTAssertNil(file.sttbTtmbd)
            XCTAssertNil(file.cookieData)
            XCTAssertNil(file.routeSlip)
            XCTAssertNil(file.sttbSavedBy)
            XCTAssertNil(file.sttbFnm)
            XCTAssertNil(file.plfLst)
            XCTAssertNil(file.plfLfo)
            XCTAssertNil(file.plcfTxbxBkd)
            XCTAssertNil(file.plcfTxbxHdrBkd)
            XCTAssertNil(file.sttbGlsyStyle)
            XCTAssertNil(file.plgosl)
            XCTAssertNil(file.plcocx)
            XCTAssertNil(file.plcfAsumy)
            XCTAssertNil(file.sttbListNames)
            XCTAssertNotNil(file.plcfTch)
            XCTAssertEqual(2, file.plcfTch!.aData.count)
            XCTAssertNotNil(file.rmdThreading)
            XCTAssertEqual([""], file.rmdThreading!.sttbMessage.data.map { $0.string })
            XCTAssertEqual([""], file.rmdThreading!.sttbStyle.data.map { $0.string })
            XCTAssertEqual(0, file.rmdThreading!.sttbAuthorAttrib.data.count)
            XCTAssertEqual(0, file.rmdThreading!.sttbAuthorValue.data.count)
            XCTAssertEqual(0, file.rmdThreading!.sttbMessageAttrib.data.count)
            XCTAssertEqual(0, file.rmdThreading!.sttbMessageValue.data.count)
            XCTAssertNil(file.sttbRgtplc)
            XCTAssertNil(file.msoEnvelope)
            XCTAssertNotNil(file.plcfLad)
            XCTAssertEqual(2, file.plcfLad!.aData.count)
            XCTAssertNil(file.rgDofr)
            XCTAssertNil(file.plcosl)
            XCTAssertNil(file.plcfCookieOld)
            XCTAssertNil(file.plcfPgp)
            XCTAssertNil(file.plcfuim)
            XCTAssertNil(file.plfguidUim)
            XCTAssertNil(file.atrdExtra)
            XCTAssertNotNil(file.plrsid)
            XCTAssertEqual(4, file.plrsid!.rgrsid.count)
            XCTAssertNil(file.sttbfBkmkFactoid)
            XCTAssertNil(file.plcfBkfFactoid)
            XCTAssertNil(file.plcfcookie)
            XCTAssertNil(file.plcfBklFactoid)
            XCTAssertNil(file.factoidData)
            XCTAssertNil(file.sttbfBkmkFcc)
            XCTAssertNil(file.plcfBkfFcc)
            XCTAssertNil(file.sttbfbkmkBPRepairs)
            XCTAssertNil(file.plcfbkfBPRepairs)
            XCTAssertNil(file.plcfbklBPRepairs)
            XCTAssertNil(file.pmsNew)
            XCTAssertNil(file.odso)
            XCTAssertNotNil(file.plcffactoid)
            XCTAssertEqual(2, file.plcffactoid!.aData.count)
            XCTAssertNil(file.hplxsdr)
            XCTAssertNil(file.sttbfBkmkSdt)
            XCTAssertNil(file.plcfBkfSdt)
            XCTAssertNil(file.plcfBklSdt)
            XCTAssertNil(file.customXForm)
            XCTAssertNil(file.sttbfBkmkProt)
            XCTAssertNil(file.plcfBkfProt)
            XCTAssertNil(file.plcfBklProt)
            XCTAssertNil(file.sttbProtUser)
            XCTAssertNil(file.afd)
            
            print(try file.getParagraphFormatting(characterPosition: 1)!)
            print(try file.getCharacterFormatting(characterPosition: 1)!)
            print(try file.getStyleProperties(istd: 0)!)
            
            print(file.paragraphs!.map { $0.text })
        }
        do {
            /* hughbe */
            let data = try getData(name: "sample", fileExtension: "doc")
            let file = try DocFile(data: data)

            // One compressed piece of 8-bit text, with Windows-1252 curly quotes (0x93, 0x94) and em dashes (0x97).
            let text = try file.getText(at: 0)!
            XCTAssertEqual(32915, text.count)
            XCTAssertTrue(text.hasPrefix("(\rTemplate for Preparation of Papers for IEEE Sponsored Conferences & Symposia\r"))
            XCTAssertTrue(text.contains("\u{201C}template\u{201D} to prepare your manuscript."))
            XCTAssertTrue(text.contains("\u{2014}"))
        }
    }

    func testUncompressedText() throws {
        // One uncompressed piece of 6288 UTF-16 characters.
        let file = try DocFile(data: try getData(name: "file-sample_100kB", fileExtension: "doc"))
        let text = try file.getText(at: 0)!
        XCTAssertEqual(6288, text.utf16.count)
        XCTAssertTrue(text.hasPrefix("Lorem ipsum \r\rLorem ipsum dolor sit amet, consecte"))
    }
    
    func testTextInSeveralPieces() throws {
        // Nine pieces, compressed and uncompressed. Each piece's text starts at its own offset in the WordDocument stream.
        let file = try DocFile(data: try getData(name: "testole", fileExtension: "doc"))
        let plcPcd = file.clx!.pcdt.plcPcd
        XCTAssertEqual(9, plcPcd.aPcd.count)
        XCTAssertFalse(plcPcd.aPcd[1].fc.fCompressed)

        let characters = file.characters!
        XCTAssertEqual(6937, characters.text.utf16.count)
        XCTAssertTrue(characters.text.contains(" of nature do not depend on the choice o"))
        var expected = ""
        for cp in plcPcd.aCP.dropLast() {
            expected += try file.getText(at: cp)!
        }
        XCTAssertEqual(expected, characters.text)
        XCTAssertEqual(plcPcd.aCP.dropLast().map { $0 }, characters.positions.map { $0.characterPosition })
        XCTAssertEqual(1536, characters.positions[1].dataPosition)
    }

    func testParagraphsInSeveralPieces() throws {
        // Some paragraphs in testole.doc start in one piece and end in the next.
        let file = try DocFile(data: try getData(name: "testole", fileExtension: "doc"))
        let text = file.characters!.text
        let paragraphs = file.paragraphs!
        XCTAssertEqual(146, paragraphs.count)
        XCTAssertEqual(text, paragraphs.map { $0.text }.joined())
        for paragraph in paragraphs {
            XCTAssertTrue(paragraph.text.hasSuffix("\r") || paragraph.text.hasSuffix("\u{7}") || paragraph.text.hasSuffix("\u{C}"))
        }

        var start: CP = 0
        for paragraph in paragraphs {
            let end = start + CP(paragraph.text.utf16.count) - 1
            XCTAssertEqual(start, try file.getParagraphStart(containing: end))
            XCTAssertEqual(end, try file.getParagraphEnd(containing: start))
            start = end + 1
        }
    }

    func testVba() throws {
        do {
            /* hughbe */
            let data = try getData(name: "VBA File", fileExtension: "doc")
            let file = try DocFile(data: data)

            XCTAssertNotNil(file.macros)
        }
    }
    
    func testOle() throws {
        do {
            /* pehohlva/wv2qt */
            let data = try getData(name: "testole", fileExtension: "doc")
            let file = try DocFile(data: data)

            XCTAssertNotNil(file.compObjStream)
            XCTAssertNotNil(file.objectPool)
        }
    }

    static var allTests = [
        ("testExample", testExample),
        ("testVba", testVba),
        ("testOle", testOle),
    ]
}
