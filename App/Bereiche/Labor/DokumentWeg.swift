import LichtstandKit
import LichtstandUI
import SwiftUI

/// „Aus Dokument“ in einem Eintragsblatt: ein neues oder schon abgelegtes Dokument wählen, dann öffnet sich die Prüfseite darüber.
struct DokumentWeg {
    var source: DokumentQuelle?
    var isWorking = false
    var picks = false
    var examined: HealthDocument?
    /// Hier geht gleich etwas über dem Eintragsblatt auf, dann muss dessen Tastatur zu sein.
    var opens: Bool { source != nil || picks || examined != nil }
}

/// Die Zeile dazu, oben im Blatt.
struct DokumentWegZeile: View {
    @Binding var way: DokumentWeg
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            if way.isWorking {
                ProgressView(ganz: "Dokument wird abgelegt").foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, minHeight: 44)
            } else {
                DokumentMenue(source: $way.source, pick: model.data.documents.isEmpty ? nil : { Haptic.tap.play(); way.picks = true }) {
                    ZeichenReihe(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                        Image(systemName: "text.viewfinder").accessibilityHidden(true)
                    } content: {
                        Text.ganz("Aus Dokument").multilineTextAlignment(.leading)
                    }
                    .tapArea(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Theme.accent).formularZeile()
            }
        } footer: {
            Text.ganz("Lichtstand liest die Werte auf deinem iPhone aus. Du prüfst sie, bevor etwas eingetragen wird.")
        }
        .listRowBackground(Theme.card)
    }
}

extension View {
    /// `saved`: Auf der Prüfseite wurde etwas gesichert, und sie ist wieder zu.
    func dokumentWeg(_ way: Binding<DokumentWeg>, saved: @escaping () -> Void) -> some View { modifier(DokumentWegBlaetter(way: way, saved: saved)) }
}

private struct DokumentWegBlaetter: ViewModifier {
    @Binding var way: DokumentWeg
    let saved: () -> Void
    /// Die Prüfseite geht erst auf, wenn die Auswahl zu ist.
    @State private var chosen: HealthDocument?

    func body(content: Content) -> some View {
        content
            .dokumentAufnahme($way.source, isWorking: $way.isWorking, takesKnown: true) { way.examined = $0 }
            .sheet(isPresented: $way.picks, onDismiss: { way.examined = chosen; chosen = nil }) { DokumentAuswahl { chosen = $0 } }
            .befundPruefung($way.examined, saved: saved)
    }
}

/// Alle abgelegten Dokumente, das neueste oben.
private struct DokumentAuswahl: View {
    let choose: (HealthDocument) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let documents = DocumentMonth.all(model.data.documents).flatMap(\.documents)
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(documents) { document in
                        Button { Haptic.select.play(); choose(document); dismiss() } label: { DokumentZeile(document: document) }.buttonStyle(.card)
                        if document.id != documents.last?.id { Divider().overlay(Theme.line).padding(.leading, 98) }
                    }
                }
                .padding(.vertical, 6).glassCard(padding: 0).padding(Theme.Space.l)
            }
            .unterLeisteAusblenden().pageBackground(Theme.accent)
            .navigationTitle("Dokumente").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { Haptic.tap.play(); dismiss() } } }
        }
        .blattHoehe([.large])
    }
}
