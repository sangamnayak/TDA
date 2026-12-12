//
//  ProjectExportDocument.swift
//  TheDApp
//
//  Wraps the encrypted export bytes so SwiftUI's file exporter can save them
//  to Files, iCloud Drive, AirDrop and so on.
//

import SwiftUI
import UniformTypeIdentifiers

struct ProjectExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    static var writableContentTypes: [UTType] { [ProjectTransfer.fileType] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
