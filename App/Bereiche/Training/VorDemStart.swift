import LichtstandKit
import LichtstandUI
import SwiftUI

/// Womit das Krafttraining läuft. Die Uhr steht nur zur Wahl, wenn eine gekoppelt ist und Lichtstand darauf installiert ist.
enum KraftGeraet: CaseIterable {
    case both, phone, watch
    var title: String { switch self { case .both: "iPhone und Apple Watch"; case .phone: "Nur iPhone"; case .watch: "Nur Apple Watch" } }
    var detail: String { switch self { case .both: "Mit Puls"; case .phone: "Ohne Puls, sonst alles gleich"; case .watch: "iPhone bleibt in der Tasche" } }
    var symbol: String { switch self { case .both, .phone: "iphone"; case .watch: "applewatch" } }

    @MainActor static var available: [KraftGeraet] { PhoneLink.shared.watch == .ok ? [.both, .phone, .watch] : [.phone] }
    @MainActor static var standard: KraftGeraet { available[0] }
}

/// Eine Einheit des Plans, bevor sie beginnt: was dran ist, an welchem Tag und womit.
struct VorDemStart: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow: TrainingAblauf?
    @Environment(\.dismiss) private var dismiss
    let planID: UUID, unitID: UUID
    /// Leer, solange niemand gewählt hat.
    @State private var device: KraftGeraet?
    @State private var sheet: Blatt?

    private enum Blatt: String, Identifiable { case day, routine, edit, settings; var id: String { rawValue } }

    var body: some View {
        if let plan = model.data.plans.first(where: { $0.id == planID }), let item = model.planProgress(plan).units.first(where: { $0.id == unitID }) { page(plan, item) } else {
            Theme.page.ignoresSafeArea().onAppear { dismiss() }
        }
    }

    private func routine(_ unit: PlannedWorkout) -> Routine? { model.data.routines.first { $0.id == unit.routineID } }

    private func page(_ plan: TrainingPlan, _ item: PlanProgress.Unit) -> some View {
        let unit = item.unit, routine = self.routine(unit), days = plan.movableDays(for: unit.id, on: model.day)
        return ScrollView {
            VStack(spacing: 0) {
                head(plan, item, routine, canMove: days != nil)
                if unit.kind.isStrength {
                    if let routine { RoutineVorschau(routine: routine) { sheet = .edit } } else if item.state != .done { noRoutine }
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .unterLeisteAusblenden()
        .untenFest(ground: Theme.Plan.unitGround) { bar(plan, item) }
        .planGrund(Theme.Plan.unit, to: Theme.Plan.unitGround, reach: 0.26)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Hat ein Training die Einheit erledigt, gibt es hier nichts zu ändern: Der Haken geht mit dem Training.
            if item.state != .done || unit.isDone { ToolbarItem(placement: .topBarTrailing) { menu(plan, item, routine, canMove: days != nil) } }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .day: if let days { PlanTagBlatt(plan: plan, unit: unit, day: item.day, range: days) }
            case .routine: PlanRoutineBlatt(plan: plan, unit: unit)
            case .edit: if let routine { RoutineEditor(routine: routine) }
            case .settings: KraftEinstellungen()
            }
        }
    }

    // MARK: Kopf

    private func head(_ plan: TrainingPlan, _ item: PlanProgress.Unit, _ routine: Routine?, canMove: Bool) -> some View {
        let unit = item.unit, date = PlanText.date(item.day, hasYear: true)
        return VStack(spacing: 0) {
            PlanKreis(kind: unit.kind, look: item.state == .done ? .done : item.state == .skipped ? .skipped : .open, size: 46)
            VStack(spacing: 5) {
                Text.ganz(unit.kind.name).font(.headline).foregroundStyle(unit.kind.planColor)
                Text.ganz(unit.title).planSchrift(25).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                // Der Name darf umbrechen, `joined` hielte seine Wörter zusammen.
                Text.ganz("\(TrainingText.joined(routine.map(PlanWorte.amount) ?? [PlanText.time(Double(unit.targetMinutes))])) · \(plan.name)").font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                state(item)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 10).padding(.bottom, Theme.Space.l)
            if canMove {
                Button { sheet = .day } label: {
                    HStack(spacing: 6) {
                        Text.ganz(date).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                        FitnessPfeil()
                    }
                    .padding(.horizontal, 17).tapArea().background(Theme.Fitness.second, in: .capsule).overlay { Capsule().strokeBorder(Theme.Fitness.buttonRim, lineWidth: 1) }.contentShape(.capsule)
                }
                .buttonStyle(.tap).accessibilityLabel(date).accessibilityHint("Tag verschieben")
            } else { Text.ganz(date).font(.callout.weight(.semibold)).foregroundStyle(Theme.Fitness.mid) }
        }
        .frame(maxWidth: .infinity).padding(.bottom, Theme.Space.xl)
    }

    @ViewBuilder private func state(_ item: PlanProgress.Unit) -> some View {
        if item.state == .done {
            HStack(spacing: 5) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).accessibilityHidden(true)
                Text.ganz("Abgeschlossen").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.Fitness.doneText)
        } else if item.state == .skipped { Text.ganz("Ausgelassen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.soft) }
    }

    // MARK: Übungen

    private var noRoutine: some View {
        Button { sheet = .routine } label: { PlanKnopftext(title: "Routine wählen", symbol: "plus") }.buttonStyle(.fitness(.second)).disabled(model.data.routines.isEmpty)
    }

    // MARK: Unten

    @ViewBuilder private func bar(_ plan: TrainingPlan, _ item: PlanProgress.Unit) -> some View {
        let unit = item.unit, isPast = item.day < model.day
        // Ausdauer an einem späteren Tag lässt sich noch nicht eintragen. Ohne Knopf gibt es unten auch keine Leiste.
        if let flow, item.state != .done, isPast || item.state == .skipped || unit.kind.isStrength || item.day == model.day {
            VStack(spacing: 9) {
                if isPast {
                    TrainingHauptknopf("Nachtragen", symbol: "plus") {
                        flow.entry = TrainingEintragVorgabe(kind: unit.kind, day: item.day, minutes: unit.targetMinutes, title: unit.title, planID: plan.id, unitID: unit.id)
                    }
                } else if item.state == .skipped {
                    TrainingHauptknopf("Doch machen") { model.changeUnit(unit.id, in: plan) { $0.isSkipped = nil } }.disabled(model.isWaiting(plan))
                } else if unit.kind.isStrength {
                    GeraetWahl(device: $device)
                    TrainingHauptknopf("Starten", symbol: "play.fill") { flow.start(unit, plan: plan, day: item.day, device: device, model: model) }
                } else {
                    TrainingHauptknopf("Eintragen", symbol: "plus") { flow.start(unit, plan: plan, day: item.day, model: model) }
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
        }
    }

    // MARK: Menü

    private func menu(_ plan: TrainingPlan, _ item: PlanProgress.Unit, _ routine: Routine?, canMove: Bool) -> some View {
        let unit = item.unit, isLocked = model.isWaiting(plan)
        return Menu("Mehr", systemImage: "ellipsis") {
            if item.state == .done {
                Button("Haken entfernen", systemImage: "arrow.uturn.backward") { Haptic.tap.play(); model.setUnit(unit.id, in: plan.id, done: false) }.disabled(isLocked)
            } else {
                Section {
                    if canMove { Button("Tag verschieben", systemImage: "calendar") { Haptic.tap.play(); sheet = .day }.disabled(isLocked) }
                    if unit.kind.isStrength {
                        if routine != nil { Button("Routine bearbeiten", systemImage: "pencil") { Haptic.tap.play(); sheet = .edit } }
                        if !model.data.routines.isEmpty { Button("Andere Routine nehmen", systemImage: "arrow.left.arrow.right") { Haptic.tap.play(); sheet = .routine }.disabled(isLocked) }
                        Button("Einstellungen", systemImage: "gearshape") { Haptic.tap.play(); sheet = .settings }
                    }
                }
                if item.day <= model.day, item.state != .skipped {
                    Button("Als erledigt abhaken", systemImage: "checkmark") { Haptic.tap.play(); model.setUnit(unit.id, in: plan.id, done: true) }.disabled(isLocked)
                }
                if item.day >= model.day {
                    Section {
                        if item.state == .skipped { Button("Doch machen", systemImage: "arrow.uturn.backward") { Haptic.tap.play(); model.changeUnit(unit.id, in: plan) { $0.isSkipped = nil } }.disabled(isLocked) } else {
                            Button(item.day == model.day ? "Heute auslassen" : "Auslassen", systemImage: "forward.end") { Haptic.tap.play(); model.changeUnit(unit.id, in: plan) { $0.isSkipped = true }; dismiss() }.disabled(isLocked)
                        }
                    }
                }
            }
        }
    }
}

/// Eine Routine ohne Plan, bevor sie beginnt: was dran ist und womit.
struct RoutineVorDemStart: View {
    @Environment(AppModel.self) private var model
    @Environment(TrainingAblauf.self) private var flow: TrainingAblauf?
    @Environment(\.dismiss) private var dismiss
    let routineID: UUID
    /// Leer, solange niemand gewählt hat.
    @State private var device: KraftGeraet?
    @State private var sheet: Blatt?
    /// Bis das Blatt ganz weg ist.
    @State private var isCovered = false

    /// Mit der Routine, sonst wäre das Blatt schon leer, während es nach dem Löschen noch schließt.
    private enum Blatt: Identifiable {
        case edit(Routine), settings
        var id: String { switch self { case .edit: "edit"; case .settings: "settings" } }
    }

    private var routine: Routine? { model.data.routines.first { $0.id == routineID } }

    var body: some View {
        ZStack {
            if let routine { page(routine) } else { Theme.page.ignoresSafeArea().onAppear { if !isCovered { dismiss() } } }
        }
        // Im Blatt gelöscht: Zurück geht es erst, wenn es ganz zu ist. Beides zugleich nähme iOS nicht immer an.
        .sheet(item: $sheet, onDismiss: { isCovered = false; if routine == nil { dismiss() } }) { sheet in
            switch sheet {
            case .edit(let routine): RoutineEditor(routine: routine)
            case .settings: KraftEinstellungen()
            }
        }
    }
    private func show(_ new: Blatt) { isCovered = true; sheet = new }

    private func page(_ routine: Routine) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                head(routine)
                RoutineVorschau(routine: routine) { show(.edit(routine)) }
            }
            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .unterLeisteAusblenden()
        .untenFest(ground: Theme.Plan.unitGround) {
            VStack(spacing: 9) {
                GeraetWahl(device: $device)
                TrainingHauptknopf("Starten", symbol: "play.fill") { flow?.start(TrainingStart(title: routine.name, routineID: routine.id), device: device, model: model) }
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
        }
        .planGrund(Theme.Plan.unit, to: Theme.Plan.unitGround, reach: 0.26)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Mehr", systemImage: "ellipsis") {
                    Button("Routine bearbeiten", systemImage: "pencil") { Haptic.tap.play(); show(.edit(routine)) }
                    Button("Einstellungen", systemImage: "gearshape") { Haptic.tap.play(); show(.settings) }
                }
            }
        }
    }

    private func head(_ routine: Routine) -> some View {
        let kind = WorkoutKind.strength
        return VStack(spacing: 0) {
            PlanKreis(kind: kind, look: .open, size: 46)
            VStack(spacing: 5) {
                Text.ganz(kind.name).font(.headline).foregroundStyle(kind.planColor)
                Text.ganz(routine.name).planSchrift(25).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz(TrainingText.joined(PlanWorte.amount(routine))).font(.subheadline).foregroundStyle(Theme.Fitness.mid)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .frame(maxWidth: .infinity).padding(.bottom, Theme.Space.xl)
    }
}

/// Die Übungen einer Routine mit dem Weg zum Bearbeiten.
private struct RoutineVorschau: View {
    @Environment(AppModel.self) private var model
    let routine: Routine, edit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: Theme.Space.s) {
                Text.ganz("Trainingsroutine").font(.headline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Button(action: edit) {
                    Text("Bearbeiten").font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.text)
                        .padding(.horizontal, 13).frame(minHeight: 30).background(Theme.Fitness.chip, in: .capsule).tapArea()
                }
                .buttonStyle(.tap).accessibilityLabel("Routine bearbeiten").padding(.vertical, -7)
            }
            ForEach(routine.blocks) { block in UebungVorschau(block: model.prefilled(block), exercise: model.exercise(block.exerciseID), name: model.exerciseName(block.exerciseID)) }
        }
    }
}

