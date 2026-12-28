import LichtstandKit
import LichtstandUI
import SwiftUI

/// Zwei kurze Fragen zu Rauchen und Alkohol, danach erscheint das biologische Alter. Kommt einmal von selbst und lässt sich später wieder öffnen.
/// Was das Journal schon weiß, fragt sie nicht noch einmal.
struct AltersEinrichtung: View {
    enum Purpose: String, Identifiable { case first, edit; var id: String { rawValue } }
    private enum Step: Hashable { case welcome, smoking, drinking, reveal }

    let purpose: Purpose
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var place = 0
    @State private var steps: [Step] = []
    @State private var draft = AntwortEntwurf()
    /// Nur was mit „Weiter“ oder „Keine Angabe“ abgeschlossen ist. „X“ sichert keine halb beantwortete Frage.
    @State private var confirmed = Lifestyle()
    @State private var isReady = false
    /// 0: verhüllt, 1: ganz zu sehen.
    @State private var shown = 0.0
    /// Die Animation läuft, Wischen und Tippen ändern nichts mehr.
    @State private var isRevealing = false
    @State private var isRevealed = false
    private var known: KnownHabits { KnownHabits(model.data.journal, today: model.day) }

    private var step: Step { steps.indices.contains(place) ? steps[place] : .welcome }

    var body: some View {
        VStack(spacing: 0) {
            header
            page.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .untenFest { buttons.padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.l) }
        .background { BioHimmel().ignoresSafeArea() }
        .umbruchwache()
        .haptic(.success, trigger: isRevealed) { _, new in new }
        .onAppear(perform: prepare)
    }

    private func prepare() {
        guard steps.isEmpty else { return }
        draft = AntwortEntwurf(model.data.profile.lifestyle)
        confirmed = model.data.profile.lifestyle ?? Lifestyle()
        let known = known
        switch purpose {
        case .first: steps = [.welcome] + (known.asksSmoking ? [.smoking] : []) + (known.asksDrinking ? [.drinking] : []) + [.reveal]
        case .edit: steps = [.smoking, .drinking]
        }
    }

    // MARK: Kopf

    private var header: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).frame(width: 38, height: 38).background(Theme.cardStrong, in: .circle).tapSquare()
            }
            .buttonStyle(.tap).accessibilityLabel(purpose == .first && step != .reveal ? "Überspringen" : "Schließen")
            Spacer()
        }
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s)
    }

    // MARK: Seiten

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: welcome
        case .smoking: FrageRauchen(draft: $draft, hasJournal: known.cigarettes != nil)
        case .drinking: FrageAlkohol(draft: $draft, hasJournal: known.drinks != nil)
        case .reveal: reveal
        }
    }

    private var welcome: some View {
        FrageSeite(title: "Dein biologisches Alter", text: steps.count > 2 ? "Beantworte kurz, was deine Uhr nicht messen kann. Danach siehst du dein Ergebnis." : "Dein Journal weiß schon alles Nötige. Gleich siehst du dein Ergebnis.") {
            IconRing("hourglass", color: Theme.accent, parts: [.init(Theme.accent, 0.72)]).frame(width: 148, height: 148).padding(.vertical, Theme.Space.xl)
            Label(ganz: "Deine Antworten bleiben in der App. Claude und verbundene KIs bekommen sie nie.", systemImage: "lock.fill")
                .labelStyle(ZeichenUeberText()).font(.subheadline).foregroundStyle(Theme.textSoft).glassCard()
        }
    }

    @ViewBuilder private var reveal: some View {
        if isReady, let report = model.output.bioAge {
            AltersEnthuellung(progress: shown, report: report, trust: model.trust(in: report))
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 8).onChanged { drag in
                    if !isRevealing { shown = min(max(drag.translation.height / 220, 0), 0.9) }
                }.onEnded { _ in if isRevealing { return }; if shown > 0.35 { finishReveal() } else { withAnimation(.smooth) { shown = 0 } } })
        } else {
            VStack(spacing: Theme.Space.m) {
                Spacer()
                ProgressView().controlSize(.large).tint(Theme.accent)
                Text.ganz("Dein Alter wird berechnet").font(.title2.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                Spacer()
            }
            .padding(.horizontal, Theme.Space.xl)
            .task { await calculate() }
        }
    }

    // MARK: Knöpfe

    @ViewBuilder private var buttons: some View {
        switch step {
        case .welcome: Button(ganz: "Weiter") { go(1) }.buttonStyle(.main)
        case .smoking: questionButtons(isAnswered: draft.smokes != nil) { draft.smokes = nil }
        case .drinking: questionButtons(isAnswered: draft.drinks != nil) { draft.drinks = nil }
        case .reveal:
            if isRevealed { Button(ganz: "Fertig") { dismiss() }.buttonStyle(.main) }
            else if isReady { Button(ganz: "Alter zeigen") { finishReveal() }.buttonStyle(.main).disabled(isRevealing) }
        }
    }

    private func questionButtons(isAnswered: Bool, skip: @escaping () -> Void) -> some View {
        VStack(spacing: Theme.Space.xs) {
            Button(ganz: isLastQuestion && purpose == .edit ? "Sichern" : "Weiter") { next() }.buttonStyle(.main).disabled(!isAnswered)
            HStack(spacing: Theme.Space.xl) {
                if place > 0 { Button { go(-1) } label: { Text.ganz("Zurück") }.buttonStyle(TextButtonStyle()) }
                Button { skip(); next() } label: { Text.ganz("Keine Angabe") }.buttonStyle(TextButtonStyle())
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
        }
    }

    private var isLastQuestion: Bool { place == (steps.lastIndex { $0 == .smoking || $0 == .drinking } ?? 0) }

    private func next() {
        switch step {
        case .smoking: confirmed.smoking = draft.answers.smoking
        case .drinking: confirmed.drinking = draft.answers.drinking
        case .welcome, .reveal: break
        }
        if isLastQuestion { save() }
        if isLastQuestion, purpose == .edit { dismiss() } else { go(1) }
    }

    private func go(_ way: Int) {
        let new = min(max(place + way, 0), steps.count - 1)
        if reduceMotion { place = new } else { withAnimation(.smooth(duration: 0.35)) { place = new } }
    }

    private func close() {
        // Beim ersten Mal bleibt, was mit „Weiter“ bestätigt ist, und die App fragt nicht noch einmal. Beim Ändern gilt nur „Sichern“.
        if purpose == .first, model.data.profile.lifestyle?.isDone != true { save() }
        dismiss()
    }

    private func save() {
        confirmed.isDone = true
        model.update(\.profile) { $0.lifestyle = confirmed }
    }

    /// Wartet, bis die Antworten eingerechnet sind.
    private func calculate() async {
        // Ohne offene Frage ist noch nichts gesichert.
        if model.data.profile.lifestyle?.isDone != true { save() }
        guard (try? await model.settled()) != nil else { return }
        // Ohne Bericht gibt es nichts zu zeigen, die Seite dahinter sagt, was fehlt.
        if model.output.bioAge == nil { dismiss() } else { isReady = true }
    }

    private func finishReveal() {
        guard !isRevealing else { return }
        isRevealing = true
        if reduceMotion { shown = 1; announce() } else {
            withAnimation(.easeInOut(duration: 1.6)) { shown = 1 } completion: { announce() }
        }
    }

    private func announce() {
        isRevealed = true
        guard let report = model.output.bioAge else { return }
        AccessibilityNotification.Announcement("Dein biologisches Alter: \(Format.number(report.biological, digits: 1)). \(AltersText.sentence(report.delta))").post()
    }
}

