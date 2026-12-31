import LichtstandKit
import LichtstandUI
import SwiftUI

/// Abschluss nach dem Sichern: Werte, Rekorde und alle Sätze, dazu einmal Konfetti.
struct KraftErgebnis: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let control: KraftSteuerung, finished: KraftFertig, close: () -> Void
    @State private var sheet: Blatt?
    @State private var asksDelete = false
    /// Die Karten sind da und der Ring ist gefüllt.
    @State private var isShown = false
    /// Vorher zählt kein Tipp: Der zweite eines Doppeltipps auf „Training sichern“ träfe hier „Fertig“.
    @State private var isReady = false
    @State private var cheer = 0.0
    @State private var hasAdapted = false
    @State private var hasHomeBar = true

    private enum Blatt: Identifiable {
        case adapt(Routine), create(Routine), training(Workout)
        var id: String { switch self { case .adapt: "anpassen"; case .create: "neu"; case .training: "training" } }
    }

    private var session: StrengthSession { finished.session }

    var body: some View {
        ScrollView { content.padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl) }
            .unterLeisteAusblenden(isBelowPills: true)
            .modifier(KraftErgebnisKopf(title: session.title, close: close) { asksDelete = true })
            .untenFest { buttons }
            .background { LinearGradient(stops: [.init(color: Theme.Fitness.finishTop, location: 0), .init(color: Theme.page, location: 0.34)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
            // Aus der Mitte der Kugel.
            .overlay { Konfetti(time: cheer, top: KraftErgebnisKopf.orbTop + KraftErgebnisKopf.orbSize / 2, colors: Theme.Fitness.confetti) }
            .allowsHitTesting(isReady)
            .haptic(.success, trigger: isShown)
            .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 0 } action: { hasHomeBar = $0 }
            .task { await celebrate() }
            .sheet(item: $sheet, onDismiss: { checkSession() }) { sheet in sheetContent(sheet) }
            .rueckfrage("Training löschen?", isPresented: $asksDelete) {
                Button("Training löschen", role: .destructive) { control.deleteFinished(); Task { await Rueckfragen.closed(); close() } }
                Button("Abbrechen", role: .cancel) { asksDelete = false }
            } message: { Text("Sätze und Werte verschwinden. Das lässt sich nicht zurücknehmen.") }
    }

    /// Einmal beim Erscheinen. Mit „Bewegung reduzieren“ fliegt nichts.
    private func celebrate() async {
        guard !isShown else { return }
        isShown = true
        AccessibilityNotification.Announcement("Training gesichert").post()
        if !reducesMotion { throwConfetti() }
        await control.saveSettled()
        isReady = true
    }
    private func throwConfetti() {
        #if DEBUG
        if Pruefansicht.holdsConfetti { cheer = 0.5; return }
        #endif
        withAnimation(.linear(duration: Konfetti.duration)) { cheer = 1 }
    }

    // MARK: Inhalt

    private var content: some View {
        VStack(spacing: 11) {
            VStack(spacing: 3) {
                Text.ganz(session.title).scaledFigure(25, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz(subtitle).font(.callout.weight(.medium)).foregroundStyle(Theme.Fitness.mid)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 50).padding(.bottom, 7)
            if let load = finished.load { KraftBelastung(score: load.score, level: load.level, isShown: isShown).modifier(KraftAuftritt(isShown: isShown, place: 0)) }
            KraftWerte(values: values).modifier(KraftAuftritt(isShown: isShown, place: 1))
            ForEach(finished.records) { best in
                KraftRekordkarte(name: model.exerciseName(best.exerciseID), best: best).modifier(KraftAuftritt(isShown: isShown, place: 2))
            }
            ForEach(session.blocks) { block in
                KraftSatzkarte(name: model.exerciseName(block.exerciseID), equipment: model.exercise(block.exerciseID)?.equipment, sets: block.sets, records: Set(finished.records.map(\.id)))
                    .modifier(KraftAuftritt(isShown: isShown, place: 3))
            }
        }
    }

    private var subtitle: String { TrainingText.joined([TrainingText.shortDate(session.start), Format.time(session.start)] + [finished.week].compactMap { $0 }) }

    /// Was fehlt, steht als „–“ da und nie als 0.
    private var values: [KraftWerte.Wert] {
        let work = session.blocks.flatMap(\.sets).filter(\.kind.countsAsWork), reps = work.filter { !$0.isTimed }.map(\.reps).reduce(0, +)
        // Unter einer halben Kilokalorie oder Sekunde stünde gerundet eine 0 da.
        let energy = model.energy(of: session).flatMap { $0.active >= 0.5 ? $0 : nil }, lifting = session.secondsInSets.flatMap { $0 >= 0.5 ? $0 : nil }
        return [
            KraftWerte.Wert(name: "Aktive Dauer", text: lifting.map { TrainingText.length($0) }),
            KraftWerte.Wert(name: "Gesamtdauer", text: TrainingText.length(session.activeSeconds(from: session.start, to: session.end ?? session.start))),
            KraftWerte.Wert(name: "Wiederholungen", text: reps > 0 ? Format.number(Double(reps)) : nil),
            KraftWerte.Wert(name: "Gewicht gesamt", text: session.volumeKg > 0 ? "\(Format.number(session.volumeKg)) kg" : nil),
            KraftWerte.Wert(name: "Aktive Energie", text: energy.map { "\($0.isMeasured ? "" : "ca. ")\(Format.number($0.active)) kcal" }),
            KraftWerte.Wert(name: "Energie gesamt", text: energy?.total.map { "ca. \(Format.number($0)) kcal" }),
        ]
    }

    // MARK: Knöpfe

    private var routine: Routine? { model.data.routines.first { $0.id == session.routineID } }

    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 9))
        return VStack(spacing: 9) {
            Button(ganz: "Fertig", action: close).buttonStyle(.fitness)
            layout {
                if let routine {
                    if !hasAdapted, !RoutineChange.list(from: routine, to: finished.full).isEmpty { second("Routine anpassen") { sheet = .adapt(routine) } }
                } else if !hasAdapted {
                    second("Als Routine sichern") { sheet = .create(newRoutine) }
                }
                second("Training ansehen") { if let workout { sheet = .training(workout) } }
            }
        }
        .padding(.horizontal, 20).padding(.top, Theme.Space.s).padding(.bottom, hasHomeBar ? 0 : Theme.Space.m)
        .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
    }
    private func second(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text.ganz(title).font(.subheadline.weight(.semibold)) }.buttonStyle(.fitness(.second))
    }

    private var workout: Workout? { model.trainingActivities(on: DayKey(session.start)).first { model.strengthSession(for: $0)?.id == session.id } }

    /// Dieselbe Rechnung wie beim Anpassen, nur gegen eine leere Routine: alle erledigten Sätze samt Supersätzen.
    private var newRoutine: Routine {
        let empty = Routine(name: session.title)
        return empty.applying(RoutineChange.list(from: empty, to: finished.full))
    }

    @ViewBuilder private func sheetContent(_ sheet: Blatt) -> some View {
        switch sheet {
        case .adapt(let routine): KraftRoutineAnpassen(routine: routine, session: finished.full) { hasAdapted = true }
        case .create(let routine): RoutineEditor(routine: routine).onDisappear { link(to: routine.id) }
        case .training(let workout): RisingPage { TrainingDetailView(workout: workout) }
        }
    }

    /// Das Training gehört ab jetzt zur neuen Routine, falls sie gesichert wurde.
    private func link(to id: UUID) {
        guard model.data.routines.contains(where: { $0.id == id }) else { return }
        hasAdapted = true
        let own = session.id
        model.update(\.sessions, recompute: false) { list in if let i = list.firstIndex(where: { $0.id == own }) { list[i].routineID = id } }
    }

    /// Unter „Training ansehen“ lässt es sich löschen. Dann gibt es hier nichts mehr zu zeigen.
    private func checkSession() { if !model.data.sessions.contains(where: { $0.id == session.id }) { close() } }
}

