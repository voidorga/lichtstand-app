import Charts
import Combine
import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Texte, Auswahlhilfen und Bausteine für die Übersicht und ihre Unterseiten.

/// Abstände der Übersicht und ihrer Unterseiten. Überschriften bringen oben 8 Punkt mit, daraus werden 28 zwischen Abschnitten.
enum Abstand { static let section = 20.0, header = 11.0, card = 10.0 }

enum HeuteText {
    static let locale = Locale(identifier: "de_DE")

    static func longDay(_ day: DayKey) -> String {
        day.start().formatted(Date.FormatStyle(locale: locale).weekday(.wide).day().month(.wide))
    }
    static func shortDay(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated).day().month(.abbreviated))
    }
    static func dayTitle(_ day: DayKey) -> String {
        switch day.days(since: .today) {
        case 0: "Heute"
        case -1: "Gestern"
        default: day.start().formatted(Date.FormatStyle(locale: locale).weekday(.wide))
        }
    }
    /// „23. Dez.“
    static func compactDay(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: locale).day().month(.abbreviated)) }
    /// „Heute, 23. Dezember“
    static func titledDay(_ day: DayKey) -> String {
        "\(dayTitle(day)), \(day.start().formatted(Date.FormatStyle(locale: locale).day().month(.wide)))"
    }
    /// Kurze Dauer für Kacheln: „22 Min.“, „1:48 Std.“
    static func compactDuration(_ minutes: Double) -> String {
        let parts = durationParts(minutes)
        return "\(parts.figure) \(parts.unit)"
    }
    /// Zahl und Einheit getrennt, für große Kacheln.
    static func durationParts(_ minutes: Double) -> (figure: String, unit: String) {
        let m = Int(minutes.rounded())
        return m < 60 ? ("\(m)", "Min.") : (String(format: "%d:%02d", m / 60, m % 60), "Std.")
    }
    static func score(_ value: Double?) -> String { value.map { Format.number($0) } ?? "–" }

    /// Beginnt groß, z. B. unter einem Ring. `capitalized` würde jedes Wort groß schreiben.
    static func title(_ word: String) -> String { word.prefix(1).uppercased() + word.dropFirst() }

    /// Satz für das „i“: wie stark jeder Teil in den Wert eingeht.
    static func shares(_ parts: [ScorePart]) -> String? {
        parts.isEmpty ? nil : "So stark zählt jeder Teil: " + parts.map { "\($0.name) \(Format.percent($0.weight))" }.joined(separator: ", ") + "."
    }

    static func sleepWord(_ report: SleepReport?) -> String {
        guard let report else { return "keine Daten" }
        return switch report.standing { case .good: "erholsam"; case .okay: "solide"; case .attention: "schwach"; case .unknown: "noch unklar" }
    }
    static func recoveryWord(_ report: RecoveryReport?) -> String {
        guard let report else { return "keine Daten" }
        return switch report.standing { case .good: "stark"; case .okay: "solide"; case .attention: "gering"; case .unknown: "noch unklar" }
    }
    static func loadWord(_ report: LoadReport?) -> String {
        guard let report else { return "keine Daten" }
        guard report.standing != .unknown else { return "noch unklar" }
        if report.isLimitOnly { return report.targetPosition == .above ? "über der Grenze" : "im Rahmen" }
        return switch report.targetPosition { case .below: "unter Ziel"; case .within: "im Ziel"; case .above: "über Ziel" }
    }
}

/// Die drei Stufen der Stresskurve, Grenzen aus dem Rechenkern.
enum StressLevel: CaseIterable {
    case low, medium, high
    static let mediumStart = StressReport.mediumStart, highStart = StressReport.highStart

    init(_ value: Double) { self = value < Self.mediumStart ? .low : (value < Self.highStart ? .medium : .high) }
    var name: String { switch self { case .low: "niedrig"; case .medium: "mittel"; case .high: "hoch" } }
    var title: String { name.capitalized }
    var color: Color { switch self { case .low: Ramp.stress.start; case .medium: Ramp.stress.middle; case .high: Ramp.stress.end } }
}

