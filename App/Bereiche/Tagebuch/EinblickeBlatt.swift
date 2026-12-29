import LichtstandKit
import LichtstandUI
import SwiftUI

// Was der Knopf „Einblicke“ öffnet, solange es noch keine Ergebnisse gibt: ein Blatt, das erklärt, was kommt und was noch fehlt.

/// Wohin der Knopf „Einblicke“ führt. Erklärt wird nur, wenn sicher nichts da ist: Beim Laden und nach einem Ladefehler sagt die Seite selbst, was los ist.
struct EinblickeWeg {
    var showsPage = false
    var showsSheet = false
    /// Im Blatt kamen Ergebnisse an und jemand will sie sehen. Die Seite öffnet erst, wenn das Blatt zu ist.
    var continues = false

    @MainActor mutating func open(_ model: AppModel) {
        if model.phase == .ready, !EinblickeStand.hasResults(model) { showsSheet = true } else { showsPage = true }
    }

    mutating func sheetClosed() {
        guard continues else { return }
        continues = false; showsPage = true
    }
}

extension View {
    /// Seite und Blatt zu `EinblickeWeg`.
    func einblickeOeffnen(_ way: Binding<EinblickeWeg>) -> some View {
        navigationDestination(isPresented: way.showsPage) { EinblickeView() }
            .sheet(isPresented: way.showsSheet, onDismiss: { way.wrappedValue.sheetClosed() }) {
                EinblickeBlatt { way.wrappedValue.continues = true }
            }
    }
}

/// Wie weit die Einträge sind. Gezählt wird nur in `InsightProgress`.
@MainActor
struct EinblickeStand {
    /// Genug Tage, aber kein klarer Unterschied.
    let ready: [InsightProgress]
    /// Die drei Einträge, denen am wenigsten Tage fehlen.
    let pending: [InsightProgress]
    /// Beantwortet ist etwas, aber keine einzige Nacht danach hat Messwerte.
    let lacksNights: Bool

    init(_ model: AppModel) {
        #if DEBUG
        let (journal, reports) = EinblickeBeispiel.shared.values(model)
        #else
        let (journal, reports) = (model.data.journal, model.output.days)
        #endif
        let all = InsightProgress.all(tags: model.data.tags, journal: journal, reports: reports, today: model.day)
        let counted = all.filter { $0.with + $0.without > 0 }
        ready = counted.filter { $0.missing == 0 }
        pending = Array(counted.filter { $0.missing > 0 }.sorted { $0.missing < $1.missing }.prefix(3))
        lacksNights = counted.isEmpty && all.contains { $0.unmeasured > 0 }
    }

    static func hasResults(_ model: AppModel) -> Bool {
        #if DEBUG
        if EinblickeBeispiel.shared.state != nil { return false }
        #endif
        return !model.output.insights.isEmpty
    }
}

#if DEBUG
/// Beispieldaten ohne Ergebnisse, für Tests im Simulator. Start: `-einblicke-leer <zustand>`. Ganz ohne Einträge: `-eigene -frisch`.
@MainActor @Observable
final class EinblickeBeispiel {
    enum Zustand: String {
        /// Drei Einträge, nur in der letzten Woche beantwortet, darunter zwei mit Skala.
        case fortschritt
        /// Genug Tage, kein klarer Unterschied.
        case unklar
        /// Antworten, aber keine Messwerte aus den Nächten.
        case naechte
        /// Wie `fortschritt`, bis der Test mit `Halt.rechnen` ruft. Dann sind die Ergebnisse da.
        case kommt
    }

    static let shared = EinblickeBeispiel()

    private(set) var state: Zustand?

    private init() {
        let args = Pruefansicht.arguments
        guard let i = args.firstIndex(of: "-einblicke-leer"), args.indices.contains(i + 1) else { return }
        state = Zustand(rawValue: args[i + 1])
    }

    func waitForResults() async {
        guard state == .kommt else { return }
        await Halt.rechnen.wait()
        if !Task.isCancelled { state = nil }
    }

    func values(_ model: AppModel) -> (journal: [JournalEntry], reports: [DayKey: DayReport]) {
        let journal = model.data.journal, reports = model.output.days
        switch state {
        case .fortschritt, .kommt:
            let first = model.day.adding(-7), shown = ["alcohol", "mood", "soreness"]
            return (journal.filter { $0.day >= first && shown.contains($0.tagID) }, reports)
        case .naechte: return (journal, [:])
        case .unklar, nil: return (journal, reports)
        }
    }
}
#endif

