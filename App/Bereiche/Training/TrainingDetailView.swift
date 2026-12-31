import LichtstandKit
import LichtstandUI
import SwiftUI

/// Alles zu einem Training. Wird in einen vorhandenen NavigationStack geschoben.
struct TrainingDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let original: Workout
    /// Über dem Abschluss oder in den Einstellungen geöffnet. Der Abschluss bietet die Routine selbst an, und ein neues Training ginge hinter dem Blatt auf.
    private let isAfterTraining: Bool
    @State private var maximum: Double?
    @State private var sheet: Blatt?
    @State private var asksDelete = false
    /// Bleibt stehen, bis die Rückfrage zu ist: Nach dem Löschen gäbe es sonst einen anderen Titel zu sehen.
    @State private var removal = TrainingRemoval.training
    @State private var showsAll = false
    @State private var showsShare = false

    private enum Blatt: Identifiable {
        case edit, effort, photos, routine(Routine)
        var id: String { switch self { case .edit: "bearbeiten"; case .photos: "aufnahmen"; case .effort: "anstrengung"; case .routine: "routine" } }
    }

    init(workout: Workout, isAfterTraining: Bool = false) { original = workout; self.isAfterTraining = isAfterTraining }

    private var workout: Workout { model.currentWorkout(original) }

    var body: some View {
        let workout = self.workout, session = model.strengthSession(for: workout)
        return TrainingSeite {
            VStack(alignment: .leading, spacing: 11) {
                head(workout).padding(.top, Theme.Space.s).padding(.bottom, 7)
                if let session { Fotostreifen(session: session) }
                TrainingKacheln {
                    TrainingLast(load: model.output.workoutLoads[workout.id])
                    Button { sheet = .effort } label: { TrainingEmpfinden(effort: effort(workout, session)) }.buttonStyle(.card)
                }
                values(workout, session)
                if let session { strength(session) }
                if let maximum { TrainingPuls(workout: workout, maximum: maximum) }
            }
        }
        .pageBackground()
        .navigationBarTitleDisplayMode(.inline)
        .modifier(TitelNachDemRollen(title: workout.title ?? workout.kind.name, detail: PlanWorte.longDay(DayKey(workout.start))))
        .toolbar {
            if session?.end != nil { ToolbarItem(placement: .primaryAction) { Button("Teilen", systemImage: "square.and.arrow.up") { Haptic.tap.play(); showsShare = true } } }
            if hasMenu(workout, session) { ToolbarItem(placement: .primaryAction) { menu(workout, session) } }
        }
        .sheet(isPresented: $showsShare) { if let session { TeilenSeite(session: session) } }
        .sheet(item: $sheet) { sheet in content(sheet, workout, session) }
        .rueckfrage(removal == .sets ? "Sätze löschen?" : "Training löschen?", isPresented: $asksDelete) {
            Button(removal == .sets ? "Sätze löschen" : "Training löschen", role: .destructive) { Haptic.tap.play(); delete(workout, session) }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksDelete = false }
        } message: { Text(question(session)) }
        .onAppear { maximum = HeartZones.maxHeartRate(profile: model.data.profile, peaks: model.pulsePeaks, on: workout.start) }
    }

    private func question(_ session: StrengthSession?) -> String {
        guard let session else { return removal.question(for: nil, photos: 0, shared: 0) }
        return removal.question(for: session, photos: Trainingsfotos.shared.photos(of: session.id).count, shared: Trainingsfotos.shared.shared(of: session.id).count)
    }

    private func effort(_ workout: Workout, _ session: StrengthSession?) -> Double? { workout.effort ?? session?.effort }

    // MARK: Kopf und Werte

    private func head(_ workout: Workout) -> some View {
        let time = "\(Format.time(workout.start)) bis \(Format.clock(workout.end))"
        return ZeichenReihe(alignment: .center, spacing: 14) { PlanKreis(kind: workout.kind, look: .done, size: 52) } content: {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(workout.title ?? workout.kind.name).massSchrift(25, .semibold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz(TrainingText.joined([AuswertungText.day(workout.start), time])).massSchrift(14).foregroundStyle(Theme.Fitness.mid)
                if workout.isManual { Text.ganz("Von dir eingetragen").massSchrift(13).foregroundStyle(Theme.Fitness.soft) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 2)
    }

    private func values(_ workout: Workout, _ session: StrengthSession?) -> some View {
        var list: [KraftWerte.Wert] = session.flatMap { $0.blocks.isEmpty ? nil : model.values(of: $0) } ?? own(workout)
        if let drop = workout.heartRateRecovery { list.append(KraftWerte.Wert(name: "Pulserholung", text: "−\(Format.number(drop)) in 1 min")) }
        return KraftWerte(values: list)
    }

    /// Ohne eingetragene Sätze steht nur da, was es gibt.
    private func own(_ workout: Workout) -> [KraftWerte.Wert] {
        let minutes = model.activeMinutes(of: workout)
        var list = [KraftWerte.Wert(name: "Gesamtdauer", text: minutes < 1 ? TrainingText.length(minutes * 60) : AuswertungText.duration(minutes))]
        if let km = workout.trainingKilometers {
            list.append(KraftWerte.Wert(name: "Strecke", text: "\(AuswertungText.kilometers(km)) km"))
            if let pace = Pace(workout.kind, kilometers: km, minutes: minutes) { list.append(KraftWerte.Wert(name: "Tempo", text: "\(pace.trainingValue) \(pace.shortUnit)")) }
        }
        if let kcal = workout.energyKcal { list.append(KraftWerte.Wert(name: "Aktive Energie", text: "\(Format.number(kcal)) kcal")) }
        return list
    }

    // MARK: Kraft

    @ViewBuilder private func strength(_ session: StrengthSession) -> some View {
        if let reflection = session.reflection, !reflection.isEmpty { note("Rückblick", reflection, symbol: "star") }
        if !session.note.isEmpty { note("Notiz", session.note, symbol: "doc.text") }
        let records = model.recordSets(of: session), blocks = showsAll ? session.blocks : Array(session.blocks.prefix(1)), rest = session.blocks.dropFirst(blocks.count)
        ForEach(blocks) { block in
            NavigationLink { UebungDetailView(exerciseID: block.exerciseID) } label: {
                KraftSatzkarte(name: model.exerciseName(block.exerciseID), equipment: model.exercise(block.exerciseID)?.equipment, sets: block.sets, records: records, note: block.note)
            }
            .buttonStyle(.card)
        }
        if !rest.isEmpty { more(rest.map { model.exerciseName($0.exerciseID) }) }
        TrainingMuskelkarte(sets: MuscleStatus.sets(of: session) { model.exercise($0) })
    }

    private func note(_ title: String, _ text: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Fitness.tint).frame(width: 18).accessibilityHidden(true)
                Text.ganz(title).massSchrift(15, .semibold).foregroundStyle(Theme.text)
            }
            Text.ganz(text).massSchrift(15).foregroundStyle(Theme.Fitness.bright).fixedSize(horizontal: false, vertical: true)
        }
        .fitnessCard().accessibilityElement(children: .combine)
    }

    private func more(_ names: [String]) -> some View {
        Button { showsAll = true } label: {
            HStack(spacing: Theme.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz("\(names.count) weitere \(names.count == 1 ? "Übung" : "Übungen")").massSchrift(15, .semibold).foregroundStyle(Theme.text)
                    Text.ganz(names.joined(separator: ", ")).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                FitnessPfeil()
            }
            .frame(minHeight: 44).fitnessKarte(vertical: Theme.Space.s).accessibilityElement(children: .combine)
        }
        .buttonStyle(.card)
    }

    // MARK: Menü

    private func hasMenu(_ workout: Workout, _ session: StrengthSession?) -> Bool { session != nil || model.rights(for: workout) != .none }

    private func menu(_ workout: Workout, _ session: StrengthSession?) -> some View {
        let rights = model.rights(for: workout), copy = session.flatMap { Routine(from: $0) }
        return Menu {
            // Ohne Sätze gibt es an einem fremden Eintrag nur die Anstrengung zu ändern, und die hat ihre Kachel.
            if rights == .full || (rights == .content && session?.blocks.isEmpty == false) { Button("Bearbeiten", systemImage: "pencil") { Haptic.tap.play(); sheet = .edit } }
            if session != nil { Button("Fotos hinzufügen", systemImage: "camera") { Haptic.tap.play(); sheet = .photos } }
            if !isAfterTraining, let session, let copy {
                Button("Nochmal trainieren", systemImage: "play.fill") { Haptic.tap.play(); repeatTraining(session, copy) }
                Button("Als Routine sichern", systemImage: "square.on.square") { Haptic.tap.play(); sheet = .routine(copy) }
            }
            // Den Eintrag einer anderen App kann Lichtstand in Apple Health nicht löschen, die eigenen Sätze dazu schon. Den der Uhr löscht sie selbst.
            if let kind = rights.removal(of: workout, session: session) {
                Section { Button(kind == .sets ? "Sätze löschen" : "Training löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); removal = kind; asksDelete = true } }
            }
        } label: { Image(systemName: "ellipsis") }
            .accessibilityLabel("Optionen für das Training")
    }

    /// Mit der Routine von damals, falls es sie noch gibt, sonst mit denselben Übungen. Läuft schon ein Training, geht das auf.
    private func repeatTraining(_ session: StrengthSession, _ copy: Routine) {
        let routine = model.data.routines.first { $0.id == session.routineID }
        TrainingAblauf.shared.start(TrainingStart(title: routine?.name ?? session.title, routineID: routine?.id, blocks: copy.blocks), model: model)
    }

    /// Die Kennung kommt vom Krafttraining: Am Eintrag einer anderen App steht keine.
    private func delete(_ workout: Workout, _ session: StrengthSession?) {
        if workout.isManual { model.deleteManualWorkout(workout.id) } else if let session { model.deleteSession(session.id, removal) }
        // Ohne seine Sätze ist das Training noch da, und die Seite auch.
        if removal == .training { Task { await Rueckfragen.closed(); dismiss() } }
    }

    @ViewBuilder private func content(_ sheet: Blatt, _ workout: Workout, _ session: StrengthSession?) -> some View {
        switch sheet {
        case .edit: TrainingBearbeiten(workout: workout, session: session)
        case .effort: AnstrengungBlatt(value: effort(workout, session), isStrength: workout.kind.isStrength) { model.setTrainingEffort($0, for: workout) }
        case .photos:
            if let session { TrainingsfotosSeite(training: session.id) }
        case .routine(let routine):
            RoutineEditor(routine: routine).onDisappear {
                // Gehört das Training schon zu einer, bleibt es dabei.
                if let session, !model.data.routines.contains(where: { $0.id == session.routineID }) { _ = model.link(session.id, to: routine.id) }
            }
        }
    }
}

extension Workout {
    var trainingKilometers: Double? { distanceMeters.flatMap { $0 > 0 ? $0 / 1000 : nil } }
}

// MARK: Karten

/// Zeichen links, daneben Name und Wert.
private struct TrainingKurzkarte<Sign: View>: View {
    let name: String, value: String, size: CGFloat
    @ViewBuilder let sign: () -> Sign
    var body: some View {
        HStack(spacing: 11) {
            sign().frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text.ganz(name, isNarrow: true).massSchrift(13).foregroundStyle(Theme.Fitness.soft)
                Text.ganz(value, isNarrow: true).massSchrift(size, .semibold).foregroundStyle(Theme.text)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxHeight: .infinity).fitnessKarte(horizontal: 14, vertical: 12)
    }
}

/// Belastung nur dieses Trainings auf der Skala des Tages.
private struct TrainingLast: View {
    let load: Double?
    var body: some View {
        TrainingKurzkarte(name: "Belastung", value: load.map { Format.number($0) } ?? "–", size: 19) {
            ZStack {
                Circle().stroke(Theme.Fitness.chip, lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(min(max((load ?? 0) / 100, 0), 1))).stroke(Theme.Fitness.load, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                    .opacity(load == nil ? 0 : 1)
            }
            .padding(2.5)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Belastung").accessibilityValue(load.map { "\(Format.number($0)) von 100" } ?? "Keine Angabe")
    }
}

/// Wie anstrengend es war, zum Ändern antippen.
private struct TrainingEmpfinden: View {
    let effort: Double?
    var body: some View {
        TrainingKurzkarte(name: "Anstrengung", value: effort.map { TrainingEffort.word($0) } ?? "Angeben", size: 16) {
            Text(effort.map { "\(TrainingEffort.index($0) + 1)" } ?? "–").lineLimit(1).fixedSize().font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.Fitness.loadText)
                .frame(width: 40, height: 40).background(Theme.Fitness.tint.opacity(0.15), in: .circle)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Anstrengung").accessibilityHint("Zum Ändern tippen")
        .accessibilityValue(effort.map { "\(TrainingEffort.index($0) + 1) von 10, \(TrainingEffort.word($0))" } ?? "Keine Angabe")
    }
}

/// Welche Muskeln dieses Training traf, mit den Sätzen je Gruppe.
private struct TrainingMuskelkarte: View {
    let sets: [MuscleStatus.Sets]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !sets.isEmpty {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.m)) : AnyLayout(HStackLayout(spacing: 12))
            VStack(alignment: .leading, spacing: 6) {
                Text.ganz("Muskeln").massSchrift(15, .semibold).foregroundStyle(Theme.text).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
                layout {
                    AuswertungKoerper(name: "Trainierte Muskeln", size: CGSize(width: 79, height: 172), spacing: 8, color: { color($0) }, spoken: { group in entry(group).map { count($0) } }).frame(width: 166)
                    VStack(spacing: 10) { ForEach(sets) { entry in row(entry) } }.frame(maxWidth: .infinity)
                }
            }
            .fitnessKarte(horizontal: 12, vertical: 14)
        }
    }

    private func entry(_ group: MuscleGroup) -> MuscleStatus.Sets? { sets.first { $0.group == group } }
    private func color(_ group: MuscleGroup) -> Color? { entry(group).map { color($0) } }
    private func color(_ entry: MuscleStatus.Sets) -> Color { entry.share >= 1 ? Theme.Fitness.load : Theme.Fitness.lessSets }
    private func count(_ entry: MuscleStatus.Sets) -> String { TrainingText.count(entry.count, "Satz", "Sätze") }

    private func row(_ entry: MuscleStatus.Sets) -> some View {
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text.ganz(entry.group.name, isNarrow: true).massSchrift(15, .semibold).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                Text.ganz(count(entry)).massSchrift(15).foregroundStyle(Theme.Fitness.mid)
            }
            .fixedSize(horizontal: false, vertical: true)
            LevelBar(value: entry.share, color: color(entry), height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}
