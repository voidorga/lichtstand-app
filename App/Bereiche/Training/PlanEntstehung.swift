import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Claude entwirft den Plan. Scheitert es, steht hier, warum, und nichts Getipptes ist weg.
struct PlanEntstehung: View {
    @Environment(AppModel.self) private var model
    /// Der Entwurf, den der Wunsch ändern soll. Ohne: ein neuer Plan aus den Antworten.
    let changes: PlanBuild?
    let done: (PlanBuild) -> Void, back: () -> Void
    /// Zu den Vorlagen, nur bei einem neuen Plan.
    let template: (() -> Void)?
    @State private var step = PlanServer.Step.trainings
    @State private var failure: CoachFehler?
    @State private var attempt = 0
    @State private var asksForCode = false
    @State private var server = ServerZugang.shared

    var body: some View {
        Group { if let failure { problem(failure) } else { working } }
            .planAbbruch("Abbrechen", action: back)
            .task(id: attempt) { await make() }
            .task(id: failure?.resetsAt) { await waitForQuota() }
            .sheet(isPresented: $asksForCode, onDismiss: { if server.mayMakePlan { retry() } }) { ClaudeEinrichtung(isForPlan: true) }
    }

    // MARK: Ablauf

    private func retry() { failure = nil; step = .trainings; attempt += 1 }

    private func make() async {
        guard failure == nil else { return }
        do {
            guard let session = server.session else { throw ServerProblem(.unavailable) }
            let draft = model.data.planDraft, source = model.planSource, made: PlanOrder?
            if let changes { made = PlanOrder(changing: changes, wish: draft.wish, gear: draft.way == .assistant ? draft.answers.gear : nil, from: source, on: model.day) }
            else { made = PlanOrder(draft.answers, from: source, on: model.day) }
            guard let order = made else { throw ServerProblem(.invalidRequest) }
            let depth: AssistantModel = model.data.settings.thoroughModel ? .thorough : .standard
            let result = await ClaudeLeitung.finishing { () async -> Result<(build: PlanBuild, quota: Quota?), any Error> in
                do { return .success(try await PlanServer.make(order, consent: server.consent, model: depth, on: session, onStep: { step = $0 })) } catch { return .failure(error) }
            }
            // Abgebrochen: Die Seite ist schon weg, ein Ergebnis davon darf nichts mehr öffnen.
            guard !Task.isCancelled else { return }
            let answer = try result.get()
            server.note(answer.quota)
            done(answer.build)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            failure = CoachFehler(error as? ServerProblem ?? ServerProblem(.unavailable))
            await server.refreshAccess()
        }
    }

    /// Ist das Kontingent wieder da, geht „Nochmal versuchen“ wieder. Gesendet wird nichts von selbst.
    private func waitForQuota() async {
        guard let end = failure?.pause(at: Gespraeche.now) else { return }
        await Gespraeche.wait(until: end)
        if !Task.isCancelled { failure = failure?.updated(at: Gespraeche.now) }
    }

    // MARK: Entsteht

    private var weeks: Int { changes?.plan.weeks.count ?? model.data.planDraft.answers.weeks }