/// Womit trainiert wird: ein kleines Menü über der Zeile. Darunter steht, ob die Uhr da ist.
private struct GeraetWahl: View {
    @Binding var device: KraftGeraet?

    private var chosen: KraftGeraet { device.flatMap { KraftGeraet.available.contains($0) ? $0 : nil } ?? .standard }
    private var status: (text: String, color: Color)? {
        switch PhoneLink.shared.watch {
        case .ok: ("Apple Watch ist verbunden", Theme.good)
        case .appMissing: ("Lichtstand fehlt auf der Apple Watch", Theme.attention)
        case .none: nil
        }
    }

    var body: some View {
        Menu {
            // Ein `Picker` ließe den zweiten Text weg. Im Menü macht iOS daraus nur bei `Button` und `Toggle` einen Untertitel.
            Section {
                ForEach(KraftGeraet.available, id: \.self) { item in
                    Toggle(isOn: Binding(get: { chosen == item }, set: { _ in device = item })) { Text(item.title); Text(item.detail); image(of: item) }
                }
            }
            if let status {
                Section {
                    // Im Menü färbt iOS nur ein fertiges Bild nicht um.
                    Label { Text(status.text) } icon: { Image(uiImage: Self.dot(status.color)) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text.ganz("Gerät").foregroundStyle(Theme.Fitness.bright).frame(maxWidth: .infinity, alignment: .leading)
                Text.ganz(chosen.title).fontWeight(.semibold).foregroundStyle(Theme.text).multilineTextAlignment(.trailing)
                FitnessPfeil()
            }
            .font(.subheadline).padding(.horizontal, 18).tapArea(maxWidth: .infinity).frame(minHeight: 50)
            .background(Theme.Plan.device, in: .capsule).overlay { Capsule().strokeBorder(Theme.Fitness.buttonRim, lineWidth: 1) }.contentShape(.capsule)
        }
        .menuOrder(.fixed).buttonStyle(.tap).accessibilityLabel("Gerät").accessibilityValue(chosen.title)
    }

    /// iPhone und Uhr nebeneinander gibt es nicht als ein Zeichen von iOS.
    private func image(of item: KraftGeraet) -> Image {
        guard item == .both, let phone = UIImage(systemName: "iphone"), let watch = UIImage(systemName: "applewatch") else { return Image(systemName: item.symbol) }
        let size = CGSize(width: phone.size.width + watch.size.width + 1, height: max(phone.size.height, watch.size.height))
        let pair = UIGraphicsImageRenderer(size: size).image { _ in
            phone.draw(at: CGPoint(x: 0, y: (size.height - phone.size.height) / 2))
            watch.draw(at: CGPoint(x: phone.size.width + 1, y: (size.height - watch.size.height) / 2))
        }
        return Image(uiImage: pair.withRenderingMode(.alwaysTemplate))
    }
    private static func dot(_ color: Color) -> UIImage {
        let small = UIImage.SymbolConfiguration(pointSize: 9)
        return UIImage(systemName: "circle.fill", withConfiguration: small)?.withTintColor(UIColor(color), renderingMode: .alwaysOriginal) ?? UIImage()
    }
}

/// Eine Übung mit ihren Sätzen, wie sie beim Start dastehen: Werte vom letzten Mal, sonst die der Routine.
private struct UebungVorschau: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let block: ExerciseBlock, exercise: Exercise?, name: String

    /// Ob Zeit oder Wiederholungen zählen, steht am Satz, wie beim Start (`KraftSteuerung.attach`).
    private var sets: [StrengthSet] {
        var block = self.block
        if exercise?.isTimed == true { block.countHoldsByTime() }
        return block.sets
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center, spacing: 10) { UebungsBild(exercise?.equipment) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(TrainingText.joined([exercise?.equipment.fitnessName, TrainingText.count(block.sets.count, "Satz", "Sätze")].compactMap { $0 })).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            if typeSize.isAccessibilitySize { ForEach(rows) { row in large(row) } } else { table }
        }
        .fitnessCard()
    }

