import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alles zu einem Training. Wird in einen vorhandenen NavigationStack geschoben.
struct TrainingDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: Workout
    @State private var effort: Double?
    @State private var maximum: Double?
    @State private var asksDelete = false
    @State private var showsShare = false

    init(workout: Workout) { original = workout; _effort = State(initialValue: workout.effort) }

    private var workout: Workout { model.currentWorkout(original) }

    var body: some View {
        let workout = self.workout, session = model.strengthSession(for: workout)
        return TrainingSeite {
            TrainingKopf(workout: workout, minutes: workout.activeMinutes(in: session))
            if let session { Fotostreifen(session: session) }
            TrainingKennzahlen(workout: workout, volume: session?.volumeKg)
            if let maximum { TrainingPuls(workout: workout, maximum: maximum) }
            TrainingAbschnitt("Anstrengung") { TrainingAnstrengung(value: effortBinding).glassCard() }
            if let session { strength(session) }
        }
        .trainingScreen(workout.kind.trainingColor)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if session?.end != nil { ToolbarItem(placement: .primaryAction) { Button("Teilen", systemImage: "square.and.arrow.up") { Haptic.tap.play(); showsShare = true } } }
            if canDelete(workout) { ToolbarItem(placement: .primaryAction) { menu(workout) } }
        }
        .sheet(isPresented: $showsShare) { if let session { TeilenSeite(session: session) } }
        .onAppear {
            effort = workout.effort ?? session?.effort
            maximum = HeartZones.maxHeartRate(profile: model.data.profile, peaks: model.pulsePeaks, on: workout.start)
        }
    }

    private var effortBinding: Binding<Double?> {
        Binding(get: { effort }, set: { new in
            effort = new
            if let new { model.setTrainingEffort(new, for: workout) }
        })
    }

    private func strength(_ session: StrengthSession) -> some View {
        TrainingAbschnitt("Sätze") {
            ForEach(session.blocks) { block in
                NavigationLink { UebungDetailView(exerciseID: block.exerciseID) } label: { blockCard(block) }.buttonStyle(.card)
            }
            if session.blocks.isEmpty { Text.ganz("Zu dieser Einheit sind keine Sätze gespeichert.").font(.subheadline).foregroundStyle(Theme.textSoft) }
            if let reflection = session.reflection, !reflection.isEmpty { noteCard("Rückblick", reflection) }
            if !session.note.isEmpty { noteCard("Notiz", session.note) }
        }
    }
    private func noteCard(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title).lineLimit(1).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSoft)
            Text.ganz(text).font(.subheadline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).glassCard().accessibilityElement(children: .combine)
    }

    private func blockCard(_ block: ExerciseBlock) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack { Text.ganz(model.exerciseName(block.exerciseID)).font(.headline).foregroundStyle(Theme.text).multilineTextAlignment(.leading); Spacer(); TrainingPfeil() }
            VStack(spacing: Theme.Space.s) {
                ForEach(block.sets) { set in
                    HStack {
                        Text.ganz(set.kind.trainingName).foregroundStyle(Theme.textSoft)
                        Spacer()
                        Text.ganz(TrainingText.result(set)).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.text)
                    }
                    .font(.subheadline).accessibilityElement(children: .combine)
                }
            }
            if !block.note.isEmpty { Text.ganz(block.note).font(.footnote).foregroundStyle(Theme.textFaint).multilineTextAlignment(.leading) }
        }
        .glassCard()
    }

    /// Löschbar ist nur, was in Lichtstand entstanden ist und nicht aus Apple Health kommt.
    private func canDelete(_ workout: Workout) -> Bool { workout.isManual || workout.id == workout.strengthSessionID }

    private func hasPhotos(_ workout: Workout) -> Bool {
        model.strengthSession(for: workout).map { !Trainingsfotos.shared.all(of: $0.id).isEmpty } ?? false
    }

    private func menu(_ workout: Workout) -> some View {
        Menu {
            Button("Training löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); asksDelete = true }
        } label: { Image(systemName: "ellipsis") }
        .accessibilityLabel("Optionen für das Training")
        .confirmationDialog("Training löschen?", isPresented: $asksDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                Haptic.tap.play()
                if workout.isManual { model.deleteManualWorkout(workout.id) } else { model.deleteSession(workout.id) }
                dismiss()
            }
        } message: { Text(hasPhotos(workout) ? "Die Fotos verschwinden mit. Deine Belastung wird danach neu berechnet." : "Deine Belastung wird danach neu berechnet.") }
    }
}

extension Workout {
    var trainingKilometers: Double? { distanceMeters.flatMap { $0 > 0 ? $0 / 1000 : nil } }
}

/// Kopf in der Mitte: Zeichen im gestrichelten Ring, Sportart, Titel, Dauer und Strecke, Zeitpunkt.
private struct TrainingKopf: View {
    let workout: Workout, minutes: Double

