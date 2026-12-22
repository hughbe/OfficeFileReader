//
//  DocFileError.swift
//  
//
//  Created by Hugh Bellamy on 05/11/2020.
//

public enum OfficeFileError: Error {
    case missingStream(name: String)
    case corrupted
    /// The file needs a password, and this package doesn't decrypt files.
    case encrypted
}