    private var working: some View {
        ScrollView {
            VStack(spacing: 0) {
                LightOrb(isMoving: true).frame(width: 132, height: 132).padding(.bottom, 30).accessibilityHidden(true)
                VStack(spacing: 4) {
                    Text.ganz(changes == nil ? "Dein Plan entsteht" : "Dein Vorschlag entsteht").planSchrift(26, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz("Das dauert meist unter einer Minute.").font(.callout).foregroundStyle(Theme.Fitness.mid)
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Theme.Space.s) { ForEach(PlanServer.Step.allCases, id: \.self) { row($0) } }
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 34)
                if let hint { Notrufblock(note: hint, calls: HelpLine.offered(note: hint, ownAnswer: nil)).padding(.top, Theme.Space.xl) }
            }
            .frame(maxWidth: .infinity).padding(.horizontal, Theme.Space.xl).padding(.top, 64).padding(.bottom, Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .unterLeisteAusblenden()
        .planGrund(Theme.Plan.making, to: Theme.Plan.build, reach: 0.4)
    }

    private func row(_ item: PlanServer.Step) -> some View {
        let isDone = item < step, isRunning = item == step
        return HStack(spacing: Theme.Space.m) {
            PlanSchrittZeichen(isDone: isDone, isRunning: isRunning)
            Text.ganz(name(item, isDone: isDone)).font(.callout).foregroundStyle(isDone || isRunning ? Theme.text : Theme.Fitness.soft)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 34).accessibilityElement(children: .combine).accessibilityValue(isDone ? "Fertig" : isRunning ? "Läuft" : "Offen")
    }

    private func name(_ item: PlanServer.Step, isDone: Bool) -> String {
        let number = PlanText.number(weeks), count = "\(number.prefix(1).uppercased())\(number.dropFirst())"
        return switch item {
        case .trainings: isDone ? "Letzte Trainings angesehen" : "Letzte Trainings ansehen"
        case .exercises: isDone ? "Übungen ausgesucht" : "Übungen aussuchen"
        case .weeks: "\(weeks == 1 ? "Eine Woche" : "\(count) Wochen") \(isDone ? "verteilt" : "verteilen")"
        case .weights: isDone ? "Gewichte vorgeschlagen" : "Gewichte vorschlagen"
        }
    }

    // MARK: Geht nicht

    /// Wer im Wunsch von einer Beschwerde schreibt, sieht die Nummern auch hier, gleich wie es ausgeht.
    private var hint: String? { changes == nil ? nil : PlanWunsch.hint(model.data.planDraft.wish, model: model) }

    private func problem(_ failure: CoachFehler) -> some View {
        let kept = changes == nil ? "Deine Antworten sind gespeichert." : "Dein Entwurf und dein Wunsch sind gespeichert.", isOffline = failure.code == .offline
        let title = isOffline ? "Keine Verbindung" : failure.code == .quotaUsed && failure.pause(at: Gespraeche.now) != nil ? "Kontingent verbraucht" : failure.code == .quotaUsed ? "Es geht weiter" : "Das hat nicht geklappt"
        return PlanMeldung(symbol: isOffline ? "wifi.slash" : failure.code == .quotaUsed ? "hourglass" : "exclamationmark.triangle", title: title,
                           text: "\(isOffline ? "Für den Vorschlag braucht die App das Internet." : reason(failure)) \(kept)",
                           ground: Theme.Plan.making, help: changes != nil && failure.code == .refused ? QuestionTopic.helpNote(afterRefusal: hint) : hint) {
            if failure.code == .unauthorized || failure.code == .noConsent {
                Button(ganz: failure.code == .noConsent ? "Zustimmung ansehen" : server.codeTitle) { asksForCode = true }.buttonStyle(.fitness)
            } else { Button(ganz: "Nochmal versuchen", action: retry).buttonStyle(.fitness).disabled(failure.pause(at: Gespraeche.now) != nil) }
            if let template { Button(ganz: "Vorlage nehmen", action: template).buttonStyle(.fitness(.second)) } else { Button(ganz: "Zurück zum Entwurf", action: back).buttonStyle(.fitness(.second)) }
        }
    }

    /// Die übrigen Sätze meinen eine Frage im Gespräch und passen auch hier.
    private func reason(_ failure: CoachFehler) -> String {
        switch failure.code {
        case .unusable, .invalidRequest, .schemaFailed, .cut, .tooManySteps: "Der Vorschlag war nicht zu gebrauchen."
        case .refused: changes == nil ? "Lichtstand Intelligence hat keinen Vorschlag gemacht." : "Lichtstand Intelligence hat zu diesem Wunsch keinen Vorschlag gemacht."
        default: failure.message
        }
    }
}

/// Zeichen vor einem Schritt: fertig grün mit Haken, laufend ein Ring, sonst ein leerer Kreis.
private struct PlanSchrittZeichen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isDone: Bool, isRunning: Bool

    var body: some View {
        ZStack {
            if isDone {
                Circle().fill(Theme.Fitness.doneMark)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.Fitness.doneSign)
            } else if isRunning {
                Circle().strokeBorder(Theme.Fitness.open, lineWidth: 3)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { time in
                    let turn = reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
                    Circle().trim(from: 0, to: 0.25).stroke(Theme.Plan.ring, style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(1.5).rotationEffect(.degrees(turn * 360 - 135))
                }
            } else { Circle().strokeBorder(Theme.Fitness.open, lineWidth: 2) }
        }
        .frame(width: 26, height: 26).accessibilityHidden(true)
    }
}

// MARK: Wunsch

/// „Was soll anders sein?“ Geprüft wird vor dem Senden: Ein Notfall und Geschütztes bleiben auf dem iPhone.
struct PlanWunsch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Darf hinaus und ist gesichert.
    let send: () -> Void
    @State private var text = ""
    @State private var isLoaded = false
    /// Antwort der App statt eines Vorschlags. Ein geänderter Text wird neu geprüft.
    @State private var stop: Stop?

