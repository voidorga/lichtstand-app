import LichtstandKit
import LichtstandUI
import SwiftUI

/// Übersicht: der gewählte Tag auf einen Blick.
struct HeuteView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var showsCalendar = false
    /// Belastung, Erholung oder Schlaf ist offen oder war es, bevor das Gespräch daraus aufging.
    @State private var hasOpenScore = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.section) {
                    TodayHeader()
                    WeckerWarnung().aufbau(0.35)
                    DayRings(day: model.selectedDay) { router.show(.score($0)) }.padding(.vertical, -Theme.Space.xs)
                    // Ohne Apple Health erklärt `RingNote`, was trotzdem geht.
                    if !model.lacksHealth { LoadFailureNote().aufbau(0.35) }
                    RingNote(reload: reload).aufbau(0.35)
                    content
                    if model.selectedDay == .today, model.data.settings.cycle.onToday { ZyklusEinstieg().aufbau(0.8) }
                }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.l)
            }
            .refreshable { await reload() }
            .unterLeisteAusblenden().scrollingBackdrop { TimelineView(.everyMinute) { time in SkyBackdrop(weather: weather?.symbol, daytime: sky(at: time.date)) } }
            .navigationTitle("Übersicht").navigationBarTitleDisplayMode(.inline)
            .shownPage(.today)
            .toolbar(removing: .title)
            .toolbar { bar }
            .sheet(isPresented: $showsCalendar) { CalendarSheet() }
        }
        .task(id: model.data.settings.weatherEnabled) {
            if model.data.settings.weatherEnabled { await WeatherService.shared.refresh() }
        }
        // Unter einem Blatt bleibt diese Seite stehen und meldet sich nicht von selbst zurück.
        .onChange(of: router.sheet?.id) {
            if router.sheet?.isScore == true { hasOpenScore = true } else if hasOpenScore, router.sheet == nil, router.next == nil { hasOpenScore = false; model.lastPage = .today }
        }
        // Diese Seite steht als erste. Hier enden Live-Aktivitäten, zu denen es kein offenes Training mehr gibt.
        .onChange(of: model.openSession?.id, initial: true) { _, open in KraftAnzeige.end(except: open) }
    }

    private var weather: WeatherService.Current? { model.data.settings.weatherEnabled ? WeatherService.shared.current : nil }

    /// Mit Wetter nach der Sonne am Ort, sonst nach der Uhr. Die Begrüßung geht immer nach der Uhr.
    private func sky(at now: Date) -> Daytime { weather.map { Daytime($0.sun.light(at: now)) } ?? .at(model.clock) }

    // MARK: Leiste

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showsCalendar = true } label: { dayLabel }.buttonStyle(.plain)
                .accessibilityLabel(HeuteText.titledDay(model.selectedDay)).accessibilityHint("Öffnet den Kalender")
                .accessibilityAction(named: "Vorheriger Tag") { move(-1) }
                .accessibilityAction(named: "Nächster Tag") { move(1) }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { router.section = .training } label: {
                Image(systemName: "figure.run").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 33, height: 33).background(Theme.accent.opacity(0.24), in: .circle)
            }
            .accessibilityLabel("Zur Seite Fitness")
            ProfilKnopf()
        }
    }

    private var dayLabel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text.ganz(HeuteText.dayTitle(model.selectedDay)).font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
            HStack(spacing: 6) {
                Text.ganz(HeuteText.compactDay(model.selectedDay)).font(.headline).foregroundStyle(Theme.text)
                Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSoft)
            }
        }
        .lineLimit(1).fixedSize().tapArea().dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func move(_ days: Int) {
        let next = model.selectedDay.adding(days)
        if next >= model.firstDay, next <= .today { model.selectedDay = next }
    }

    // MARK: Inhalt

    @ViewBuilder private var content: some View {
        if model.needsHealthAccess {
            // Ohne Zugriff gibt es nur, was selbst eingetragen ist. Leere Karten bleiben weg.
            // Nach einem Ladefehler steht darüber schon, was zu tun ist.
            if !model.hasFailed { HealthAccessCard() }
            TodayNutrition(report: model.selected?.nutrition)
        } else if let report = model.selected {
            if let focus { SchwerpunktKarte(focus: focus, report: report).aufbau(0.4) }
            HinweisStapel(items: Kartenvorrat.shared.items(report.briefings, on: .overview, day: report.day, model), persona: model.data.settings.persona).id(report.day).aufbau(0.6)
            StressAndEnergy(report: report).aufbau(0.7)
            if focus != .food { TodayNutrition(report: report.nutrition).aufbau(0.75) }
            TodayVitals(vitals: report.vitals).aufbau(0.8)
        } else if model.isRefreshing {
            Wartezeile(text: "Lichtstand liest deine Werte …").font(.subheadline).glassCard()
        } else if model.phase == .ready, model.selectedDay != .today, model.healthSource != .unavailable {
            // Für heute und ohne Apple Health steht das schon unter den Ringen.
            EmptyNote(symbol: "calendar", title: "Keine Werte an diesem Tag",
                      text: "Apple Health hat für diesen Tag nichts aufgezeichnet.",
                      actionTitle: "Zu heute") { model.selectedDay = .today }
        }
    }

    private var focus: Focus? { model.data.settings.focus }

    /// Eigener Task: SwiftUI darf die Zieh-Geste abbrechen, die Berechnung läuft trotzdem zu Ende.
    private func reload() async {
        await Task {
            await model.refresh()
            Kartenvorrat.shared.refresh(model, isPulled: true)
            if model.data.settings.weatherEnabled { await WeatherService.shared.refresh() }
        }.value
    }
}