    private struct Zeile: Identifiable { let id: Int, set: StrengthSet, mark: String, weight: String, amount: String, unit: String, rest: String, spoken: String }

    private var rows: [Zeile] {
        var number = 0
        // Die Stelle als Kennung: Vorgefüllte Sätze bekommen bei jedem Aufbau eine neue, dann finge jede Zeile von vorn an.
        return sets.enumerated().map { place, set in
            if set.kind.countsAsWork { number += 1 }
            let seconds = block.rest(after: set), isTimed = set.isTimed, amount = set.seconds ?? set.reps, unit = isTimed ? "Sek." : "Wdh."
            let weight = set.weightKg > 0 ? TrainingText.weight(set.weightKg) : "–", title = set.kind.countsAsWork ? "Satz \(number)" : set.kind.trainingName
            let spoken: [String?] = [title, set.weightKg > 0 ? "\(weight) Kilogramm" : nil, isTimed ? "\(amount) Sekunden" : TrainingText.count(amount, "Wiederholung", "Wiederholungen"),
                          seconds > 0 ? "\(TrainingText.spokenTime(seconds)) Pause" : "keine Pause"]
            return Zeile(id: place, set: set, mark: set.kind.trainingMark ?? "\(number)", weight: weight, amount: "\(amount)", unit: unit,
                         rest: seconds > 0 ? TrainingText.running(seconds) : "–", spoken: spoken.compactMap { $0 }.joined(separator: ", "))
        }
    }

