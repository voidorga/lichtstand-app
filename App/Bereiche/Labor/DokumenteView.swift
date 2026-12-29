import LichtstandKit
import LichtstandUI
import SwiftUI

/// Liste aller abgelegten Dokumente, nach Monaten.
struct DokumenteView: View {
    @Environment(AppModel.self) private var model
    @State private var kind: HealthDocument.Kind?
    @State private var source: DokumentQuelle?
    @State private var isWorking = false
    @State private var opened: UUID?

    var body: some View {
        let documents = model.data.documents
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if documents.isEmpty, !isWorking { empty } else { list(documents) }
                Text.ganz("Deine Dokumente liegen nur auf deinem iPhone und in dessen Sicherung. Weder der Assistent noch eine verbundene KI sieht sie.")
                    .font(.footnote).foregroundStyle(Theme.textFaint).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.xs).padding(.top, Theme.Space.s)
            }
            .padding(Theme.Space.l)
        }
        .pageBackground(Theme.accent)
        .navigationTitle("Dokumente").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { DokumentMenue(source: $source) { Image(systemName: "plus") }.accessibilityLabel("Dokument hinzufügen").disabled(isWorking) }
        }
        .dokumentAufnahme($source, isWorking: $isWorking) { kind = nil; opened = $0.id }
        .navigationDestination(item: $opened) { DokumentView(id: $0, isNew: true) }
    }

    private var empty: some View {
        VStack(spacing: Theme.Space.l) {
            EmptyNote(symbol: "doc.text", title: "Noch keine Dokumente", text: "Leg hier Laborberichte, Körperscans und Arztbriefe ab. So hast du sie immer dabei.")
            DokumentMenue(source: $source) { Text.ganz("Dokument hinzufügen").tapArea(isWide: true) }
                .buttonStyle(.glass).controlSize(.large)
        }
    }

    @ViewBuilder private func list(_ documents: [HealthDocument]) -> some View {
        let kinds = HealthDocument.Kind.allCases.filter { kind in documents.contains { $0.kind == kind } }
        // Ein gelöschtes Dokument kann die gewählte Art leeren.
        let chosen = kind.flatMap { kinds.contains($0) ? $0 : nil }
        if kinds.count > 1 {
            let choices: [HealthDocument.Kind?] = [nil] + kinds.map { $0 }
            PillPicker(choices, selection: Binding(get: { chosen }, set: { kind = $0 })) { $0?.title ?? "Alle" }
        }
        if isWorking {
            ProgressView(ganz: "Wird abgelegt").foregroundStyle(Theme.textSoft).padding(Theme.Space.m).frame(maxWidth: .infinity, minHeight: 60).glassCard(padding: 0)
        }
        ForEach(DocumentMonth.all(documents.filter { chosen == nil || $0.kind == chosen })) { month in
            Text.ganz(DokumentText.month(month.first)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
                .padding(.top, Theme.Space.s).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(month.documents) { document in
                    NavigationLink { DokumentView(id: document.id) } label: { DokumentZeile(document: document) }.buttonStyle(.card)
                    if document.id != month.documents.last?.id { Divider().overlay(Theme.line).padding(.leading, 98) }
                }
            }
            .padding(.vertical, 6).glassCard(padding: 0)
        }
    }
}

private struct DokumentZeile: View {
    let document: HealthDocument

    var body: some View {
        ZeichenReihe(alignment: .center, spacing: Theme.Space.l) {
            DokumentStapel(document: document)
        } content: {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    DokumentArt(kind: document.kind)
                    Text.ganz(document.title).font(.headline).foregroundStyle(Theme.text)
                    Text.ganz(DokumentText.line(document)).font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textFaint).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(minHeight: 96).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// Erste Seite, bei mehreren liegen die übrigen schräg dahinter.
private struct DokumentStapel: View {
    let document: HealthDocument

    var body: some View {
        ZStack {
            if (document.pages ?? 1) > 1 { DokumentSeite.paper.fill(Theme.textFaint).rotationEffect(.degrees(7)).offset(x: 4, y: 2) }
            DokumentSeite(document: document)
        }
        .frame(width: 58, height: 78).padding(.trailing, Theme.Space.xs).accessibilityHidden(true)
    }
}

/// Bild der ersten Seite. Bis es da ist, steht dort leeres Papier.
struct DokumentSeite: View {
    let document: HealthDocument
    /// Füllt die Fläche und schneidet unten ab. Sonst ist die ganze Seite zu sehen.
    var isCropped = true
    @Environment(AppModel.self) private var model
    @State private var picture: UIImage?

    static let paper = RoundedRectangle(cornerRadius: 6, style: .continuous)

    var body: some View {
        Group {
            if isCropped {
                Color.clear.overlay(alignment: .top) { if let picture { Image(uiImage: picture).resizable().scaledToFill() } }
            } else if let picture { Image(uiImage: picture).resizable().scaledToFit() } else { Color.clear.aspectRatio(0.71, contentMode: .fit) }
        }
        .background(Theme.text).clipShape(Self.paper)
        .task(id: document.id) { picture = await Dokumentmappe.shared.picture(document, isLarge: !isCropped, model) }
    }
}

struct DokumentArt: View {
    let kind: HealthDocument.Kind

    private var color: Color {
        switch kind { case .blood: Theme.accent; case .body: Theme.strength; case .letter: Theme.water; case .other: Theme.textSoft }
    }

    var body: some View {
        Text.ganz(kind.title).font(.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 3).background(color.opacity(0.16), in: .rect(cornerRadius: 11, style: .continuous))
    }
}

enum DokumentText {
    static func month(_ first: DayKey) -> String { first.start().formatted(Date.FormatStyle(locale: KoerperText.german).month(.wide).year()) }
    static func pages(_ count: Int) -> String { count == 1 ? "1\u{A0}Seite" : "\(count)\u{A0}Seiten" }
    /// „3. Februar · 2 Seiten“. Ohne Datum steht da, wann es dazukam.
    static func line(_ document: HealthDocument) -> String {
        [document.day.map(LaborFormat.day) ?? added(document), document.pages.map(pages)].compactMap { $0 }.joined(separator: " · ")
    }
    static func added(_ document: HealthDocument) -> String { "Abgelegt am \(LaborFormat.day(DayKey(document.added)))" }
}
