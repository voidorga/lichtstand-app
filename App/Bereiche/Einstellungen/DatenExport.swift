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
    /// Eigene Fotos nach ihrem Namen im Export, auch mit ihnen wird es ein Ordner.
    var pictures: [String: URL] = [:]
    var isFolder: Bool { !papers.isEmpty || !pictures.isEmpty }
    init(data: Data, papers: [String: URL] = [:], pictures: [String: URL] = [:]) { self.data = data; self.papers = papers; self.pictures = pictures }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try wrapper(as: configuration.contentType) }
    /// Eigene Funktion, weil sich `WriteConfiguration` in der Probe `fotomappe` nicht anlegen lässt.
    func wrapper(as type: UTType) throws -> FileWrapper {
        let json = FileWrapper(regularFileWithContents: data)
        guard type == .folder else { return json }
        var parts = ["Lichtstand.json": json]
        for (name, files) in [("Dokumente", papers), ("Bilder", pictures)] where !files.isEmpty {
            parts[name] = FileWrapper(directoryWithFileWrappers: Dictionary(uniqueKeysWithValues: try files.map { ($0.key, try Self.file($0.value, as: $0.key)) }))
        }
        return FileWrapper(directoryWithFileWrappers: parts)
    }
    /// Ein `FileWrapper` aus einer Adresse bringt den Namen aus dem Speicher der App mit, und der gälte statt des Namens im Export.
    /// Gelesen wird erst beim Schreiben: Viele große PDFs lägen sonst gleichzeitig im Arbeitsspeicher.
    private static func file(_ url: URL, as name: String) throws -> FileWrapper {
        let file = try FileWrapper(url: url)
        file.filename = nil; file.preferredFilename = name
        return file
    }
}