/// Tageszeit für Begrüßung und Himmel.
enum Daytime {
    case morning, day, evening, night

    init(_ light: SunTimes.Light) {
        switch light { case .morning: self = .morning; case .day: self = .day; case .evening: self = .evening; case .night: self = .night }
    }

    static func at(_ date: Date) -> Daytime {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<11: .morning
        case 11..<18: .day
        case 18..<23: .evening
        default: .night
        }
    }
    var greeting: String {
        switch self { case .morning: "Guten Morgen"; case .day: "Guten Tag"; case .evening: "Guten Abend"; case .night: "Hallo" }
    }
}

// MARK: Begrüßung

private struct TodayHeader: View {
    private enum Page: String, Identifiable { case name, weather; var id: String { rawValue } }
    @Environment(AppModel.self) private var model
    @State private var page: Page?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            PageTitle(title).aufbau(0.2)
            // Jede Zeile ist eine Tippfläche hoch. Ohne Abstand dazwischen, aber auch ohne dass eine in die nächste ragt.
            VStack(alignment: .leading, spacing: 0) {
                if model.selectedDay != .today {
                    link("Zurück zu heute", symbol: "arrow.uturn.backward", haptic: nil) { model.selectedDay = .today }
                } else { today }
            }
            .font(.callout.weight(.medium)).foregroundStyle(Theme.textSoft).padding(.top, -Theme.Space.xs).padding(.bottom, -Theme.Space.s).aufbau(0.25)
        }
        .sheet(item: $page) { page in
            switch page { case .name: NameBlatt(); case .weather: WetterBlatt() }
        }
    }

    private var title: String {
        guard model.selectedDay == .today else { return HeuteText.longDay(model.selectedDay) }
        let greeting = Daytime.at(model.clock).greeting
        return model.data.profile.firstName.map { "\(greeting), \($0)!" } ?? "\(greeting)!"
    }

    /// Name und Wetter stehen nebeneinander, untereinander nur, wenn die Breite nicht reicht.
    @ViewBuilder private var today: some View {
        if model.data.settings.asksForName(model.data.profile) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s) { questions }
                VStack(alignment: .leading, spacing: 0) { questions }
            }
        } else { WetterKopf { page = .weather } }
    }

    @ViewBuilder private var questions: some View {
        KopfKapsel(text: "Wie heißt du?", symbol: "person.fill") { page = .name }
        WetterKopf { page = .weather }
    }

    /// Zeile zum Tippen, `haptic: nil`, wo der Wechsel des Tages schon eine spielt.
    private func link(_ text: String, symbol: String, haptic: Haptic? = .tap, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { Text.ganz(text); Image(systemName: symbol).font(.footnote.weight(.semibold)).accessibilityHidden(true) }
        }
        .buttonStyle(TextButtonStyle(alignment: .leading, haptic: haptic))
    }
}

// MARK: Die drei Ringe

typealias DayScore = RingKind

extension RingKind {
    /// Ein Wort zu einem sicheren Wert.
    func word(_ report: DayReport?) -> String {
        switch self { case .load: HeuteText.loadWord(report?.load); case .recovery: HeuteText.recoveryWord(report?.recovery); case .sleep: HeuteText.sleepWord(report?.sleep) }
    }
    @MainActor @ViewBuilder var page: some View {
        switch self { case .load: BelastungView(); case .recovery: ErholungView(); case .sleep: SchlafView() }
    }
}

