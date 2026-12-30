import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alles, was man selbst eingetragen hat, nach Tagen. Tippen ändert oder löscht.
struct KoerperwerteView: View {
    /// Leer: alle Arten.
    var kind: BodyKind? = nil
    @Environment(AppModel.self) private var model
    @State private var entries: [BodyEntry]?
    @State private var problem: String?
    @State private var enters = false
    /// Nur der Knopf oben, die übrigen spüren sich schon beim Drücken.
    @State private var taps = 0
    @State private var edited: BodyEntry?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let problem { EmptyNote(symbol: "heart.slash", title: "Apple Health antwortet nicht", text: problem) }
                if let entries {
                    let shown = entries.filter { kind == nil || $0.result.kind == kind }
                    if shown.isEmpty, problem == nil {
                        EmptyNote(symbol: "scalemass", title: "Noch nichts eingetragen", text: "Trag Werte von deiner Waage, einem Körperscan oder einem Messgerät ein.", actionTitle: "Eintragen") { enters = true }
                    } else {
                        ForEach(days(shown), id: \.day) { day in card(day.day, day.entries) }
                        if !shown.isEmpty { missing(shown); note }
                    }
                } else {
                    ProgressView(ganz: "Einträge werden geladen").foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, minHeight: 240)
                }
            }
            .padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(Theme.strength)
        .navigationTitle(kind?.title ?? "Körperwerte").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Eintragen", systemImage: "plus") { enters = true; taps += 1 } } }
        .haptic(.tap, trigger: taps)
        .sheet(isPresented: $enters) { KoerperwertEintrag(kind.map { [$0] } ?? BodyKind.allCases) }
        .sheet(item: $edited) { KoerperwertEintrag($0) }
        .task(id: loadKey) { await load() }
        .refreshable { await load() }
    }

    /// Nach jeder Änderung neu: hier Eingetragenes sofort, Apple Health nach dem nächsten Laden.
    private var loadKey: String { "\(model.data.bodyResults.hashValue) \(model.lastRefresh?.timeIntervalSince1970 ?? 0) \(model.data.settings.demoMode)" }

    private func load() async {
        let (found, issue) = await model.body.entries()
        guard !Task.isCancelled else { return }
        entries = found; problem = issue?.localizedDescription
    }

    private func days(_ entries: [BodyEntry]) -> [(day: DayKey, entries: [BodyEntry])] {
        let order = BodyKind.allCases
        return Dictionary(grouping: entries, by: \.result.day).sorted { $0.key > $1.key }.map { day, all in
            (day, all.sorted { one, two in
                let first = order.firstIndex(of: one.result.kind) ?? 0, second = order.firstIndex(of: two.result.kind) ?? 0
                if first != second { return first < second }
                return one.result.date == two.result.date ? one.id.uuidString < two.id.uuidString : one.result.date > two.result.date
            })
        }
    }

    private func card(_ day: DayKey, _ entries: [BodyEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text.ganz(KoerperwertText.day(day)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft).padding(.top, Theme.Space.s).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                let all = estimates(day, entries)
                ForEach(entries) { entry in
                    Button { edited = entry } label: { KoerperwertZeile(entry: entry, showsPlace: !model.data.settings.demoMode) }.buttonStyle(.card)
                    // Neben dem Wert vom Gerät steht gleich der berechnete, auch wenn beide abweichen.
                    if entry.id == entries.last(where: { $0.result.kind == entry.result.kind })?.id, let estimate = all.first(where: { $0.kind == entry.result.kind }) { BerechneteZeile(estimate: estimate) }
                    if entry.id != entries.last?.id { Divider().overlay(Theme.line).padding(.leading, 60) }
                }
                ForEach(all.filter { one in !entries.contains { $0.result.kind == one.kind } }, id: \.kind) { estimate in
                    Divider().overlay(Theme.line).padding(.leading, 60)
                    BerechneteZeile(estimate: estimate, isAlone: true)
                }
            }
            .padding(.vertical, 6).glassCard(padding: 0)
        }
    }

    /// Aus den Werten desselben Tags, auch von einer Waage. Gespeichert wird davon nichts.
    private func estimates(_ day: DayKey, _ shown: [BodyEntry]) -> [BodyEstimate] {
        let all = (entries ?? []).map(\.result)
        return BodyEstimate.all(all, record: model.records[day], on: day, profile: model.data.profile).filter { kind == nil || $0.kind == kind }
    }

    /// Ohne Größe gibt es keinen FFMI. Dann steht da, was fehlt.
    @ViewBuilder private func missing(_ shown: [BodyEntry]) -> some View {
        if model.data.profile.heightCm == nil, kind == nil || kind == .ffmi, shown.contains(where: { [.weight, .leanMass, .ffmi].contains($0.result.kind) }) {
            Text.ganz("Um den FFMI selbst zu berechnen, braucht Lichtstand deine Größe. Trag sie in den Einstellungen im Profil ein.")
                .font(.footnote).foregroundStyle(Theme.attention).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs).padding(.top, Theme.Space.s)
        }
    }

    private var note: some View {
        Text.ganz("Hier steht, was du in Lichtstand eingetragen hast. Was Lichtstand selbst rechnet, heißt „berechnet“. Werte von Waagen und anderen Apps findest du im Verlauf.")
            .font(.footnote).foregroundStyle(Theme.textFaint).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs).padding(.top, Theme.Space.s)
    }
}

