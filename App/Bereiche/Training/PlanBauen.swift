import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

// „Plan erstellen“: Weg wählen, Fragen, Vorschau, Start. Bis dahin ist es ein Entwurf (`PlanDraft`), der Schließen, Fehler und Neustart übersteht.

/// Wie „Plan erstellen“ aufgeht.
enum PlanWeg: String, Identifiable {
    case create, templates
    var id: String { rawValue }
}

/// Knopf zu „Plan erstellen“. Was aufgeht, zeigt `planWeg(_:)` an der Seite.
struct PlanNeuKnopf<Title: View>: View {
    @Binding var way: PlanWeg?
    @ViewBuilder let title: () -> Title
    // Haptik: der Stil, den die Seite setzt
    var body: some View { Button { way = .create } label: { title() } }
}

extension View {
    /// Öffnet „Plan erstellen“ und danach die Seite des Plans, der gestartet ist.
    func planWeg(_ way: Binding<PlanWeg?>) -> some View { modifier(PlanWegZiel(way: way)) }
}

private struct PlanWegZiel: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var way: PlanWeg?
    @State private var started: UUID?
    @State private var shown: UUID?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $shown) { PlanDetailView(planID: $0) }
            .sheet(item: $way, onDismiss: { shown = started; started = nil }) { way in
                PlanBauen(way: way, hasDraft: model.data.planDraft.result != nil) { started = $0 }
            }
    }
}

extension AppModel {
    func changePlanDraft(_ change: (inout PlanDraft) -> Void) { update(\.planDraft, recompute: false, change) }
}

enum PlanSchritt: Hashable {
    case aim, days, time, gear, making, preview, changing, proposal, templates, own, edit
    #if DEBUG
    /// Nur in Bedientests und Bildern: Erfundene Trainings gehen auch dort nicht hinaus.
    case unavailable
    #endif
}

struct PlanBauen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let started: (UUID) -> Void
    @State private var path: [PlanSchritt]
    /// Antwort auf „Mit KI ändern“, bis jemand sie übernimmt.
    @State private var proposal: PlanBuild?
    @State private var asksConsent = false
    /// Wie es nach Zustimmung und Einladungscode weitergeht.
    @State private var afterConsent: (() -> Void)?

    init(way: PlanWeg, hasDraft: Bool, started: @escaping (UUID) -> Void) {
        self.started = started
        _path = State(initialValue: hasDraft ? [.preview] : way == .templates ? [.templates] : [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            PlanWegWahl(ai: ServerZugang.shared.isConfigured || model.isServerBlocked ? { withAI { go(.aim) } } : nil, template: { go(.templates) }, own: { go(.own) })
                .navigationDestination(for: PlanSchritt.self) { step in page(step) }
        }
        // Mitten im Entstehen führt nur das X hinaus, sonst bräche ein Wischen den Auftrag unbemerkt ab. Ein Vorschlag wäre danach weg, obwohl er schon Kontingent gekostet hat.
        .interactiveDismissDisabled([.making, .changing, .proposal].contains(path.last))
        .sheet(isPresented: $asksConsent, onDismiss: { let next = afterConsent; afterConsent = nil; if ServerZugang.shared.mayMakePlan { next?() } }) { ClaudeEinrichtung(isForPlan: true) }
    }

    /// Der zweite Tipp eines Doppeltipps legte dieselbe Seite sonst noch einmal darauf.
    private func go(_ step: PlanSchritt) { if path.last != step { path.append(step) } }
    private func back() { if !path.isEmpty { path.removeLast() } }

    /// Erst wenn Claude antworten kann, geht es weiter.
    private func withAI(_ next: @escaping () -> Void) {
        #if DEBUG
        if model.isServerBlocked { go(.unavailable); return }
        #endif
        if ServerZugang.shared.mayMakePlan { next() } else { afterConsent = next; asksConsent = true }
    }

    @ViewBuilder private func page(_ step: PlanSchritt) -> some View {
        switch step {
        case .aim: PlanZielFrage { go(.days) }
        case .days: PlanTageFrage { go(.time) }
        case .time: PlanZeitFrage { go(.gear) }
        case .gear: PlanGeraeteFrage { go(.making) }
        case .making:
            PlanEntstehung(changes: nil, done: { build in
                model.changePlanDraft { $0.show(build, from: .assistant) }
                path = [.preview]
            }, back: back, template: { path = [.templates] })
        case .changing:
            if let build = model.data.planDraft.result {
                PlanEntstehung(changes: build, done: { proposal = $0; path = path.dropLast() + [.proposal] }, back: back, template: nil)
            }
        case .preview:
            PlanEntwurfSeite(withAI: withAI, ask: { go(.changing) }, edit: { if path.dropLast().last == .own { back() } else { go(.edit) } }, leave: leave, close: { id in if let id { started(id) }; dismiss() })
        case .proposal:
            if let proposal {
                PlanVorschlagSeite(build: proposal, take: { model.changePlanDraft { $0.adopt(proposal) }; back() }, keep: back)
            }
        case .templates:
            PlanVorlagenListe { build in model.changePlanDraft { $0.show(build, from: .template) }; go(.preview) }
        case .own:
            PlanSelbst(isDraft: false, show: { if let own = model.data.planDraft.own { model.changePlanDraft { $0.show(own, from: .own) }; go(.preview) } }, back: back)
        case .edit: PlanSelbst(isDraft: true, show: back, back: back)
        #if DEBUG
        case .unavailable: unavailable
        #endif
        }
    }

    /// Eine unveränderte Vorlage ist nichts, was verloren gehen könnte: zurück zu den anderen.
    private func leave() {
        path = [.templates]
        model.changePlanDraft { $0.finish() }
    }

    #if DEBUG
    private var unavailable: some View {
        let hasDraft = path.contains(.preview)
        return PlanMeldung(symbol: "sparkles", title: "Nur mit eigenen Daten", text: "Ein Plan mit KI richtet sich nach deinen eigenen Trainings.") {
            if hasDraft { Button(ganz: "Zurück zum Entwurf", action: back).buttonStyle(.fitness) } else { Button(ganz: "Vorlage nehmen") { path = [.templates] }.buttonStyle(.fitness) }
        }
        .planAbbruch("Zurück", action: back)
    }
    #endif
}

