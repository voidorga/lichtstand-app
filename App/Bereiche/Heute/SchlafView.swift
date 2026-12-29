import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

struct SchlafView: View {
    @Environment(AppModel.self) private var model
    @State private var showsNeed = false
    @State private var showsGoal = false

    var body: some View {
        let record = model.record(model.selectedDay)
        DetailPage(title: "Schlaf", look: .nightLake, about: about) {
            if let sleep = model.selected?.sleep {
                DetailHero(label: "Schlaf", value: sleep.score, ramp: .sleep)
                VStack(spacing: Abstand.card) {
                    if let session = record?.sleep, session.segments.contains(where: { $0.stage != .inBed }) { Hypnogram(session: session) }
                    StageTiles(report: sleep)
                    needRow(sleep)
                    if asksForGoal { goalRow }
                }
                facts(sleep)
                PartsSection(parts: sleep.allParts, color: Theme.sleep)
            } else {
                EmptyNote(symbol: "moon.zzz", title: "Keine Nacht aufgezeichnet", text: "Trage deine Apple Watch im Schlaf und schalte in der Health-App den Schlaffokus ein.")
                if asksForGoal { goalRow }
            }
            if let naps = record?.naps, !naps.isEmpty { napSection(naps) }
            SleepAccountSection()
            if model.selectedDay == .today { TonightSection(plan: model.selected?.sleep?.tonight) }
            TwoWeekSection(title: "Schlafwert, 14 Tage", ramp: .sleepTrend, metric: .sleepScore, isClose: true, text: { "\(Format.number($0)) %" }) { $0.sleep?.score }
        }
        // Die Uhr verweist für den Wecker hierher.
        .toolbar { ToolbarItem(placement: .topBarTrailing) { WeckerSymbol() } }
        .sheet(isPresented: $showsNeed) { if let sleep = model.selected?.sleep { SleepNeedSheet(sleep: sleep) } }
        .sheet(isPresented: $showsGoal) { SchlafzielBlatt() }
    }

    private var about: [String] {
        var text = ["Der Wert fasst zusammen, wie gut deine Nacht zu deinem Bedarf gepasst hat."]
        if let sleep = model.selected?.sleep, let shares = HeuteText.shares(sleep.allParts) { text.append(shares) }
        return text + [
         "Schlafphasen schätzt die Uhr aus Bewegung und Puls. Einzelne Minuten sind ungenau, der Trend über mehrere Nächte ist verlässlicher.",
         "Die Anteile der Phasen beziehen sich auf die ganze Nacht mit der wachen Zeit. Zusammen ergeben sie 100 %.",
         "Das Schlafkonto vergleicht die letzten 7 Tage mit deinem Schlafziel. Unter der Null fehlt dir Schlaf, darüber hattest du mehr. Jüngere Nächte zählen stärker."]
    }

    /// Der Bedarf der kommenden Nacht steht weiter unten auf der Seite.
    private var needTitle: String { model.selectedDay == .today ? "Schlafbedarf letzte Nacht" : "Schlafbedarf dieser Nacht" }

    private func needRow(_ sleep: SleepReport) -> some View {
        Button { showsNeed = true } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s) {
                    Text.ganz(needTitle); Spacer(minLength: Theme.Space.s); Text.ganz(Format.duration(sleep.needMinutes)); arrow
                }
                .fixedSize(horizontal: false, vertical: true).lineLimit(1)
                VStack(alignment: .leading, spacing: 2) { Text.ganz(needTitle); HStack { Text.ganz(Format.duration(sleep.needMinutes)); arrow } }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(minHeight: 22).glassCard(padding: 14, radius: 22)
        }
        .buttonStyle(.card)
    }
    /// Steht nur da, bis jemand ein Ziel wählt. Danach lässt es sich hinter „Schlafbedarf“ und im Profil ändern.
    private var asksForGoal: Bool { model.data.profile.sleepNeedOverride == nil && !model.data.settings.demoMode && model.selectedDay == .today }

    private var goalRow: some View {
        Button { showsGoal = true } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "target").foregroundStyle(Theme.sleep).accessibilityHidden(true)
                Text.ganz("Schlafziel festlegen").fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.s); arrow
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(minHeight: 22).glassCard(padding: 14, radius: 22)
        }
        .buttonStyle(.card)
    }
    private var arrow: some View { Image(systemName: "arrow.right").foregroundStyle(Theme.textSoft).accessibilityHidden(true) }

    private func facts(_ sleep: SleepReport) -> some View {
        CardSection(title: "Die Nacht im Einzelnen") {
            TileGrid {
                StatTile("Geschlafen", value: HeuteText.compactDuration(sleep.asleepMinutes))
                StatTile("Zeit im Bett", value: HeuteText.compactDuration(sleep.inBedMinutes))
                StatTile("Ins Bett", value: Format.time(sleep.bedtime), unit: "Uhr")
                StatTile("Aufgewacht", value: Format.time(sleep.wakeTime), unit: "Uhr")
                StatTile("Effizienz", value: Format.number(sleep.efficiency * 100), unit: "%")
                StatTile("Wachphasen", value: Format.number(Double(sleep.awakenings)), unit: "ab 5 Min.")
                if let latency = sleep.latencyMinutes { StatTile("Einschlafen", value: HeuteText.compactDuration(latency)) }
            }
        }
    }

    private func napSection(_ naps: [SleepSession]) -> some View {
        CardSection(title: "Nickerchen") {
            ForEach(naps) { (nap: SleepSession) in
                ValueLine("\(Format.time(nap.start)) bis \(Format.clock(nap.end))", Format.duration(nap.asleepMinutes)).font(.subheadline)
            }
        }
    }
}