/// FFMI oder Grundumsatz, von Lichtstand gerechnet. Lässt sich nicht antippen, denn eingetragen ist hier nichts.
private struct BerechneteZeile: View {
    let estimate: BodyEstimate
    /// Es gibt an dem Tag keinen Wert vom Gerät.
    var isAlone = false

    private var source: String {
        switch (estimate.kind, estimate.basis) {
        case (.basalRate, .weight): "aus Gewicht, Größe und Alter"
        case (.basalRate, .leanMass): "aus der Magermasse"
        case (.basalRate, .weightAndFat): "aus Gewicht und Körperfett"
        case (_, .leanMass): "aus Magermasse und Größe"
        default: "aus Gewicht, Körperfett und Größe"
        }
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: isAlone ? estimate.kind.symbol : "equal").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.textSoft)
                .frame(width: 32, height: 32).background(Theme.textSoft.opacity(0.14), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz("\(estimate.kind.title), berechnet").font(.footnote).foregroundStyle(Theme.textSoft)
                Text.ganz(estimate.text).font(.headline.monospacedDigit()).foregroundStyle(Theme.text)
                Text.ganz(source).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            info
        }
        .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.s).padding(.vertical, 6).frame(minHeight: 58)
    }

    private var info: some View {
        let compare = "Dein Gerät rechnet mit einer eigenen Formel. Beide Werte dürfen voneinander abweichen."
        return estimate.kind == .ffmi
            ? InfoButton("FFMI", "Der FFMI ist deine Magermasse in Kilogramm, geteilt durch deine Größe in Metern zum Quadrat.", compare)
            : InfoButton("Grundumsatz", estimate.basis == .weight ? "Gerechnet nach Mifflin-St Jeor, weil deine Magermasse an diesem Tag fehlt." : "Gerechnet nach Katch-McArdle: 370 plus 21,6 mal deine Magermasse in Kilogramm.",
                         "So viel Energie braucht dein Körper am Tag in völliger Ruhe. Dein Kalorienziel ändert sich dadurch nicht.", compare)
    }
}

private struct KoerperwertZeile: View {
    let entry: BodyEntry, showsPlace: Bool

    /// Nur dort, wo Apple Health den Wert nehmen könnte. Bei den übrigen fehlte sonst scheinbar etwas.
    private var detail: String? {
        let time = entry.result.kind.isMomentary ? Format.clock(entry.result.date) : nil
        let place = showsPlace && entry.place == .phone && entry.result.kind.healthGroup != nil ? "nur in Lichtstand" : nil
        let source = entry.result.kind.isDeviceEstimate ? "laut Gerät" : nil
        let parts = [time, source, place].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: entry.result.kind.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(entry.result.kind.color)
                .frame(width: 32, height: 32).background(entry.result.kind.color.opacity(0.14), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(entry.result.kind.title).font(.footnote).foregroundStyle(Theme.textSoft)
                Text.ganz(BodyText.value(entry.result)).font(.headline.monospacedDigit()).foregroundStyle(Theme.text)
                if let detail { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textSoft) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote.weight(.medium)).foregroundStyle(Theme.textFaint).accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 6).frame(minHeight: 58).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityHint("Eintrag ändern")
    }
}