// MARK: Bausteine der Seiten

extension View {
    /// X oben links statt des Pfeils, dort, wo Zurück etwas anderes tut als eine Seite zurückzugehen.
    func planAbbruch(_ title: String, action: @escaping () -> Void) -> some View {
        navigationBarBackButtonHidden().navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(title, systemImage: "xmark") { Haptic.tap.play(); action() } } }
    }

    /// Derselbe Rand wie `planRand`, für einen einzelnen Knopf.
    func planLeiste() -> some View { padding(planRand) }
}

/// Rand der Knöpfe, die unten fest stehen.
var planRand: EdgeInsets { EdgeInsets(top: Theme.Space.s, leading: 20, bottom: Theme.Space.m, trailing: 20) }

/// Frage groß, darunter ein ruhiger Satz.
struct PlanTitel: View {
    let title: String, detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text.ganz(title).planSchrift(28, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz(detail).font(.callout).foregroundStyle(Theme.Fitness.mid)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.bottom, 11)
    }
}

/// Statt des Plans steht hier, was los ist und wie es weitergeht.
struct PlanMeldung<Actions: View>: View {
    let symbol: String, title: String, text: String
    /// Ton oben auf der Seite.
    var ground = Theme.Plan.build
    /// Bei einem Wunsch, der nach einer Beschwerde klingt.
    var help: String?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PlanMarke(symbol: symbol, sign: Theme.Fitness.bright, fill: Theme.Fitness.group, size: 112).padding(.bottom, Theme.Space.xl)
                Text.ganz(title).planSchrift(26, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz(text).font(.callout).foregroundStyle(Theme.Fitness.mid).padding(.top, 6)
                if let help { Notrufblock(note: help, calls: HelpLine.offered(note: help, ownAnswer: nil)).padding(.top, Theme.Space.xl) }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            .padding(.horizontal, 28).padding(.top, 96).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
        .untenFest(actions(), margins: planRand, spacing: 9, ground: Theme.Plan.build) { _ in }
        .planGrund(ground, to: Theme.Plan.build, reach: 0.4)
    }
}

// MARK: Weg

/// „Wie soll dein Plan entstehen?“
private struct PlanWegWahl: View {
    @Environment(\.dismiss) private var dismiss
    /// `nil`, wenn die App ohne Server gebaut ist.
    let ai: (() -> Void)?, template: () -> Void, own: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                PlanTitel("Wie soll dein Plan entstehen?", "Du kannst später jeden Tag und jede Übung ändern.")
                if let ai {
                    card("Mit KI erstellen", "Vier kurze Fragen, dann ein Vorschlag, der zu deinen Trainings passt.", "sparkles", Theme.Fitness.tint, Theme.Fitness.tint.opacity(0.15), ai)
                }
                card("Vorlage nehmen", "Fertige Pläne, sofort startklar.", "square.grid.2x2", Theme.Plan.sign, Theme.Plan.sign.opacity(0.15), template)
                card("Selbst bauen", "Du legst Tage und Übungen fest.", "pencil", Theme.Fitness.bright, Theme.Fitness.chip, own)
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.xl).padding(.bottom, Theme.Space.xxl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .unterLeisteAusblenden()
        .planGrund(Theme.Plan.build, to: Theme.Plan.build)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { Haptic.tap.play(); dismiss() } } }
    }

    private func card(_ title: String, _ detail: String, _ symbol: String, _ sign: Color, _ fill: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: 14) { PlanMarke(symbol: symbol, sign: sign, fill: fill, size: 48) } content: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(title).font(.headline).foregroundStyle(Theme.text)
                        Text.ganz(detail).font(.subheadline).foregroundStyle(Theme.Fitness.mid)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                FitnessPfeil()
            }
            .frame(minHeight: 50).fitnessCard(padding: 14)
        }
        .buttonStyle(.card)
    }
}