    private var facts: String {
        var parts = [Format.duration(minutes)]
        if let km = workout.trainingKilometers { parts.append("\(Format.number(km, digits: 1)) km") }
        return TrainingText.joined(parts)
    }

    var body: some View {
        let color = workout.kind.trainingColor, hasTitle = workout.title != nil
        return VStack(spacing: Theme.Space.m) {
            ActivityDot(.planned(symbol: workout.kind.trainingSymbol, color: color), size: 72).background(color.opacity(0.14), in: .circle)
            VStack(spacing: 4) {
                Text.ganz(hasTitle ? workout.kind.name : workout.isManual ? "Von dir eingetragen" : "Aufgezeichnet").font(.subheadline.weight(.semibold)).foregroundStyle(color)
                PageTitle(workout.title ?? workout.kind.name, alignment: .center)
                Text.ganz(facts).font(.subheadline.weight(.medium).monospacedDigit()).foregroundStyle(Theme.textSoft)
            }
            Label(ganz: "\(TrainingText.longDate(workout.start)), \(Format.time(workout.start)) bis \(Format.time(workout.end))", systemImage: "calendar").labelStyle(ZeichenUeberText())
                .font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                .padding(.horizontal, 14).padding(.vertical, Theme.Space.s).background(Theme.card, in: .capsule)
            if hasTitle, workout.isManual { Text.ganz("Von dir eingetragen").font(.footnote).foregroundStyle(Theme.textFaint) }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TrainingKennzahlen: View {
    let workout: Workout, volume: Double?

    private struct Tile: Identifiable {
        let symbol: String, label: String, value: String, unit: String?
        var id: String { label }
    }

    /// Dauer und Strecke stehen schon im Kopf.
    private var tiles: [Tile] {
        var list: [Tile] = []
        if let pace { list.append(Tile(symbol: "speedometer", label: "Tempo", value: pace.value, unit: pace.unit)) }
        if let volume, volume > 0 { list.append(Tile(symbol: "scalemass.fill", label: "Volumen", value: Format.number(volume), unit: "kg")) }
        if let kcal = workout.energyKcal { list.append(Tile(symbol: "flame.fill", label: "Aktive Energie", value: Format.number(kcal), unit: "kcal")) }
        if let average = workout.averageHeartRate { list.append(Tile(symbol: "heart.fill", label: "Puls im Mittel", value: Format.number(average), unit: "S/min")) }
        if let highest = workout.maxHeartRate { list.append(Tile(symbol: "arrow.up.heart.fill", label: "Höchster Puls", value: Format.number(highest), unit: "S/min")) }
        if let drop = workout.heartRateRecovery { list.append(Tile(symbol: "arrow.down.heart.fill", label: "Pulserholung", value: "−\(Format.number(drop))", unit: "in 1 Min.")) }
        return list
    }

    var body: some View {
        if !tiles.isEmpty {
            TrainingKacheln { ForEach(tiles) { tile in ValueTile(symbol: tile.symbol, title: tile.label, value: tile.value, unit: tile.unit) } }
        }
    }

    /// Tempo in der Einheit, die für die Sportart üblich ist.
    private var pace: (value: String, unit: String)? {
        guard let km = workout.trainingKilometers, workout.minutes > 0 else { return nil }
        func clock(_ minutes: Double) -> String { TrainingText.clock(Int((minutes * 60).rounded())) }
        switch workout.kind {
        case .running, .walking, .hiking: return (clock(workout.minutes / km), "/km")
        case .swimming: return (clock(workout.minutes / (km * 10)), "/100 m")
        case .rowing: return (clock(workout.minutes / (km * 2)), "/500 m")
        case .cycling: return (Format.number(km / (workout.minutes / 60), digits: 1), "km/h")
        default: return nil
        }
    }
}

/// Pulsverlauf in den Farben der Zonen und Minuten je Zone.
private struct TrainingPuls: View {
    let workout: Workout, maximum: Double

    var body: some View {
        TrainingAbschnitt("Puls") {
            if workout.heartRate.count > 1 { TrainingPulsDiagramm(workout: workout, samples: samples, maximum: maximum).padding(.top, ScrubPoint.labelRoom - Theme.Space.l).glassCard(); zones.glassCard() } else {
                EmptyNote(symbol: "heart.slash", title: "Kein Pulsverlauf", text: workout.recordedAverageHeartRate == nil
                    ? "Für dieses Training gibt es keine Pulsmessung. Deine Anstrengung unten ersetzt sie in der Belastung."
                    : "Der genaue Verlauf wird nur für die letzten 60 Tage geladen. Bei älteren Trainings rechnet Lichtstand mit dem Durchschnittspuls.")
            }
        }
    }

    /// Höchstens rund 360 Punkte, bei mehr Messungen jeweils gemittelt.
    private var samples: [Sample] {
        let all = workout.heartRate, size = max(1, all.count / 180)
        return stride(from: 0, to: all.count, by: size).map { i in
            let part = all[i..<min(i + size, all.count)]
            return Sample(part[part.startIndex].date, part.map(\.value).reduce(0, +) / Double(part.count))
        }
    }

    /// Pulsbereich einer Zone in ganzen Schlägen, z. B. „114 bis 132“.
    private func range(_ zone: Int) -> String {
        func start(_ zone: Int) -> Int { Int(HeartZones.lowerBound(zone: zone, maximum: maximum).rounded(.up)) }
        return zone == 5 ? "ab \(start(5))" : "\(start(zone)) bis \(start(zone + 1) - 1)"
    }

    private var zones: some View {
        let minutes = HeartZones.minutes(in: workout, maximum: maximum), longest = max(minutes.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 14) {
            Text.ganz("Zeit in den Zonen").font(.headline).foregroundStyle(Theme.text)
            ForEach((0..<5).reversed(), id: \.self) { zone in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text.ganz(TrainingText.zone(zone + 1)).foregroundStyle(Theme.text)
                            Text.ganz("\(range(zone + 1)) S/min").font(.footnote).foregroundStyle(Theme.textFaint)
                        }
                        Spacer()
                        Text.ganz(Format.duration(minutes[zone])).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.text)
                    }
                    .font(.subheadline)
                    LevelBar(value: minutes[zone] / longest, color: Theme.zone(zone), height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Eigene Ansicht, damit beim Streichen nur das Diagramm neu gezeichnet wird und nicht die Zonen darunter.
private struct TrainingPulsDiagramm: View {
    let workout: Workout, samples: [Sample], maximum: Double
    @State private var selection: Date?
    private struct Band: Identifiable { let id: Int, low: Double, high: Double }

    private func bands(_ low: Double, _ high: Double) -> [Band] {
        (0..<5).compactMap { zone -> Band? in
            let from = max(low, HeartZones.lowerBound(zone: zone + 1, maximum: maximum)), to = min(high, zone == 4 ? .infinity : HeartZones.lowerBound(zone: zone + 2, maximum: maximum))
            return to > from ? Band(id: zone, low: from, high: to) : nil
        }
    }

    /// Senkrechter Verlauf über die Werteachse: Jede Höhe der Linie trägt die Farbe ihrer Zone.
    private func zoneGradient(_ bands: [Band], _ low: Double, _ high: Double) -> LinearGradient {
        var stops: [Gradient.Stop] = []
        if let first = bands.first, first.low > low {
            stops = [.init(color: Theme.textSoft, location: 0), .init(color: Theme.textSoft, location: (first.low - low) / (high - low))]
        }
        for band in bands {
            let color = Theme.zone(band.id)
            stops.append(.init(color: color, location: (band.low - low) / (high - low)))
            stops.append(.init(color: color, location: (band.high - low) / (high - low)))
        }
        if stops.isEmpty { stops = [.init(color: Theme.textSoft, location: 0), .init(color: Theme.textSoft, location: 1)] }
        return LinearGradient(stops: stops, startPoint: .bottom, endPoint: .top)
    }

    private var point: ScrubPoint? {
        guard let near = samples.nearest(to: selection) else { return nil }
        let zone = (0..<5).last { near.value >= HeartZones.lowerBound(zone: $0 + 1, maximum: maximum) }
        return ScrubPoint(x: near.date, y: near.value, value: "\(Format.number(near.value)) S/min", caption: Format.clock(near.date), color: zone.map { Theme.zone($0) } ?? Theme.textSoft)
    }

    var body: some View {
        let low = max(30, (samples.map(\.value).min() ?? 60) - 8), high = (samples.map(\.value).max() ?? 180) + 8
        let bands = self.bands(low, high), gradient = zoneGradient(bands, low, high)
        return Chart {
            ForEach(bands) { band in
                RectangleMark(xStart: .value("Beginn", workout.start), xEnd: .value("Ende", workout.end), yStart: .value("Von", band.low), yEnd: .value("Bis", band.high))
                    .foregroundStyle(Theme.zone(band.id).opacity(0.07))
            }
            ForEach(samples, id: \.date) { sample in
                LineMark(x: .value("Zeit", sample.date), y: .value("Puls", sample.value))
                    .foregroundStyle(gradient).lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            .alignsMarkStylesWithPlotArea()
        }
        .chartYScale(domain: low...high)
        .clockAxis(workout.start...max(workout.end, workout.start.addingTimeInterval(60)))
        .trainingValueAxis()
        .frame(height: 200)
        .scrub($selection, at: point, asPicture: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pulsverlauf")
        .accessibilityValue("Im Mittel \(Int(workout.averageHeartRate ?? 0)), höchstens \(Int(workout.maxHeartRate ?? 0)) Schläge pro Minute")
    }
}