extension Array where Element == Sample {
    /// Messung, die dem Finger am nächsten liegt.
    func nearest(to date: Date?) -> Sample? {
        guard let date else { return nil }
        return self.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

extension DayKey {
    var interval: ClosedRange<Date> { start()...adding(1).start() }
}

struct DayValue: Identifiable {
    let day: DayKey, value: Double?
    var id: DayKey { day }
}

extension AppModel {
    /// Die letzten `count` Tage bis einschließlich des gewählten Tages, Lücken bleiben als `nil` erhalten.
    func dayValues(_ count: Int, _ value: (DayReport) -> Double?) -> [DayValue] {
        (0..<count).reversed().map { (offset: Int) -> DayValue in
            let day = selectedDay.adding(-offset)
            return DayValue(day: day, value: report(day).flatMap(value))
        }
    }
    var firstDay: DayKey { min(records.keys.min() ?? DayKey.today.adding(-30), .today) }
}

// MARK: Tag wählen

/// Zeile unter dem Seitentitel: „‹ Heute, 23. Dezember ⌄ ›“. Der Tag öffnet den Kalender.
struct DaySwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsCalendar = false

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: "Vorheriger Tag", days: -1, enabled: model.selectedDay > model.firstDay)
            Button { showsCalendar = true } label: {
                HStack(spacing: 6) {
                    Text.ganz(HeuteText.titledDay(model.selectedDay)).multilineTextAlignment(.center)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                .padding(.horizontal, Theme.Space.xs).tapArea()
            }
            .buttonStyle(.plain).accessibilityHint("Öffnet den Kalender")
            arrow("chevron.right", label: "Nächster Tag", days: 1, enabled: model.selectedDay < .today)
        }
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showsCalendar) { CalendarSheet() }
    }

    private func arrow(_ symbol: String, label: String, days: Int, enabled: Bool) -> some View {
        Button {
            let next = model.selectedDay.adding(days)
            if reduceMotion { model.selectedDay = next } else { withAnimation(.smooth(duration: 0.35)) { model.selectedDay = next } }
        } label: {
            Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).opacity(enabled ? 1 : 0.3)
                .tapSquare()
        }
        .buttonStyle(.plain).disabled(!enabled).accessibilityLabel(label)
    }
}

struct CalendarSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Tag", selection: selection, in: model.firstDay.start()...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().tint(Theme.accent)
                    .environment(\.locale, HeuteText.locale)
                    .padding(.horizontal, Theme.Space.l)
            }
            .navigationTitle("Tag wählen").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Heute") { model.selectedDay = .today; dismiss() }
                }
            }
        }
        .blattHoehe([.medium, .large])
    }

    private var selection: Binding<Date> {
        Binding(get: { model.selectedDay.start() }, set: { (date: Date) in model.selectedDay = DayKey(date); dismiss() })
    }
}

// MARK: Seitengerüst

/// Hinweis bei Ladefehlern; vorhandene Werte bleiben darunter sichtbar.
struct LoadFailureNote: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if case .failed(let reason) = model.phase {
            if model.lacksHealth {
                EmptyNote(symbol: "heart.slash", title: "Kein Apple Health", text: "Auf diesem Gerät lässt sich Apple Health nicht nutzen. Eintragen kannst du trotzdem. Beispieldaten zeigt der Demo-Modus in den Einstellungen.")
            } else {
                EmptyNote(symbol: "exclamationmark.triangle", title: "Laden hat nicht geklappt", text: reason, actionTitle: "Erneut versuchen") { Task { await model.refresh() } }
            }
        }
    }
}

/// Einladung, Apple Health zu verbinden, solange noch nie danach gefragt wurde.
struct HealthAccessCard: View {
    @Environment(AppModel.self) private var model
    @State private var isAsking = false

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: "heart.text.clipboard").font(.title).foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text.ganz("Apple Health verbinden").font(.sectionTitle).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz("Lichtstand liest Schlaf, Puls und Bewegung und berechnet daraus täglich deine Werte.")
                .font(.subheadline).foregroundStyle(Theme.textSoft)
            Button(ganz: "Zugriff erlauben", action: ask).buttonStyle(.main).disabled(isAsking)
            .padding(.top, Theme.Space.xs)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity).glassCard(padding: Theme.Space.xl)
    }

    private func ask() {
        isAsking = true
        Task { await model.requestHealthAccess(); isAsking = false }
    }
}