/// Das Blatt hinter „Einblicke“, solange es noch nichts zu zeigen gibt.
struct EinblickeBlatt: View {
    /// Merkt vor, dass nach dem Schließen die Seite kommt.
    let showResults: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CompactSheet("Einblicke") {
            EinblickeErklaerung()
        } actions: {
            // Ergebnisse können kommen, während das Blatt offen ist, etwa nach dem Zugriff auf Apple Health.
            if model.phase == .ready, EinblickeStand.hasResults(model) {
                Button(ganz: "Einblicke ansehen") { showResults(); dismiss() }.buttonStyle(.main)
            } else {
                Button(ganz: "Verstanden") { dismiss() }.buttonStyle(.main)
            }
        }
        #if DEBUG
        .task { await EinblickeBeispiel.shared.waitForResults() }
        #endif
    }
}

/// Beispiel, ein Satz und was noch fehlt. Steht im Blatt und auf der Seite, wenn dort nichts zu zeigen ist.
struct EinblickeErklaerung: View {
    @Environment(AppModel.self) private var model
    /// Der Zugriff auf Apple Health kam gerade dazu, die Nächte laden noch. Ein gewöhnliches Neuladen im Hintergrund zählt nicht.
    @State private var isConnecting = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            EinblickKarte(group: Self.example, tag: Self.exampleTag, color: Theme.attention, isExample: true)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text.ganz("Was tut deinem Schlaf gut?").font(.title3.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz("Einblicke vergleichen Schlaf und Erholung nach Tagen mit und ohne einen Eintrag.").font(.subheadline).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            current
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: model.needsHealthAccess) { old, new in if old, !new { isConnecting = true } }
        .onChange(of: model.isRefreshing) { _, isLoading in if !isLoading { isConnecting = false } }
    }

    /// Was über den eigenen Stand gerade zu sagen ist. Beim Laden und nach einem Fehler nie „Das fehlt noch“, das wüsste die App dann nicht.
    @ViewBuilder private var current: some View {
        switch model.phase {
        case .loading: loading
        case .failed: LoadFailureNote()
        case .ready:
            if isConnecting, model.isRefreshing, !EinblickeStand.hasResults(model) { loading } else {
                if model.needsHealthAccess {
                    HealthZugriffHinweis(text: "Dafür braucht Lichtstand deine Nächte aus Apple Health.")
                }
                if EinblickeStand.hasResults(model) {
                    EmptyNote(symbol: "sparkles", title: "Deine Einblicke sind da", text: "Es gibt jetzt genug Nächte für einen Vergleich.")
                } else {
                    EinblickeFehlt(stand: EinblickeStand(model))
                }
            }
        }
    }

    private var loading: some View {
        ProgressView(ganz: "Deine Nächte werden geladen").frame(maxWidth: .infinity).padding(Theme.Space.l)
    }

    private static let exampleTag = JournalTag(id: "alcohol", name: "Alkohol", symbol: "wineglass")

    /// Erfundene Werte. Vorgelesen beginnt jede Zeile mit „Beispiel“.
    private static let example = EinblickGruppe(id: exampleTag.id, name: exampleTag.name, items: [
        JournalInsight(tagID: exampleTag.id, tagName: exampleTag.name, outcome: .recovery, difference: -9,
                       differenceText: "Beispiel: Nach Tagen mit „Alkohol“ war die Erholung im Schnitt 9 Punkte niedriger.",
                       daysWith: 12, daysWithout: 30, certainty: 0.9, isHelpful: false),
        JournalInsight(tagID: exampleTag.id, tagName: exampleTag.name, outcome: .deepSleep, difference: -14,
                       differenceText: "Beispiel: Nach Tagen mit „Alkohol“ war der Tiefschlaf im Schnitt 14 Min. kürzer.",
                       daysWith: 12, daysWithout: 30, certainty: 0.9, isHelpful: false)
    ])
}

/// „Das fehlt noch“: der Stand der Einträge oder, ganz ohne, die drei Bedingungen.
private struct EinblickeFehlt: View {
    let stand: EinblickeStand
    @Environment(AppModel.self) private var model

    private let needed = InsightProgress.neededDays, window = InsightProgress.window

