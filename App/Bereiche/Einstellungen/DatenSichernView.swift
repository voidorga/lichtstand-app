import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alles Eigene als Datei sichern.
struct DatenSichernView: View {
    @Environment(AppModel.self) private var model
    @State private var includesHealth = false
    @State private var includesDocuments = false
    @State private var isPreparing = false
    @State private var document: JSONDokument?
    /// Einträge, zu denen es keine Datei mehr gab.
    @State private var missingDocuments = 0
    @State private var isExporting = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $includesHealth) { FarbLabel("Mit Tageswerten aus Apple\u{A0}Health", "heart.fill", Theme.food) }
                if !model.userData.own.documents.isEmpty { Toggle(isOn: $includesDocuments) { FarbLabel("Mit deinen Dokumenten", "doc.text.fill", Theme.water) } }
                Button(action: export) { HStack { FarbLabel("Daten als JSON sichern", "square.and.arrow.down", Theme.accent); Spacer(); if isPreparing { ProgressView() } } }
                    .disabled(isPreparing || model.data.settings.demoMode || lacksValues)
                    .fileExporter(isPresented: $isExporting, document: document, contentType: document?.isFolder == true ? .folder : .json, defaultFilename: "Lichtstand-\(DayKey.today)") { result in
                        document = nil
                        switch result {
                        case .success: message = missingDocuments == 0 ? "Deine Daten sind gesichert." : "Deine Daten sind gesichert, aber \(missingDocuments == 1 ? "ein Dokument fehlte" : "\(missingDocuments) Dokumente fehlten")."
                        case .failure(let error): message = "Sichern fehlgeschlagen: \(error.localizedDescription)"
                        }
                    }
                if let message { Text.ganz(message).font(.footnote).foregroundStyle(Theme.textSoft) }
            } footer: {
                Text.ganz(exportNote)
            }
            .listRowBackground(Theme.card)
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Daten sichern").navigationBarTitleDisplayMode(.inline)
    }

    private var exportNote: String {
        if model.data.settings.demoMode { return "Im Demo-Modus gesperrt. Schalte ihn aus, um deine eigenen Daten zu sichern." }
        if lacksValues { return "Lichtstand liest gerade noch deine Tageswerte. Danach kannst du sie sichern." }
        let note = "Enthält alles, was du in Lichtstand eingetragen hast, den höchsten Puls deiner Trainings und deine Einstellungen.\(model.userData.own.documents.isEmpty ? "" : " Von deinen Dokumenten stehen Titel und Datum immer drin, die Seiten nur mit dem Schalter.")\(Fotomappe.shared.portrait == nil ? "" : " Dein Profilbild liegt als Datei daneben.") Verschlüsselt ist nichts davon."
        return hasPeriodData ? "\(note) \(ZyklusText.exportNote)" : note
    }

    /// Die Tageswerte sollen mit, sind aber noch nicht gelesen. Die Datei wäre unvollständig, ohne dass es jemand merkt.
    private var lacksValues: Bool { includesHealth && model.awaitsFirstValues }

    /// Wartende Einträge liegen auch bei ausgeschaltetem Zyklus in Lichtstand.
    private var hasPeriodData: Bool { model.data.settings.cycle.isOn || !model.userData.own.cycle.isEmpty }

    private func export() {
        isPreparing = true; message = nil
        let package = UserExport(model.userData, records: includesHealth ? model.records : nil)
        let chosen = includesDocuments ? model.userData.own.documents : [], names = chosen.exportNames
        let all = Dictionary(uniqueKeysWithValues: chosen.map { (names[$0.id] ?? "\($0.id).pdf", Dokumentmappe.store.url($0.id)) })
        let papers = all.filter { FileManager.default.fileExists(atPath: $0.value.path) }
        missingDocuments = all.count - papers.count
        var pictures: [String: URL] = [:]
        do { pictures["Profilbild.jpg"] = try Fotomappe.portraitFile() } catch { isPreparing = false; message = "Dein Profilbild ließ sich nicht lesen. Versuch es noch einmal."; return }
        let chosenPictures = pictures
        Task {
            defer { isPreparing = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) { try package.json() }.value
                document = JSONDokument(data: data, papers: papers, pictures: chosenPictures); isExporting = true
            } catch { message = "Export fehlgeschlagen: \(error.localizedDescription)" }
        }
    }
}
