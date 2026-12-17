//
//  Paragraph.swift
//  
//
//  Created by Hugh Bellamy on 07/11/2020.
//

public struct Paragraph {
    private let document: DocFile
    private let textPosition: Int
    private let count: Int
    private let fc: FileCharacterPosition
    private let papxInFkp: PapxInFkp
    
    internal init(document: DocFile, textPosition: Int, count: Int, fc: FileCharacterPosition, papxInFkp: PapxInFkp) {
        self.document = document
        self.textPosition = textPosition
        self.count = count
        self.fc = fc
        self.papxInFkp = papxInFkp
    }
    
    public var text: String {
        guard let text = document.characters?.text else {
            return ""
        }

        /// Character positions count UTF-16 code units, so index the UTF-16 view.
        let utf16 = text.utf16
        guard textPosition >= 0, count >= 0, textPosition + count <= utf16.count else {
            return ""
        }

        let start = utf16.index(utf16.startIndex, offsetBy: textPosition)
        let end = utf16.index(start, offsetBy: count)
        return String(decoding: utf16[start..<end], as: UTF16.self)
    }
}