    private enum Stop: Equatable { case urgent(Priority), held }
    private static let ideas = [["Mehr Rücken", "Kürzer"], ["Ohne Langhantel", "Leichter Einstieg"]]
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        CompactSheet("Was soll anders sein?", look: .fitness) {
            TextField(leise: "Dein Wunsch", text: $text, axis: .vertical).lineLimit(3...8).font(.callout).foregroundStyle(Theme.text)
                .schreibzeileSichtbar(text).accessibilityLabel("Dein Wunsch")
                .padding(Theme.Space.l).frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                .background(Theme.Fitness.field, in: .rect(cornerRadius: 24, style: .continuous)).tippKasten()
            if let stop { answer(stop) } else {
                ideas
                Text.ganz("Du siehst den neuen Plan zuerst als Vorschlag. Nichts wird ungefragt ersetzt.").font(.footnote).foregroundStyle(Theme.Fitness.mid)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
            }
        } actions: {
            Button(action: check) { PlanKnopftext(title: "Vorschlag holen", symbol: "sparkles") }.buttonStyle(.fitness).disabled(clean.isEmpty || stop != nil)
        }
        .onAppear { if !isLoaded { text = model.data.planDraft.wish; isLoaded = true } }
        .onChange(of: text) { _, new in
            if new.count > PlanDraft.longestWish { text = String(new.prefix(PlanDraft.longestWish)) }
            stop = nil
        }
        .task(id: text) { if isLoaded, (try? await Task.sleep(for: .milliseconds(400))) != nil { keep() } }
        .onDisappear(perform: keep)
    }

    /// Getipptes geht auch beim Wegwischen nicht verloren.
    private func keep() { if isLoaded, model.data.planDraft.result != nil, model.data.planDraft.wish != text { model.changePlanDraft { $0.wish = text } } }

    private func check() {
        stop = nil
        RegelCoach.routeWish(clean, model: model, app: { priority, _ in stop = .urgent(priority) }, coach: { _ in })
        if stop == nil, PlanOrder.staysHere(clean) { stop = .held }
        guard stop == nil else { return }
        keep(); send(); dismiss()
    }

    /// Der Hinweis auf die 112, der im Zweifel neben dem Vorschlag steht.
    static func hint(_ wish: String, model: AppModel) -> String? {
        var hint: String?
        RegelCoach.routeWish(wish, model: model, app: { _, _ in }, coach: { hint = $0 })
        return hint
    }

    @ViewBuilder private func answer(_ stop: Stop) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            switch stop {
            case .urgent(let priority) where priority.isEmergency:
                let text = RegelCoach.answer(priority).text
                Notrufblock(note: nil, calls: HelpLine.offered(note: nil, ownAnswer: text), main: RegelCoach.mainLines(priority, for: clean, model: model))
                AntwortText(text)
            case .urgent, .held:
                Text.ganz("Darin steht etwas, das auf deinem iPhone bleibt, zum Beispiel zu Zyklus, Blutwerten oder deinem Wecker. Schreib deinen Wunsch ohne diese Angabe.")
                    .font(.subheadline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ideas: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 0) { ForEach(Self.ideas, id: \.self) { row in HStack(spacing: Theme.Space.s) { ForEach(row, id: \.self, content: idea) } } }
            VStack(alignment: .leading, spacing: 0) { ForEach(Self.ideas.flatMap { $0 }, id: \.self, content: idea) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func idea(_ title: String) -> some View {
        Button { text = clean.isEmpty ? title : clean.hasSuffix(title) ? clean : "\(clean.hasSuffix(".") ? clean : clean + ".") \(title)" } label: { PlanKapsel(title: title, isOn: false) }.buttonStyle(.tap)
    }
}

/// Kapsel zum Antippen, zu sehen sind 36 Punkt.
struct PlanKapsel: View {
    let title: String, isOn: Bool
    var body: some View {
        Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? Theme.onAccent : Theme.Fitness.bright)
            .padding(.horizontal, 15).padding(.vertical, 6).frame(minHeight: 36).background(isOn ? Theme.selected : Theme.Fitness.chip, in: .capsule).tapArea()
    }
}