// MARK: Enthüllung

/// Die Zahl läuft vom Kalenderalter zum biologischen, der Bogen wächst mit, dahinter geht ein Licht auf.
private struct AltersEnthuellung: View, Animatable {
    var progress: Double
    let report: BioAgeReport, trust: BioAgeTrust
    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var age: Double { report.chronological + report.delta * progress }

    var body: some View {
        let veil = CGFloat(1 - progress), size = CGFloat(0.8 + 0.2 * progress)
        ScrollView {
            VStack(spacing: Theme.Space.s) {
                Text.ganz(progress < 1 ? "Dein Ergebnis ist da" : "Dein biologisches Alter").font(.title2.weight(.semibold)).foregroundStyle(Theme.text)
                Text(Format.number(age, digits: 1)).tracking(-2).scaledFigure(84, relativeTo: .largeTitle).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.5)
                    .blur(radius: 22 * veil).opacity(0.35 + 0.65 * progress).scaleEffect(size).offset(y: 40 * veil)
                    .padding(.top, 72)
                    .accessibilityHidden(progress < 1)
                if progress < 1 {
                    Image(systemName: "chevron.compact.down").font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.textSoft).opacity(1 - progress).accessibilityHidden(true)
                } else {
                    Text.ganz(AltersText.sentence(report.delta)).font(.headline).foregroundStyle(AltersText.color(report.delta))
                }
                AltersBogen(chronological: report.chronological, biological: age, settles: report.biological).padding(.top, typeSize.isAccessibilitySize ? 0 : -Theme.Space.xl)
                    .accessibilityHidden(progress < 1)
                Text.ganz(progress < 1 ? "Zieh nach unten oder tippe auf „Alter zeigen“." : "\(Format.percent(trust.value)) Vertrauen, \(trust.word). \(trust.hint(report)).")
                    .font(.subheadline).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xl)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize).scrollDisabled(progress < 1 && !typeSize.isAccessibilitySize)
        .background(alignment: .top) { glow }
        .haptic(.slide, trigger: Int(progress * 14))
    }

    /// Größer als die Seite, damit das Licht unter der Kopfzeile keine Kante bekommt.
    private var glow: some View {
        RadialGradient(colors: [AltersText.color(report.delta).opacity(0.42), .clear], center: .center, startRadius: 0, endRadius: 300)
            .frame(width: 600, height: 600).scaleEffect(0.5 + 0.5 * progress).offset(y: -100).opacity(progress).allowsHitTesting(false).accessibilityHidden(true)
    }
}
