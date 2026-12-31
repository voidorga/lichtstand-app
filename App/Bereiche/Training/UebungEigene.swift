import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eigene Übung anlegen oder bearbeiten. Als Sheet mit eigenem NavigationStack.
struct EigeneUebungView: View {
    /// Womit eine neue Übung beginnt. Das Blatt bekommt es als Ziel mit (`.sheet(item:)`): Hinter einem Schalter baute iOS es mit dem Stand vor der Suche.
    struct Beginn: Identifiable { let id = UUID(); var name = "", filter = ExerciseFilter() }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    private let existing: Exercise?, original: ExerciseDraft, isAdded: Bool, saved: (Exercise) -> Void
    /// Das gewählte Gerät steht beim Öffnen vorn, sonst läge es vielleicht außerhalb des Bildes.
    @State private var devices: [Equipment]
    @State private var draft: ExerciseDraft
    /// Gesichert oder verworfen. Danach ändert höchstens noch die Autokorrektur etwas, das wäre kein Entwurf.
    @State private var isDone = false
    /// Was fehlt, steht erst da, wenn jemand sichern wollte.
    @State private var hasTried = false
    @State private var asksDiscard = false
    @FocusState private var focus: Field?
    private enum Field { case name, hint }

    /// `isAdded`: Danach kommt sie gleich in die Auswahl.
    init(_ beginning: Beginn, isAdded: Bool = false, saved: @escaping (Exercise) -> Void = { _ in }) {
        var draft = ExerciseDraft()
        draft.name = beginning.name.trimmingCharacters(in: .whitespaces)
        let filter = beginning.filter
        if filter.muscles.count == 1 { draft.roles = MuscleRoles(primary: Array(filter.muscles)) }
        if filter.equipment.count == 1, let device = filter.equipment.first { draft.equipment = device }
        self.init(nil, draft, isAdded: isAdded, saved: saved)
    }
    init(editing exercise: Exercise) {
        let unit: ExerciseDraft.Unit = exercise.isTimed ? .seconds : exercise.countsRepsOnly == true ? .repsOnly : .weight
        let roles = MuscleRoles(primary: exercise.primary, secondary: exercise.secondary)
        self.init(exercise, ExerciseDraft(name: exercise.name, roles: roles, equipment: exercise.equipment, unit: unit, hint: exercise.hint), isAdded: false) { _ in }
    }
    private init(_ existing: Exercise?, _ draft: ExerciseDraft, isAdded: Bool, saved: @escaping (Exercise) -> Void) {
        self.existing = existing; original = draft; self.isAdded = isAdded; self.saved = saved
        _devices = State(initialValue: Self.devices(first: draft.equipment))
        _draft = State(initialValue: draft)
    }
    private static func devices(first: Equipment) -> [Equipment] { [first] + Equipment.choices.filter { $0 != first } }

