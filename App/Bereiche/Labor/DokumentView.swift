import LichtstandKit
import LichtstandUI
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Ein Dokument: erste Seite, darunter Titel, Art und Datum zum Ändern.
struct DokumentView: View {
    let id: UUID
    /// Gerade abgelegt: Dann steht das Auslesen als Angebot oben.
    var isNew = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isNaming: Bool
    @State private var title: String?
    @State private var pdf: Data?
    @State private var problem: String?
    @State private var asksToDelete = false
    /// Wird gerade ausgelesen und geprüft.
    @State private var examined: HealthDocument?

    private var document: HealthDocument? { model.data.documents.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let document { content(document).padding(Theme.Space.l) }
        }
        .scrollDismissesKeyboard(.interactively)
        .unterLeisteAusblenden().pageBackground(Theme.accent)
        .navigationTitle("Dokument").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { if let document { menu(document) } } }
        .rueckfrage("Dokument löschen?", isPresented: $asksToDelete) {
            Button("Löschen", role: .destructive) { delete() }
            Button("Abbrechen", role: .cancel) { asksToDelete = false }
        } message: { Text("Das lässt sich nicht rückgängig machen.") }
        .befundPruefung($examined)
        .haptic(.tap, trigger: asksToDelete) { _, new in new }
        .haptic(.warning, trigger: problem != nil) { _, new in new }
        .task { await load() }
        .onChange(of: isNaming) { if !isNaming { rename() } }
        // Auch wer mitten im Tippen zurückgeht oder die App verlässt, behält den Titel.
        .onChange(of: scenePhase) { _, phase in if phase != .active { rename() } }
        .onDisappear(perform: rename)
    }

    private func content(_ document: HealthDocument) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if isNew, problem == nil { offer(document) }
            if let problem {
                EmptyNote(symbol: "doc.questionmark", title: "Nicht lesbar", text: problem)
            } else {
                NavigationLink { DokumentSeiten(title: document.title, pdf: pdf) } label: {
                    DokumentSeite(document: document, isCropped: false).frame(maxWidth: .infinity, maxHeight: isNew ? 240 : 420)
                }
                .buttonStyle(.card).disabled(pdf == nil).accessibilityLabel("Seiten ansehen")
                if !isNew { examine(document) }
            }
            VStack(spacing: 0) {
                row("Titel") {
                    TextField(leise: "Titel", text: Binding(get: { title ?? document.title }, set: { title = $0 }))
                        .focused($isNaming).submitLabel(.done).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing).foregroundStyle(Theme.text)
                        .tapArea(maxWidth: .infinity, alignment: .trailing).contentShape(.rect).onTapGesture { isNaming = true }
                }
                Divider().overlay(Theme.line).padding(.leading, Theme.Space.l)
                row("Art") {
                    Menu {
                        Picker("Art", selection: Binding(get: { document.kind }, set: { new in Haptic.select.play(); change { $0.kind = new } })) {
                            ForEach(HealthDocument.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    } label: { MenueWert(text: document.kind.title).tapArea(isWide: true, alignment: .trailing) }
                        .buttonStyle(.borderless).accessibilityLabel("Art").accessibilityValue(document.kind.title)
                }
                Divider().overlay(Theme.line).padding(.leading, Theme.Space.l)
                row("Datum") { date(document) }
            }
            .glassCard(padding: 0)
            Text.ganz([DokumentText.added(document), document.pages.map(DokumentText.pages)].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Theme.textFaint).padding(.horizontal, Theme.Space.xs)
        }
    }

    private func offer(_ document: HealthDocument) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text.ganz("Werte übernehmen?").font(.headline).foregroundStyle(Theme.text)
            Text.ganz("Lichtstand sucht Laborwerte und Körperwerte heraus, nur auf deinem iPhone. Du prüfst sie, bevor etwas eingetragen wird.")
                .font(.subheadline).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
            examine(document)
        }
        .frame(maxWidth: .infinity, alignment: .leading).glassCard(featured: true)
    }

    private func examine(_ document: HealthDocument) -> some View {
        Button(ganz: "Werte auslesen", systemImage: "text.viewfinder") { isNaming = false; rename(); Haptic.tap.play(); examined = document }
            .buttonStyle(.glass).controlSize(.large).frame(maxWidth: .infinity)
    }

    private func row(_ name: String, @ViewBuilder _ value: () -> some View) -> some View {
        // Nach der Schriftgröße, nicht nach der Breite: Ein langer Titel tauschte sonst beim Tippen das Feld aus.
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return layout {
            Text.ganz(name).foregroundStyle(Theme.textSoft).fixedSize()
            value().frame(maxWidth: .infinity, alignment: isLarge ? .leading : .trailing)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.xs).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
    }

    /// Unbekannt bleibt leer, bis die Person eines einträgt.
    @ViewBuilder private func date(_ document: HealthDocument) -> some View {
        if let day = document.day {
            HStack(spacing: 0) {
                DatePicker("Datum", selection: Binding(get: { day.start() }, set: { new in change { $0.day = DayKey(new) } }), in: ...Date(), displayedComponents: .date)
                    .labelsHidden().environment(\.locale, KoerperText.german)
                Button { change { $0.day = nil } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textFaint).tapSquare(alignment: .trailing) }
                    .buttonStyle(.tap).accessibilityLabel("Datum entfernen")
            }
        } else {
            Button { change { $0.day = model.day } } label: { Text.ganz("Eintragen").foregroundStyle(Theme.accent).tapArea(isWide: true, alignment: .trailing) }
                .buttonStyle(.tap).accessibilityLabel("Datum eintragen")
        }
    }

    private func menu(_ document: HealthDocument) -> some View {
        Menu("Mehr", systemImage: "ellipsis") {
            if let pdf {
                let file = DokumentDatei(name: [document].exportNames[id] ?? "Dokument.pdf", pdf: pdf)
                ShareLink(item: file, preview: SharePreview(document.title)) { Label("Teilen", systemImage: "square.and.arrow.up") }
            }
            Button("Löschen", systemImage: "trash", role: .destructive) { asksToDelete = true }
        }
    }

    private func load() async {
        guard let document else { return }
        do { pdf = try await Dokumentmappe.shared.pdf(document, model) } catch { problem = (error as? DokumentFehler ?? .missing).errorDescription }
    }

    private func change(_ change: @escaping (inout HealthDocument) -> Void) {
        model.update(\.documents, recompute: false) { all in
            if let index = all.firstIndex(where: { $0.id == id }) { change(&all[index]) }
        }
    }

    /// Ein leerer Titel gilt nicht, dann steht wieder der alte da.
    private func rename() {
        guard let new = title?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        title = nil
        if !new.isEmpty, new != document?.title { change { $0.title = String(new.prefix(120)) } }
    }

    private func delete() {
        guard let document else { return }
        title = nil
        do { try Dokumentmappe.shared.remove(document, from: model); Haptic.success.play(); dismiss() }
        catch { problem = "Das Dokument ließ sich nicht löschen. Versuch es noch einmal." }
    }
}

/// Alle Seiten zum Blättern und Vergrößern.
private struct DokumentSeiten: View {
    let title: String, pdf: Data?

    var body: some View {
        // Endet über der unteren Leiste: Über weißen Seiten würde ihr Glas hell und „Biologie“ unlesbar.
        Group { if let pdf { Seitenansicht(pdf: pdf) } }
            .background(Theme.page).navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }

    private struct Seitenansicht: UIViewRepresentable {
        let pdf: Data

        func makeCoordinator() -> Coordinator { Coordinator() }
        func makeUIView(context: Context) -> PDFView {
            let view = PDFView()
            view.autoScales = true; view.backgroundColor = .clear; view.delegate = context.coordinator
            view.document = PDFDocument(data: pdf)
            return view
        }
        func updateUIView(_ view: PDFView, context: Context) {}

        /// Ein Link in einer fremden PDF öffnet nichts.
        @MainActor final class Coordinator: NSObject, PDFViewDelegate {
            func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
        }
    }
}

/// Zum Teilen, mit lesbarem Dateinamen.
private struct DokumentDatei: Transferable {
    let name: String, pdf: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.pdf }.suggestedFileName { $0.name }
    }
}
