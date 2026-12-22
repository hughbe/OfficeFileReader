import Foundation
import Inflate

func decompressStorage(_ bytes: [UInt8], expectedSize: UInt32) throws -> Data {
    guard let size = Int(exactly: expectedSize) else {
        throw OfficeFileError.corrupted
    }
    // Deflate makes data at most 1,032 times smaller, so a damaged size doesn't reserve more memory than the data could fill.
    let sizeHint = bytes.count > size / 1032 ? size : bytes.count * 1032
    let data: Data
    do {
        data = try Inflate.zlib(bytes, sizeHint: sizeHint, limit: size)
    } catch InflateError.truncated {
        // PowerPoint can end the deflate stream at a sync flush without a zlib trailer.
        guard bytes.count >= 6, bytes[1] & 0x20 == 0, bytes.suffix(4).elementsEqual([0x00, 0x00, 0xFF, 0xFF]) else {
            throw OfficeFileError.corrupted
        }
        var deflate = Array(bytes.dropFirst(2))
        deflate.append(contentsOf: [0x01, 0x00, 0x00, 0xFF, 0xFF])
        data = try Inflate.deflate(deflate, sizeHint: sizeHint, limit: size)
    }
    guard data.count == size else {
        throw OfficeFileError.corrupted
    }
    return data
}