/// Kopf mit X und Papierkorb. Die Kugel steht zwischen beiden und rollt mit, danach steht dort der Titel.
private struct KraftErgebnisKopf: ViewModifier {
    static let orbTop: CGFloat = 45, orbSize: CGFloat = 56
    let title: String, close: () -> Void, delete: () -> Void
    @State private var offset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Danach ändert sich beim Rollen nichts mehr.
            .onScrollGeometryChange(for: CGFloat.self) { min(max($0.contentOffset.y + $0.contentInsets.top, 0), 120) } action: { _, new in offset = new }
            .safeAreaBar(edge: .top) { bar }
            .overlay(alignment: .top) {
                LightOrb().frame(width: Self.orbSize, height: Self.orbSize).offset(y: Self.orbTop - offset).opacity(1 - Double(min(offset, 40) / 40))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
    }

    private var bar: some View {
        let showsTitle = offset > 80
        return HStack(spacing: Theme.Space.s) {
            Button(action: close) { FitnessKreis("xmark", size: 45) }.buttonStyle(.tap).accessibilityLabel("Schließen")
            Text(title).lineLimit(1).font(.headline).foregroundStyle(Theme.text).frame(maxWidth: .infinity)
                .opacity(showsTitle ? 1 : 0).animation(.easeInOut(duration: 0.2), value: showsTitle).accessibilityHidden(true)
            Button(action: delete) { FitnessKreis("trash", size: 45, sign: Theme.Fitness.danger) }.buttonStyle(.tap).accessibilityLabel("Training löschen")
        }
        .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.l)
    }
}