/// Bedarf, Schlaf und Schlafkonto der gewählten Nacht zum Nachrechnen.
private struct SleepNeedSheet: View {
    let sleep: SleepReport
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var showsGoal = false

    var body: some View {
        let gap = sleep.asleepMinutes - sleep.needMinutes
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    VStack(spacing: Theme.Space.m) {
                        ValueLine(isOwn ? "Schlafziel" : "Empfehlung", Format.duration(sleep.goalMinutes))
                        ValueLine("Bedarf", Format.duration(sleep.needMinutes))
                        ValueLine("Geschlafen", Format.duration(sleep.asleepMinutes))
                        ValueLine(gap < 0 ? "Es fehlten" : "Mehr als nötig", Format.duration(abs(gap)), color: gap < -20 ? Theme.attention : Theme.good)
                        ValueLine("Schlafkonto aus 7 Tagen", TrendMetric.accountText(sleep.accountMinutes))
                    }
                    .font(.subheadline).glassCard()
                    Text.ganz("Zu \(isOwn ? "deinem Schlafziel" : "der Empfehlung für dein Alter") kommen Belastung und Schlafdefizit dazu. Ein Nickerchen senkt das Defizit.")
                        .font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
                    if !model.data.settings.demoMode {
                        Button(ganz: isOwn ? "Schlafziel ändern" : "Schlafziel festlegen") { showsGoal = true }.buttonStyle(.main)
                    }
                }
                .padding(Theme.Space.l)
            }
            .starrySheetBackground()
            .sheet(isPresented: $showsGoal) { SchlafzielBlatt() }
            .navigationTitle("Schlafbedarf").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
        .blattHoehe([.medium, .large])
    }

    private var isOwn: Bool { model.data.profile.sleepNeedOverride != nil }
}

/// Phasen der Nacht als Treppe, senkrecht verbunden. Streichen zeigt die Phase am Finger.
private struct Hypnogram: View {
    let session: SleepSession
    @State private var selection: Date?

    private struct Step: Identifiable { let id: Int, time: Date, from: Double, to: Double, low: Color, high: Color }

    private var segments: [SleepSegment] { session.segments.filter { $0.stage != .inBed } }
    private var hasStages: Bool { session.hasStages }

    private func level(_ stage: SleepStage) -> Double {
        guard hasStages else { return stage == .awake ? 1 : 0 }
        return switch stage { case .awake, .inBed: 3; case .rem: 2; case .core, .asleep: 1; case .deep: 0 }
    }

    private var steps: [Step] {
        let list = segments
        guard list.count > 1 else { return [] }
        return (1..<list.count).compactMap { (i: Int) -> Step? in
            let before = level(list[i - 1].stage), after = level(list[i].stage)
            // Lücken in der Aufzeichnung bleiben sichtbar.
            guard before != after, list[i].start.timeIntervalSince(list[i - 1].end) < 120 else { return nil }
            let first = Theme.color(list[i - 1].stage), second = Theme.color(list[i].stage)
            return Step(id: i, time: list[i].start, from: min(before, after), to: max(before, after), low: before < after ? first : second, high: before < after ? second : first)
        }
    }

    private var picked: SleepSegment? {
        guard let selection else { return nil }
        return segments.first { $0.start <= selection && selection < $0.end } ?? (selection >= session.end ? segments.last : nil)
    }

