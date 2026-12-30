import LichtstandKit
import LichtstandUI
import SwiftUI

/// Der gemeinsame Sekundentakt aller Uhren eines Trainings, ausgerichtet an seinem Beginn.
struct KraftTakt<Content: View>: View {
    let start: Date
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        #if DEBUG
        if Pruefansicht.holdsClock { content(start) } else { clock }
        #else
        clock
        #endif
    }
    private var clock: some View { TimelineView(.periodic(from: start, by: 1)) { context in content(context.date) } }
}

/// Einzeiliger Name, der am Rand weich ausläuft statt mit „…“ zu enden.
struct KraftEineZeile: View {
    let text: String
    var body: some View {
        Text(text).lineLimit(1).fixedSize()
            // Mit `minWidth` nimmt der Rahmen die angebotene Breite statt der des Textes.
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 22)
                }
            }
    }
}

/// Oben auf der Trainingsseite: Dauer und Name, „Fertig“ und das Menü. Bleibt beim Rollen stehen.
struct KraftKopf<Actions: View>: View {
    let control: KraftSteuerung, finish: () -> Void
    /// Das Menü „…“.
    @ViewBuilder let menu: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                clock
                KraftEineZeile(text: control.session.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            // Links von „Fertig“ ist Platz für einen weiteren Knopf in der Größe des Menüs.
            Button(action: finish) {
                Text("Fertig").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.finishText).lineLimit(1).fixedSize()
                    .padding(.horizontal, 19).frame(minHeight: 41).background(Theme.Fitness.finish, in: .capsule)
                    .overlay { Capsule().strokeBorder(Theme.Fitness.rim, lineWidth: 1) }
                    .tapArea()
            }
            .buttonStyle(.tap).accessibilityHint("Beendet das Training")
            menu().padding(.horizontal, -1.5)
        }
        .padding(.leading, 20).padding(.trailing, 20).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xs)
        // Größer nähme der Kopf auf einem kleinen iPhone den Übungen den Platz.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var clock: some View {
        KraftTakt(start: control.clockStart) { now in
            let seconds = control.activeSeconds(at: now)
            Text(TrainingText.running(seconds)).lineLimit(1).minimumScaleFactor(0.6).scaledFigure(31, relativeTo: .title)
                .foregroundStyle(control.isPaused ? Theme.textSoft : Theme.text)
                .accessibilityLabel(control.isPaused ? "Dauer, pausiert" : "Dauer").accessibilityValue(TrainingText.spokenTime(seconds)).accessibilityAddTraits(.updatesFrequently)
        }
    }
}
