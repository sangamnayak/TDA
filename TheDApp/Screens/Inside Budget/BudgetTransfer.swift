//
//  BudgetTransfer.swift
//  TheDApp
//
//  Export and import of the Budget data as one file (.tdabudget).
//
//  The data is already encrypted with the user's Budget key, so the backup is just that
//  sealed data plus what is needed to check the key. Nothing readable is in the file and
//  the key is never written. Exporting does not need the key; importing does.
//
//  File layout:
//    8 bytes   "TDABGT01"
//    1 byte    salt length,      then the key salt
//    1 byte    verifier length,  then the key verifier (a known text sealed with the key)
//    rest      the sealed Budget data (may be empty)
//

import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

enum BudgetTransferError: LocalizedError {
    case wrongKey
    case notABudgetFile
    case nothingToExport

    var errorDescription: String? {
        switch self {
        case .wrongKey:        return "Incorrect encryption key."
        case .notABudgetFile:  return "This isn't a valid TheDApp Budget file."
        case .nothingToExport: return "There is no Budget data to export yet."
        }
    }
}

enum BudgetTransfer {
    static let fileExtension = "tdabudget"
    static var fileType: UTType { UTType(filenameExtension: fileExtension, conformingTo: .data) ?? .data }
    static let fileName = "Budget"

    private static let magic = Data("TDABGT01".utf8)

    struct Package {
        let salt: Data
        let verifier: Data
        let sealed: Data
    }

    // MARK: Export

    static func pack(_ p: Package) throws -> Data {
        guard p.salt.count < 256, p.verifier.count < 256 else { throw BudgetTransferError.nothingToExport }
        var file = magic
        file.append(UInt8(p.salt.count)); file.append(p.salt)
        file.append(UInt8(p.verifier.count)); file.append(p.verifier)
        file.append(p.sealed)
        return file
    }

    // MARK: Import

    static func unpack(_ file: Data) throws -> Package {
        let bytes = Data(file)                         // reset indices
        var i = magic.count
        guard bytes.count > i + 2, bytes.prefix(i) == magic else { throw BudgetTransferError.notABudgetFile }

        func take() throws -> Data {
            guard i < bytes.count else { throw BudgetTransferError.notABudgetFile }
            let n = Int(bytes[i]); i += 1
            guard n > 0, i + n <= bytes.count else { throw BudgetTransferError.notABudgetFile }
            defer { i += n }
            return Data(bytes[i..<(i + n)])
        }
        let salt = try take()
        let verifier = try take()
        return Package(salt: salt, verifier: verifier, sealed: Data(bytes[i...]))
    }

    /// Checks the key against the file and that the data can be read. Throws .wrongKey otherwise.
    static func check(_ p: Package, keyText: String) throws {
        let key = CryptoManager.symmetricKey(from: keyText, salt: p.salt)
        guard let text = try? CryptoManager.decrypt(p.verifier, with: key),
              text == BudgetStore.verifierText else { throw BudgetTransferError.wrongKey }
        if !p.sealed.isEmpty {
            guard let json = try? CryptoManager.decrypt(p.sealed, with: key),
                  (try? JSONDecoder().decode(BGData.self, from: Data(json.utf8))) != nil
            else { throw BudgetTransferError.notABudgetFile }
        }
    }
}

/// Lets SwiftUI's file exporter save the backup to Files, iCloud Drive, AirDrop and so on.
struct BudgetExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    static var writableContentTypes: [UTType] { [BudgetTransfer.fileType] }

    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