    private var table: some View {
        VStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Text("SATZ").lineLimit(1).minimumScaleFactor(0.7).frame(width: 37)
                ForEach(["KG", sets.allSatisfy(\.isTimed) ? "ZEIT" : "WDH.", "PAUSE"], id: \.self) { title in Text(title).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(Theme.Fitness.soft).accessibilityHidden(true)
            ForEach(rows) { row in
                HStack(spacing: Theme.Space.s) {
                    mark(row).frame(width: 37)
                    cell { Text(row.weight).lineLimit(1) }
                    cell { HStack(spacing: 4) { Text(row.amount).lineLimit(1); Text(row.unit).lineLimit(1).foregroundStyle(Theme.Fitness.unit) } }
                    cell { Text(row.rest).lineLimit(1) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(row.spoken)
            }
        }
    }

    private func mark(_ row: Zeile) -> some View {
        Text(row.mark).lineLimit(1).minimumScaleFactor(0.6).font(.subheadline.weight(.semibold)).foregroundStyle(row.set.kind == .work ? Theme.text : Theme.Fitness.tintText)
            .frame(width: 34, height: 34).background(Theme.Fitness.field, in: .circle)
    }

    private func cell(@ViewBuilder _ content: () -> some View) -> some View {
        content().lineLimit(1).minimumScaleFactor(0.6).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text)
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 34).background(Theme.Fitness.field, in: .rect(cornerRadius: 12, style: .continuous))
    }

    /// In sehr großer Schrift passen keine Spalten, dort steht jeder Satz als Zeile.
    private func large(_ row: Zeile) -> some View {
        let parts: [String?] = [row.set.weightKg > 0 ? "\(row.weight) kg" : nil, "\(row.amount) \(row.unit)", "Pause \(row.rest)"]
        return HStack(alignment: .top, spacing: Theme.Space.m) {
            mark(row)
            Text.ganz(parts.compactMap { $0 }.joined(separator: " · "), spoken: row.spoken)
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
        }
    }
}