    var body: some View {
        let pick = picked
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Schlafphasen")
            VStack(spacing: Theme.Space.s) {
                ChartReadout(caption: "Geschlafen", value: Format.duration(session.asleepMinutes))
                    .opacity(selection == nil ? 1 : 0).animation(.smooth(duration: 0.15), value: selection == nil).padding(.bottom, Theme.Space.xs)
                chart(pick)
                HStack {
                    edge("moon.fill", session.start, "Beginn um")
                    Spacer()
                    edge("sun.max.fill", session.end, "Ende um")
                }
            }
            .padding(Theme.Space.l)
            .background(Theme.nightTrack, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.nightLine, lineWidth: 1) }
        }
    }

    /// Der Strich folgt dem Finger, die Haptik kommt nur beim Wechsel der Phase.
    private func touched(_ pick: SleepSegment?) -> ScrubPoint? {
        guard let selection else { return nil }
        guard let pick else { return .missing(at: selection, caption: Format.clock(selection)) }
        return ScrubPoint(x: selection, y: level(pick.stage), value: pick.stage.name, caption: "\(Format.time(pick.start)) bis \(Format.time(pick.end))",
                          color: Theme.color(pick.stage), step: pick.start)
    }

    private func edge(_ symbol: String, _ date: Date, _ spoken: String) -> some View {
        HStack(spacing: 4) { Image(systemName: symbol).imageScale(.small); Text.ganz(Format.time(date)).monospacedDigit() }
            .font(.caption).foregroundStyle(Theme.textSoft)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(spoken) \(Format.clock(date))")
    }

    private func chart(_ pick: SleepSegment?) -> some View {
        Chart {
            ForEach(hasStages ? [-0.5, 0.5, 1.5, 2.5] : [-0.5, 0.5], id: \.self) { (line: Double) in
                RuleMark(y: .value("Stufe", line)).foregroundStyle(Theme.nightLine.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(steps) { (step: Step) in
                RuleMark(x: .value("Wechsel", step.time), yStart: .value("Von", step.from), yEnd: .value("Nach", step.to))
                    .foregroundStyle(LinearGradient(colors: [step.high, step.low], startPoint: .top, endPoint: .bottom).opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.2))
            }
            ForEach(segments, id: \.self) { (part: SleepSegment) in
                RectangleMark(xStart: .value("Beginn", part.start), xEnd: .value("Ende", part.end),
                              yStart: .value("Unten", level(part.stage) - 0.33), yEnd: .value("Oben", level(part.stage) + 0.33))
                    .foregroundStyle(Theme.color(part.stage).opacity(pick == nil || pick == part ? 1 : 0.35))
                    .cornerRadius(3)
            }
        }
        .chartYScale(domain: -0.5...(hasStages ? 3.5 : 1.5))
        .chartXScale(domain: session.start...max(session.end, session.start.addingTimeInterval(60)))
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .frame(height: hasStages ? 170 : 90)
        .scrub($selection, at: touched(pick))
        #if DEBUG
        .onAppear { if Pruefansicht.showsScrub { selection = session.start.addingTimeInterval(session.end.timeIntervalSince(session.start) * 0.4) } }
        #endif
        .chartSummary("Schlafverlauf von \(Format.time(session.start)) bis \(Format.clock(session.end)), \(Format.duration(session.asleepMinutes)) geschlafen")
    }
}

/// Dauer und Anteil jeder Phase. Gemessene Nächte zeigen jede, auch mit 0 Minuten.
private struct StageTiles: View {
    let report: SleepReport

    var body: some View {
        let shown = report.shownStages
        if !shown.isEmpty { PairGrid { ForEach(shown, id: \.self) { (stage: SleepStage) in tile(stage) } } }
    }

    private func name(_ stage: SleepStage) -> String {
        switch stage { case .core: "Kern"; case .deep: "Tief"; case .asleep: "Ohne Phase"; default: stage.name }
    }
    private func symbol(_ stage: SleepStage) -> String {
        switch stage { case .awake: "eye.fill"; case .rem: "sparkles"; case .core: "moon.fill"; case .deep: "moon.zzz.fill"; case .asleep, .inBed: "bed.double.fill" }
    }

    private func tile(_ stage: SleepStage) -> some View {
        let minutes = report.stageMinutes[stage] ?? 0, parts = HeuteText.durationParts(minutes)
        let share = Double(report.stageShares[stage] ?? 0) / 100
        // Ein Anteil ist weder gut noch schlecht, darum ohne Zeichen.
        return ValueTile(symbol: symbol(stage), title: name(stage), value: parts.figure, unit: parts.unit, status: Format.percent(share), standing: .unknown,
                         side: .share(share), color: Theme.color(stage))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(stage.name), \(Format.duration(minutes)), \(Format.percent(share)) der Nacht")
    }
}