/// Hintergrund einer Unterseite.
enum PageLook { case glow(Color), night, nightLake, landscape, dunes, peaks(Color) }

private struct PageLookBackground: ViewModifier {
    let look: PageLook
    @ViewBuilder func body(content: Content) -> some View {
        switch look {
        case .glow(let color): content.scrollingBackdrop(tint: color.opacity(0.86), pattern: .bands) { VeilBackdrop(color: color) }.umbruchwache()
        case .night: content.environment(\.cardSurface, .night).scrollingBackdrop(ground: Theme.nightPage, tint: Ramp.sleep.end, rest: 0.4, pattern: .stars(from: 120)) { StarryBackdrop() }.umbruchwache()
        case .nightLake: content.environment(\.cardSurface, .night).scrollingBackdrop(ground: Theme.nightPage, tint: Ramp.sleep.end, rest: 0.4, pattern: .stars(from: 320)) { NightLakeBackdrop() }.umbruchwache()
        case .landscape: content.scrollingBackdrop(tint: Theme.accent.opacity(0.7), pattern: .hills) { LandscapeBackdrop() }.umbruchwache()
        case .peaks(let color): content.scrollingBackdrop(tint: color, pattern: .peaks) { PeakBackdrop() }.umbruchwache()
        case .dunes: content.scrollingBackdrop(tint: Theme.load.opacity(0.8), pattern: .dunes) { DuneBackdrop() }.umbruchwache()
        }
    }
}

/// Kulisse, die mit dem Inhalt nach oben wandert. Darunter bleibt die Farbe der Seite stehen, mit `tint` als Verlauf über die ganze Seite. Die Kulisse darf sie dann nicht füllen.
private struct ScrollingBackdrop<Backdrop: View>: ViewModifier {
    let ground: Color, tint: Color?, rest: Double, pattern: PagePattern?
    @ViewBuilder let backdrop: () -> Backdrop
    @State private var place = ScrollPlace()
    func body(content: Content) -> some View {
        // Ohne Motiv zählt nur der Weg, bis das Bild weggerollt ist.
        let end: CGFloat = pattern == nil ? 600 : .infinity
        return content
            .onScrollGeometryChange(for: CGFloat.self) { min(max($0.contentOffset.y + $0.contentInsets.top, 0), end) } action: { _, new in place.y = new }
            .background {
                ZStack {
                    if let tint { PageGradient(tint: tint, ground: ground, rest: rest) } else { ground.ignoresSafeArea() }
                    if let pattern { PagePatternLayer(pattern: pattern, color: tint ?? Theme.text, place: place) }
                    MovingBackdrop(place: place, backdrop: backdrop())
                }
            }
    }
}
private struct MovingBackdrop<Backdrop: View>: View {
    let place: ScrollPlace, backdrop: Backdrop
    var body: some View { backdrop.environment(\.isBackdropInView, place.y < 170).offset(y: -min(place.y, 600)) }
}
extension View {
    /// `pattern` führt das Motiv des Bildes darunter leise weiter.
    func scrollingBackdrop<Backdrop: View>(ground: Color = Theme.page, tint: Color? = nil, rest: Double = 0.26, pattern: PagePattern? = nil, @ViewBuilder _ backdrop: @escaping () -> Backdrop) -> some View {
        modifier(ScrollingBackdrop(ground: ground, tint: tint, rest: rest, pattern: pattern, backdrop: backdrop))
    }
}

/// Gerüst jeder Unterseite: Titel, Tag darunter, Inhalt, Erklärung hinter dem „i“.
struct DetailPage<Content: View>: View {
    let title: String, look: PageLook
    /// Absätze für das Blatt hinter dem „i“.
    var about: [String] = []
    /// Seiten ohne Tagesbezug lassen die Tageswahl weg.
    var showsDay = true
    @ViewBuilder let content: () -> Content
    @State private var showsAbout = false

