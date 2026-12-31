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
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 26)
                }
            }
    }
}

/// Oben auf der Trainingsseite: Griff, Dauer und Name, „Fertig“ und das Menü. Bleibt beim Rollen stehen.
struct KraftKopf<Actions: View>: View {
    /// `photos`: wie viele Fotos das Training schon hat. `shoot`: der Knopf dafür.
    let control: KraftSteuerung, photos: Int, minimize: () -> Void, shoot: () -> Void, finish: () -> Void
    /// Das Menü „…“.
    @ViewBuilder let menu: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            grip
            HStack(alignment: .center, spacing: 9) {
                VStack(alignment: .leading, spacing: 0) {
                    clock
                    KraftEineZeile(text: control.isPaused ? "Pausiert · \(control.session.title)" : control.session.title)
                        .font(.subheadline.weight(.medium)).foregroundStyle(control.isPaused ? Theme.Fitness.bright : Theme.Fitness.soft)
                }
                camera.padding(.horizontal, -1)
                Button(action: finish) {
                    Text("Fertig").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.finishText).lineLimit(1).fixedSize()
                        .padding(.horizontal, 18).frame(minHeight: 44).background(Theme.Fitness.finish, in: .capsule).tapArea()
                }
                .buttonStyle(.tap).accessibilityHint("Beendet das Training")
                menu().padding(.horizontal, -1)
            }
            .padding(.leading, 20).padding(.trailing, Theme.Space.l)
        }
        .padding(.bottom, Theme.Space.xs).contentShape(.rect)
        // Größer nähme der Kopf auf einem kleinen iPhone den Übungen den Platz.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var camera: some View {
        Button(action: shoot) {
            FitnessKreis("camera")
                .overlay(alignment: .topTrailing) {
                    if photos > 0 {
                        Text(photos, format: .number).lineLimit(1).fixedSize().font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.Fitness.onSign)
                            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(Theme.Fitness.notice, in: .capsule).offset(x: 2, y: -3)
                    }
                }
        }
        .buttonStyle(.tap).accessibilityLabel("Foto aufnehmen").accessibilityValue(photos > 0 ? TrainingText.count(photos, "Foto", "Fotos") : "")
    }

    /// Die Tippfläche ragt in den Kopf hinein, der Kopf selbst liegt darüber.
    private var grip: some View {
        Button(action: minimize) {
            Capsule().fill(Theme.Fitness.grip).frame(width: 38, height: 5).padding(.top, 6).frame(width: 76).tapArea(alignment: .top)
        }
        .buttonStyle(.tap).accessibilityLabel("Training verkleinern").padding(.bottom, -20)
    }

    private var clock: some View {
        KraftTakt(start: control.clockStart) { now in
            let seconds = control.activeSeconds(at: now)
            Text(TrainingText.running(seconds)).lineLimit(1).minimumScaleFactor(0.6).scaledFigure(31, relativeTo: .title)
                .foregroundStyle(control.isPaused ? Theme.Fitness.mid : Theme.text)
                .accessibilityLabel(control.isPaused ? "Dauer, pausiert" : "Dauer").accessibilityValue(TrainingText.spokenTime(seconds)).accessibilityAddTraits(.updatesFrequently)
        }
    }
}