/// Fehlender oder zusätzlicher Schlaf aus jeweils 7 Tagen als Verlauf über 14 Tage um die Null: darüber grün, darunter dunkelorange.
private struct SleepAccountSection: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Date?

    private struct Night: Identifiable { let day: DayKey, hours: Double; var id: DayKey { day }; var date: Date { day.start().addingTimeInterval(43_200) } }

    var body: some View {
        let days = model.dayValues(14) { $0.sleep.map { $0.accountMinutes / 60 } }
        let nights = days.compactMap { (item: DayValue) -> Night? in item.value.map { Night(day: item.day, hours: $0) } }
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader("Schlafkonto")
            TrendCard(metric: .sleepAccount) {
                if let last = nights.last {
                    TrendCardHead(caption: caption(last), value: TrendMetric.accountText(last.hours * 60), color: TrendMetric.accountColor(last.hours), isHidden: selection != nil)
                    if nights.count > 1 { chart(nights) }
                } else {
                    Text.ganz("In diesen 14 Tagen ist keine Nacht aufgezeichnet.").font(.subheadline).foregroundStyle(Theme.textSoft)
                }
            }
        }
    }

    /// Fehlt die gewählte Nacht, steht die letzte davor mit ihrem Datum da.
    private func caption(_ night: Night) -> String {
        let minutes = (night.hours * 60).rounded(), word = minutes < 0 ? "Defizit" : minutes > 0 ? "Plus" : "Ausgeglichen"
        return night.day == model.selectedDay ? word : "\(word), \(HeuteText.shortDay(night.date))"
    }

    private func bounds(_ nights: [Night]) -> ClosedRange<Double> {
        let low = min(0, nights.map(\.hours).min() ?? 0), high = max(0, nights.map(\.hours).max() ?? 0)
        let room = max((high - low) * 0.12, 0.25)
        return (low - room)...(high + room)
    }

    /// Der Farbwechsel liegt genau auf der Null.
    private func gradient(_ bounds: ClosedRange<Double>, opacity: Double = 1) -> LinearGradient {
        let zero = -bounds.lowerBound / (bounds.upperBound - bounds.lowerBound)
        let minus = TrendMetric.accountColor(-1).opacity(opacity), plus = TrendMetric.accountColor(1).opacity(opacity)
        return LinearGradient(stops: [.init(color: minus, location: 0), .init(color: minus, location: zero), .init(color: plus, location: zero), .init(color: plus, location: 1)],
                              startPoint: .bottom, endPoint: .top)
    }

    private func touched(_ nights: [Night]) -> ScrubPoint? {
        guard let selection else { return nil }
        let day = min(DayKey(selection), model.selectedDay), noon = day.start().addingTimeInterval(43_200), caption = HeuteText.shortDay(noon)
        guard let night = nights.first(where: { $0.day == day }) else { return .missing(at: noon, caption: caption, value: "Keine Daten") }
        return ScrubPoint(x: night.date, y: night.hours, value: TrendMetric.accountText(night.hours * 60), caption: caption, color: TrendMetric.accountColor(night.hours))
    }

    private func chart(_ nights: [Night]) -> some View {
        let bounds = self.bounds(nights), metric = TrendMetric.sleepAccount, scale = metric.axisScale(bounds, maximum: 4)
        return Chart {
            ForEach(nights) { (night: Night) in
                AreaMark(x: .value("Nacht", night.date), yStart: .value("Null", 0.0), yEnd: .value("Stunden", night.hours))
                    .foregroundStyle(gradient(bounds, opacity: 0.28)).alignsMarkStylesWithPlotArea()
            }
            RuleMark(y: .value("Null", 0.0)).foregroundStyle(Theme.textSoft).lineStyle(StrokeStyle(lineWidth: 1.2))
            ForEach(nights) { (night: Night) in
                LineMark(x: .value("Nacht", night.date), y: .value("Stunden", night.hours))
                    .foregroundStyle(gradient(bounds)).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).alignsMarkStylesWithPlotArea()
            }
            if selection == nil, let last = nights.last {
                PointMark(x: .value("Nacht", last.date), y: .value("Stunden", last.hours))
                    .symbol { Circle().fill(TrendMetric.accountColor(last.hours)).overlay { Circle().strokeBorder(Theme.text, lineWidth: 2) }.frame(width: 13, height: 13) }
            }
        }
        .chartYScale(domain: bounds)
        .dayAxis(model.selectedDay.adding(-13).start()...model.selectedDay.adding(1).start(), every: 4)
        .valueAxis(scale.values) { metric.axisText($0, scale) }
        .frame(height: 200)
        .scrub($selection, at: touched(nights))
        #if DEBUG
        .onAppear { if Pruefansicht.showsScrub { selection = nights[nights.count / 2].date } }
        #endif
        .chartSummary("Schlafkonto der letzten 14 Tage, zuletzt \(TrendMetric.accountText((nights.last?.hours ?? 0) * 60))")
    }
}
