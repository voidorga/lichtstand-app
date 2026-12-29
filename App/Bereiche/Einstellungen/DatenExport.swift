import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Exportdatei für den Speichern-Dialog; den Inhalt baut `UserExport` im Rechenkern.
struct JSONDokument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    static let writableContentTypes: [UTType] = [.json, .folder]
    let data: Data
    /// PDFs der Dokumente nach ihrem Namen im Export. Mit ihnen wird aus der Datei ein Ordner.
    var papers: [String: URL] = [:]
    init(data: Data, papers: [String: URL] = [:]) { self.data = data; self.papers = papers }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let json = FileWrapper(regularFileWithContents: data)
        guard configuration.contentType == .folder else { return json }
        let files = FileWrapper(directoryWithFileWrappers: try papers.mapValues { try FileWrapper(url: $0) })
        return FileWrapper(directoryWithFileWrappers: ["Lichtstand.json": json, "Dokumente": files])
    }
}