/// Eine Seite Ringe je Tag. Wischen wechselt den Tag, wie der Kalender oben links.
private struct DayRings: View {
    let day: DayKey, open: (DayScore) -> Void
    @Environment(AppModel.self) private var model
    @State private var shown: DayKey?
    /// Höchste Zeile bisher je Schriftgröße. Die `LazyHStack` behielte sonst die Höhe eines Tages ohne „geschätzt“, und wo es dazukommt, würde der Ring kleiner.
    @State private var heights: [DynamicTypeSize: CGFloat] = [:]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(day: DayKey, open: @escaping (DayScore) -> Void) {
        self.day = day; self.open = open; _shown = State(initialValue: day)
    }

    private var days: [DayKey] {
        let first = model.firstDay
        return (0...max(DayKey.today.days(since: first), 0)).map { first.adding($0) }
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(days, id: \.self) { (item: DayKey) in
                    RingRow(day: item, isCurrent: item == day, open: open)
                        .padding(.horizontal, Theme.Space.l + 4).padding(.vertical, Theme.Space.m)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { heights[typeSize] = max(heights[typeSize] ?? 0, $0) }
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .frame(height: heights[typeSize])
        .scrollTargetBehavior(.paging).scrollPosition(id: $shown).defaultScrollAnchor(.trailing).scrollIndicators(.hidden)
        .padding(.horizontal, -Theme.Space.l)
        .onChange(of: shown) { _, new in if let new, new != model.selectedDay { model.selectedDay = new } }
        .onChange(of: day) { _, new in if shown != new { shown = new } }
        .sensoryFeedback(.selection, trigger: day)
    }
}

private struct RingRow: View {
    let day: DayKey, isCurrent: Bool, open: (DayScore) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var flight = Ringflug.shared

    var body: some View {
        let report = model.report(day), rings = RingSet(report, source: model.healthSource), isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: 17))
        layout {
            ForEach(DayScore.allCases) { (score: DayScore) in
                Button { open(score) } label: {
                    RingTile(score.name, ring: rings[score], ramp: score.ramp, target: score == .load ? report?.load?.target.range : nil)
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { if isCurrent { flight.arrives(score, at: $0) } }
                }
                    .buttonStyle(.card)
                    .accessibilityLabel(score.name).accessibilityValue(spoken(score, rings[score], report))
            }
        }
        .accessibilityHidden(!isCurrent)
        // Nach der Einrichtung kommen die Ringe von dort angeflogen, siehe `Ringflug`.
        .environment(\.ringEntrance, flight.isOn ? .stands : .fills).opacity(flight.showsCopies ? 0 : 1)
    }

    private func spoken(_ score: DayScore, _ ring: Ring, _ report: DayReport?) -> String {
        guard case .sure = ring else { return ring.spoken }
        let goal = score == .load ? report?.load.map { ", \($0.target.text) Prozent" } ?? "" : ""
        return "\(ring.spoken), \(score.word(report))\(goal)"
    }
}

/// Unter den Ringen: warum einer leer ist, oder eine Karte, solange für den Tag noch gar nichts da ist.
private struct RingNote: View {
    let reload: () async -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let rings = RingSet(model.output, on: model.selectedDay, today: .today, source: model.healthSource)
        // Vor der ersten Verbindung sagt es die Karte zum Zugriff, nach einem Ladefehler die Karte dazu.
        if rings.source != .notConnected, model.phase == .ready || model.lacksHealth, model.selected != nil || !model.isRefreshing {
            if let note = rings.emptyNote {
                if model.selectedDay != .today { EmptyNote(symbol: "calendar", title: note.title, text: note.text, actionTitle: "Zu heute") { model.selectedDay = .today } }
                else if rings.source == .unavailable { EmptyNote(symbol: "flame", title: note.title, text: note.text) } else {
                    EmptyNote(symbol: "heart.text.clipboard", title: note.title, text: note.text, actionTitle: "Neu laden") { Task { await reload() } }
                }
            } else if model.selected != nil, !rings.reasons.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    ForEach(rings.reasons, id: \.self) { Text.ganz($0).fixedSize(horizontal: false, vertical: true) }
                }
                .font(.footnote).foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