/// Die Karten kommen nacheinander von unten, mit „Bewegung reduzieren“ blenden sie nur ein.
private struct KraftAuftritt: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let isShown: Bool, place: Int
    func body(content: Content) -> some View {
        content.opacity(isShown ? 1 : 0).offset(y: isShown || reducesMotion ? 0 : 28)
            .animation(reducesMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.55, bounce: 0.2).delay(0.1 * Double(place)), value: isShown)
    }
}

// MARK: Karten

/// Belastung dieses Trainings mit dem Ring, der sich füllt.
private struct KraftBelastung: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let score: Int, level: StrengthMath.LoadLevel, isShown: Bool
    private var detail: String {
        switch level {
        case .light: "Leichte körperliche Anstrengung"
        case .moderate: "Mittlere körperliche Anstrengung"
        case .high: "Hohe körperliche Anstrengung"
        case .veryHigh: "Sehr hohe körperliche Anstrengung"
        }
    }
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Theme.Fitness.chip, lineWidth: 5)
                Circle().trim(from: 0, to: isShown ? CGFloat(score) / 100 : 0).stroke(Theme.Fitness.load, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                    .animation(reducesMotion ? nil : .easeOut(duration: 1).delay(0.3), value: isShown)
                Text("\(score)").lineLimit(1).fixedSize().font(.figure(14)).foregroundStyle(Theme.Fitness.loadText)
            }
            .padding(2.5).frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz("Belastung").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(detail).font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, -3).fitnessCard()
        .accessibilityElement(children: .ignore).accessibilityLabel("Belastung").accessibilityValue("\(score) von 100, \(detail)")
    }
}

/// Die Zahlen des Trainings, zwei nebeneinander, in größter Schrift untereinander.
private struct KraftWerte: View {
    struct Wert: Identifiable { let name: String, text: String?; var id: String { name } }
    @Environment(\.dynamicTypeSize) private var typeSize
    let values: [Wert]
    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.m, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 11) {
            ForEach(values) { value in
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(value.name).font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.soft)
                    Text.ganz(value.text ?? "–").scaledFigure(20, relativeTo: .title3).foregroundStyle(Theme.text)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel(value.name).accessibilityValue(value.text ?? "Keine Angabe")
            }
        }
        .fitnessCard()
    }
}

private struct KraftRekordkarte: View {
    let name: String, best: KraftBestwert
    private var detail: String {
        let kinds = best.values.map { value in
            switch value { case .seconds: "Zeit"; case .maximum: "geschätztes Maximum"; case .reps: "Wiederholungen"; case .weight: "Gewicht"; case .volume: "Volumen" }
        }
        return ([name, TrainingText.result(best.set)] + (best.isOneOfMany ? [kinds.joined(separator: ", ")] : [])).joined(separator: " · ")
    }
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "trophy").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.Fitness.tint).frame(width: 38, height: 38).background(Theme.Fitness.tintFill, in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz("Neuer Rekord").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(detail).font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, -6).fitnessCard().accessibilityElement(children: .combine)
    }
}

/// Eine Übung mit allen erledigten Sätzen.
private struct KraftSatzkarte: View {
    let name: String, equipment: Equipment?, sets: [StrengthSet], records: Set<UUID>
    /// Aufwärmen steht dabei, zählt aber nicht mit.
    private var count: Int { let work = sets.filter(\.kind.countsAsWork).count; return work > 0 ? work : sets.count }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                UebungsBild(equipment)
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(TrainingText.joined([equipment?.fitnessName].compactMap { $0 } + [TrainingText.count(count, "Satz", "Sätze")])).font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.soft)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            KraftReihen(spacing: 5) { ForEach(sets) { set in chip(set) } }
        }
        .padding(.vertical, -5).fitnessCard()
    }

    private func chip(_ set: StrengthSet) -> some View {
        let isRecord = records.contains(set.id), counts = set.kind.countsAsWork, text = TrainingText.result(set)
        let spoken = [sets.title(of: set), text].joined(separator: ", ") + (isRecord ? ", Rekord" : "")
        return HStack(spacing: 3) {
            if isRecord { Image(systemName: "trophy").font(.caption.weight(.semibold)) }
            Text.ganz(text).font(.footnote.weight(.semibold))
        }
        .foregroundStyle(isRecord ? Theme.Fitness.tintText : counts ? Theme.text : Theme.Fitness.soft)
        .padding(.horizontal, 6.5).padding(.vertical, 4)
        .background(isRecord ? Theme.Fitness.tintFill : counts ? Theme.cardStrong : Theme.Fitness.card, in: .rect(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
}

/// Reiht Kapseln aneinander und beginnt eine neue Zeile, wenn keine mehr passt.
private struct KraftReihen: Layout {
    let spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, place(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
    private func place(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // Ein halber Punkt Spiel: Gerundete Breiten sollen keine Zeile umbrechen.
            if x > 0, x + size.width > width + 0.5 { x = 0; y += row + spacing; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing; row = max(row, size.height)
        }
        return frames
    }
}