    var body: some View {
        ScrollView {
            VStack(spacing: Abstand.section) {
                if showsDay { DaySwitcher().padding(.bottom, -Theme.Space.m) }
                LoadFailureNote()
                content()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xxl)
        }
        .modifier(PageLookBackground(look: look))
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .shownPage(ShownPage(rawValue: title))
        .toolbar {
            if !about.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Erklärung", systemImage: "info") { showsAbout = true }
                }
            }
        }
        .sheet(isPresented: $showsAbout) { AboutSheet(title: title, paragraphs: about) }
    }
}

/// Was ein Wert bedeutet, in ganzen Sätzen.
private struct AboutSheet: View {
    let title: String, paragraphs: [String]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    ForEach(paragraphs, id: \.self) { (text: String) in
                        Text.ganz(text).font(.body).lineSpacing(4).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(Theme.Space.xl)
            }
            .pageBackground()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
        .blattHoehe([.medium, .large])
    }
}

/// Großer Ring in der Mitte, auf Wunsch mit einem Satz darunter.
struct DetailHero: View {
    let label: String, value: Double?, ramp: Ramp
    var headline: String?
    /// Zeigt gut oder auffällig als farbiges Zeichen. Die Worte dazu stehen in der Überschrift.
    var standing = Standing.okay
    /// Schraffierter Zielbereich im Ring.
    var target: ClosedRange<Double>?
    @ScaledMetric(relativeTo: .title2) private var size = 158.0

    private var sign: String? {
        switch standing { case .good: "checkmark.circle.fill"; case .attention: "exclamationmark.triangle.fill"; case .okay, .unknown: nil }
    }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            ScoreRing(value: value, ramp: ramp, target: target).frame(width: min(size, 240), height: min(size, 240)).accessibilityLabel(label)
            if let headline {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let sign { Image(systemName: sign).imageScale(.small).foregroundStyle(Theme.color(standing)).accessibilityHidden(true) }
                    Text.ganz(headline).foregroundStyle(Theme.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .font(.headline)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Überschrift mit Karte darunter.
struct CardSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader(title)
            VStack(alignment: .leading, spacing: Theme.Space.l) { content() }.glassCard()
        }
    }
}