    private var cleanName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Ein unveränderter Name bleibt erlaubt, auch wenn der Katalog inzwischen eine gleichnamige Übung mitbringt.
    private var isTaken: Bool {
        cleanName != existing?.name && model.exercises.contains { $0.id != existing?.id && $0.name.localizedCaseInsensitiveCompare(cleanName) == .orderedSame }
    }
    private var problem: String? {
        if cleanName.isEmpty { return "Gib der Übung einen Namen." }
        if isTaken { return "Eine Übung mit diesem Namen gibt es schon." }
        return draft.roles.primary.isEmpty ? "Wähle einen Hauptmuskel." : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView { content.padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl) }
                .scrollDismissesKeyboard(.interactively)
                .unterLeisteAusblenden().pageBackground()
                .fitnessUnten { if focus == nil { actions } }
                .navigationTitle(existing == nil ? "Eigene Übung" : "Übung bearbeiten").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen", systemImage: "xmark") { Haptic.tap.play(); focus = nil; if draft == original { end(); dismiss() } else { asksDiscard = true } }
                            .confirmationDialog("Änderungen verwerfen?", isPresented: $asksDiscard, titleVisibility: .visible) { Button("Verwerfen", role: .destructive) { Haptic.tap.play(); end(); dismiss() } }
                    }
                }
        }
        .interactiveDismissDisabled(draft != original)
        .onAppear(perform: resume)
        .onChange(of: draft) { if !isDone { TrainingAblauf.shared.exerciseDrafts.keep(draft, before: original, for: existing?.id) } }
    }

    /// Hat zuletzt etwas anderes das Blatt geschlossen, etwa eine Mitteilung, steht wieder da, was schon eingetragen war.
    private func resume() {
        let kept = TrainingAblauf.shared.exerciseDrafts.draft(for: existing?.id, start: original)
        guard draft == original, kept != original else { return }
        draft = kept
        devices = Self.devices(first: kept.equipment)
    }
    private func end() { isDone = true; TrainingAblauf.shared.exerciseDrafts.drop(existing?.id) }

    @ViewBuilder private var actions: some View {
        if let problem, hasTried || isTaken { Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention).multilineTextAlignment(.center).padding(.bottom, Theme.Space.xs) }
        FitnessKnopf(isAdded ? "Sichern und hinzufügen" : "Sichern", action: save)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.footnote).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
                TextField(leise: "z. B. Rudern mit Handtuch", text: $draft.name).submitLabel(.done).focused($focus, equals: .name).accessibilityLabel("Name der Übung")
                    .fitnessFeld().tippKasten()
            }
            title("Zählt in")
            FitnessSegment(name: "Zählt in", options: [(.weight, "kg und Wdh."), (.repsOnly, "Nur Wdh."), (.seconds, "Dauer")], selection: $draft.unit)
            title("Gerät")
            FitnessReihe { ForEach(devices, id: \.self) { item in FitnessWahl(item.fitnessName, isOn: draft.equipment == item) { draft.equipment = item } } }
                .padding(.horizontal, -Theme.Space.l)
            muscles.padding(.top, Theme.Space.m)
            Text.ganz("Tipp auf einen Muskel, um ihn zu wählen. So zählt die Übung in deiner Muskelerholung mit.").font(.footnote).foregroundStyle(Theme.Fitness.mid)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6).padding(.top, Theme.Space.m)
            title("Ausführung")
            TextField(leise: "Worauf willst du achten?", text: $draft.hint, axis: .vertical).lineLimit(2...8).focused($focus, equals: .hint).accessibilityLabel("Ausführung").foregroundStyle(Theme.text)
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(minHeight: 52)
                .background(Theme.Fitness.picture, in: .rect(cornerRadius: 18, style: .continuous)).tippKasten().schreibzeileSichtbar(draft.hint)
        }
    }
    private func title(_ text: String) -> some View {
        Text.ganz(text).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text).padding(.leading, 2).padding(.top, 18).padding(.bottom, Theme.Space.s).accessibilityAddTraits(.isHeader)
    }

    // MARK: Muskeln

    private var muscles: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return layout {
            HStack(spacing: 0) { figure(isBack: false); figure(isBack: true) }
            VStack(alignment: .leading, spacing: 10) {
                group("Hauptmuskel", draft.roles.primary, isPrimary: true)
                group("Hilft mit", draft.roles.secondary, isPrimary: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fitnessKarte(horizontal: 10, vertical: 14)
    }
    private func figure(isBack: Bool) -> some View {
        MuskelKoerper(isBack: isBack, primary: draft.roles.primary, secondary: draft.roles.secondary) { focus = nil; draft.roles.tap($0) }.frame(width: 86)
    }

    /// Das Plus ist der Weg ohne Zielen auf den Körper, etwa mit VoiceOver.
    private func group(_ name: String, _ chosen: [Muscle], isPrimary: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text.ganz(name).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Menu {
                    ForEach(draft.roles.unused) { muscle in Button(muscle.shortName) { Haptic.select.play(); draft.roles.assign(muscle, isPrimary: isPrimary) } }
                } label: { FitnessKreis("plus", size: 28, fill: Theme.Fitness.line, hasRim: false) }
                    .buttonStyle(.plain).accessibilityLabel(isPrimary ? "Hauptmuskel hinzufügen" : "Helfenden Muskel hinzufügen")
            }
            KapselFluss { ForEach(chosen) { muscle in capsule(muscle, isPrimary: isPrimary) } }
        }
    }
    private func capsule(_ muscle: Muscle, isPrimary: Bool) -> some View {
        Menu {
            Button(isPrimary ? "Hilft nur mit" : "Als Hauptmuskel") { Haptic.select.play(); draft.roles.assign(muscle, isPrimary: !isPrimary) }
            Button("Entfernen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); draft.roles.remove(muscle) }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Circle().fill(isPrimary ? Theme.Fitness.mainMuscle : Theme.Fitness.helper).frame(width: 10, height: 10).accessibilityHidden(true)
                Text.ganz(muscle.shortName).multilineTextAlignment(.leading)
            }
            .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
            .padding(.horizontal, Theme.Space.m).padding(.vertical, 6).frame(minHeight: 36).background(Theme.Fitness.line, in: .rect(cornerRadius: 18, style: .continuous)).padding(.vertical, 4).tapArea(isWide: true)
        }
        .buttonStyle(.plain).accessibilityLabel(muscle.shortName).accessibilityValue(isPrimary ? "Hauptmuskel" : "hilft mit")
    }

    private func save() {
        guard problem == nil else { hasTried = true; return }
        var exercise = Exercise(
            id: existing?.id ?? "eigen-\(UUID().uuidString)", name: cleanName, primary: draft.roles.primary, secondary: draft.roles.secondary,
            equipment: draft.equipment, isTimed: draft.unit == .seconds, hint: draft.hint.trimmingCharacters(in: .whitespacesAndNewlines))
        exercise.countsRepsOnly = draft.unit == .repsOnly ? true : nil
        let new = exercise
        model.update(\.customExercises) { list in
            if let i = list.firstIndex(where: { $0.id == new.id }) { list[i] = new } else { list.append(new) }
        }
        end()
        dismiss()
        saved(new)
    }
}
