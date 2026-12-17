//
//  FileCharacterPosition.swift
//  
//
//  Created by Hugh Bellamy on 07/11/2020.
//

/// A piece of a Word document's text: where it starts in the document and where its text is in the WordDocument stream.
public struct FileCharacterPosition {
    /// The character position of the first character in the piece.
    public let characterPosition: CP
    /// The offset of the piece's text in the WordDocument stream.
    public let dataPosition: UInt32
    /// Whether the text is 8-bit (compressed) rather than UTF-16.
    public let compressed: Bool
    /// The number of characters in the piece.
    public let count: UInt32
    public let prls: [Prl]

    /// The number of bytes the piece's text takes in the WordDocument stream.
    public var dataCount: Int {
        return compressed ? Int(count) : Int(count) * 2
    }

    /// The offset just past the piece's text in the WordDocument stream.
    public var dataEnd: Int {
        return Int(dataPosition) + dataCount
    }
}