/// Teile eines Werts als große Kacheln. Mit `vitals` zeigen sie den eigenen Bereich und öffnen den Verlauf.
struct PartsSection: View {
    let parts: [ScorePart], color: Color
    var vitals: [VitalReport] = []
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: Abstand.header) {
                SectionHeader("So setzt sich der Wert zusammen")
                VStack(spacing: Abstand.card) {
                    ForEach(rows, id: \.first?.id) { (row: [ScorePart]) in
                        // Zwei Kacheln nebeneinander sind gleich hoch, auch wenn nur eine zwei Zeilen braucht.
                        HStack(spacing: Abstand.card) { ForEach(row) { (part: ScorePart) in cell(part) } }
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// Bei ungerader Anzahl steht der wichtigste Teil allein und breit oben.
    private var rows: [[ScorePart]] {
        guard !typeSize.isAccessibilitySize else { return parts.map { [$0] } }
        let lead: Int = parts.count % 2
        var result: [[ScorePart]] = []
        if lead == 1 { result.append([parts[0]]) }
        for index in stride(from: lead, to: parts.count, by: 2) {
            result.append([parts[index], parts[index + 1]])
        }
        return result
    }

    @ViewBuilder private func cell(_ part: ScorePart) -> some View {
        if let vital = vitals.first(where: { $0.kind == part.vital && $0.value != nil }) {
            NavigationLink { VitalDetailView(kind: vital.kind) } label: { VitalTile(vital: vital) }.buttonStyle(.card)
        } else {
            let value = TileValue(part.valueText)
            // Einen Haken gibt es nur für „gut“. „In Ordnung“ steht ohne Zeichen da, sonst stünde er auch neben fehlendem Schlaf.
            ValueTile(symbol: part.symbol, title: part.name, value: value.number, unit: value.unit, status: part.comparison, standing: part.standing == .okay ? .unknown : part.standing,
                      side: part.id == "sleep" ? .share(part.points / 100) : .none, color: part.standing == .attention ? nil : part.id == "sleep" ? color : Theme.textSoft)
        }
    }
}

/// Vitalwert mit eigenem Bereich. Die Einordnung kommt immer aus dem Rechenkern, die Kachel färbt nichts selbst.
struct VitalTile: View {
    let vital: VitalReport

    var body: some View {
        let value = vital.value == nil ? nil : TileValue(vital.valueText)
        ValueTile(symbol: vital.kind.symbol, title: vital.shortName, value: value?.number, unit: value?.unit, status: vital.value != nil && vital.standing == .unknown ? nil : vital.statusText, standing: vital.standing,
                  side: side, color: vital.standing == .okay ? Theme.textSoft : nil)
    }

    private var side: ValueTile.Side {
        guard let value = vital.value, let low = vital.low, let high = vital.high, high > low else { return .none }
        return .scale(value: value, usual: low...high)
    }
}

private extension ScorePart {
    var symbol: String {
        if let vital { return vital.symbol }
        return switch id {
        case "heartRate": "heart.fill"
        case "sleep", "duration": "moon.fill"
        case "deep": "moon.zzz.fill"
        case "rem": "sparkles"
        case "dip": "arrow.down.heart.fill"
        case "efficiency": "bed.double.fill"
        case "continuity": "powersleep"
        case "regularity": "clock.arrow.2.circlepath"
        default: "circle.fill"
        }
    }
}

/// Ein geteilter Balken und darunter je Teil eine Zeile mit Anteil und wahlweise der Menge, z. B. einer Dauer.
struct SplitRows: View {
    struct Item: Identifiable { let id: String, amount: Double, color: Color; var detail: String? }
    /// Reihenfolge der Zeilen. Der Balken beginnt links mit dem letzten, wenn `isReversed`.
    let items: [Item]
    var isReversed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let total = max(items.reduce(0) { $0 + $1.amount }, 0.0001)
        bar(total)
        ForEach(items) { (item: Item) in row(item, total) }
    }

    private func bar(_ total: Double) -> some View {
        let visible = (isReversed ? items.reversed() : items).filter { $0.amount > 0 }
        return GeometryReader { (geo: GeometryProxy) in
            let room = geo.size.width - CGFloat(max(visible.count - 1, 0)) * 3
            HStack(spacing: 3) {
                ForEach(visible) { (item: Item) in
                    Capsule().fill(item.color.gradient).frame(width: max(0, room * CGFloat(item.amount / total)))
                }
            }
        }
        .frame(height: 16).accessibilityHidden(true)
    }

    private func row(_ item: Item, _ total: Double) -> some View {
        // In den Bedienungshilfe-Größen steht der Name allein, daneben bliebe ihm kaum Platz.
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Space.s))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Circle().fill(item.color).frame(width: 10, height: 10).accessibilityHidden(true)
                Text.ganz(item.id).foregroundStyle(Theme.text)
            }
            if !isLarge { Spacer(minLength: Theme.Space.s) }
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text.ganz(Format.percent(item.amount / total)).fontWeight(.semibold).foregroundStyle(item.amount > 0 ? Theme.text : Theme.textFaint)
                if let detail = item.detail { Text.ganz(detail).foregroundStyle(Theme.textSoft).frame(minWidth: isLarge ? nil : 84, alignment: .trailing) }
            }
        }
        .font(.subheadline.monospacedDigit())
        .accessibilityElement(children: .combine)
    }
}

struct TileGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        [GridItem(typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 130), spacing: Theme.Space.l, alignment: .topLeading)]
    }
    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.l) { content() }
    }
}

// MARK: Diagramme

/// Zeile über einem Diagramm. Zeigt beim Berühren den gewählten Punkt, sonst die Zusammenfassung.
struct ChartReadout: View {
    let caption: String, value: String
    var color = Theme.text
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz(caption).font(.footnote).foregroundStyle(Theme.textSoft)
            Text.ganz(value).scaledFigure(24).foregroundStyle(color)
                .contentTransition(.numericText()).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Dichte Kurven liest VoiceOver als einen Satz vor statt als hunderte Einzelpunkte.
    func chartSummary(_ text: String) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// Verweis neben einer Überschrift, der den langen Verlauf eines Werts öffnet.
struct TrendLink: View {
    let metric: TrendMetric
    var body: some View {
        NavigationLink { VerlaufView(metric: metric) } label: { LinkText("Mehr") }
            .accessibilityLabel("Längeren Verlauf öffnen: \(metric.name)")
    }
}