    var body: some View {
        if !stand.ready.isEmpty {
            EmptyNote(symbol: "equal.circle", title: "Noch kein klarer Unterschied", text: Self.unclear(stand.ready.map(\.name)))
        }
        if !stand.pending.isEmpty {
            section(info: "Es zählen die letzten \(window) Tage mit Messwerten aus der Nacht danach.") {
                ForEach(stand.pending) { item in EinblickFortschritt(item: item, tag: model.data.tags.first { $0.id == item.id }) }
            }
        } else if stand.lacksNights {
            EmptyNote(symbol: "moon.zzz.fill", title: "Es fehlen Messwerte", text: "Deine Einträge zählen, sobald es aus der Nacht danach Werte zu Schlaf oder Erholung gibt.")
        } else if stand.ready.isEmpty {
            section(note: "Für jeden Eintrag, in den letzten \(window) Tagen:") {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    EinblickBedingung(symbol: "checkmark", color: Theme.good, title: "Mindestens \(needed) Tage mit", text: "Haken, Menge oder hoher Wert")
                    EinblickBedingung(symbol: "xmark", color: Theme.attention, title: "Mindestens \(needed) Tage ohne", text: "Kreuz, 0 oder niedriger Wert. Offen zählt nicht.")
                    EinblickBedingung(symbol: "moon.fill", color: Theme.sleep, title: "Die Nacht danach", text: "Messwerte zu Schlaf oder Erholung")
                }
                .glassCard()
            }
        }
    }

    /// `note` steht darunter, `info` hinter dem „i“.
    private func section(note: String? = nil, info: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.xs) {
                    Text.ganz("Das fehlt noch").font(.sectionTitle).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    if let info { InfoButton("Fortschritt", info) }
                }
                if let note { Text.ganz(note).font(.subheadline).foregroundStyle(Theme.textSoft) }
            }
            .fixedSize(horizontal: false, vertical: true)
            content()
        }
    }

    private static func unclear(_ names: [String]) -> String {
        let shown = names.count == 4 ? 4 : 3      // nie „und 1 weitere Einträge“
        let list = names.prefix(shown).map { "„\($0)“" }.joined(separator: ", ") + (names.count > shown ? " und \(names.count - shown) weitere Einträge" : "")
        return "Für \(list) gibt es genug Tage. Die Nächte danach unterscheiden sich bisher nicht deutlich."
    }
}

/// Eine Bedingung mit Zeichen davor, in sehr großer Schrift darüber.
private struct EinblickBedingung: View {
    let symbol: String, color: Color, title: String, text: String

    var body: some View {
        ZeichenReihe(alignment: .center) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(color)
                .frame(width: 44, height: 44).background(color.opacity(0.18), in: .circle).accessibilityHidden(true)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(title).font(.headline).foregroundStyle(Theme.text)
                Text.ganz(text).font(.subheadline).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Ein Eintrag und seine Tage mit und ohne, je ein Feld pro nötigem Tag.
private struct EinblickFortschritt: View {
    let item: InsightProgress, tag: JournalTag?
    @Environment(\.dynamicTypeSize) private var typeSize

    private let needed = InsightProgress.neededDays
    private var isScale: Bool { tag?.input == .scale }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.m)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.xl))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: 10) {
                Text.ganz(tag.map { TagebuchEmoji.of($0) } ?? "📝").font(.title3)
            } content: {
                Text.ganz(item.name).font(.headline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            layout {
                days(isScale ? "Hoch" : "Mit", item.with)
                days(isScale ? "Niedrig" : "Ohne", item.without)
            }
        }
        .glassCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let with = isScale ? "Hoher Wert" : "Mit", without = isScale ? "Niedriger Wert" : "Ohne"
        return "\(item.name). \(with): \(count(item.with)) Tagen. \(without): \(count(item.without)) Tagen."
    }

    private func count(_ days: Int) -> String { "\(min(days, needed)) von \(needed)" }

    private func days(_ title: String, _ done: Int) -> some View {
        let name = Text.ganz(title).foregroundStyle(Theme.textSoft)
        let value = Text.ganz(count(done)).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.text)
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 0) { name; Spacer(minLength: Theme.Space.xs); value }
                VStack(alignment: .leading, spacing: 2) { name; value }
            }
            .font(.subheadline)
            HStack(spacing: Theme.Space.xs) {
                ForEach(0..<needed, id: \.self) { index in
                    Capsule().fill(index < done ? Theme.goldEdge : Theme.track).frame(height: 8)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
