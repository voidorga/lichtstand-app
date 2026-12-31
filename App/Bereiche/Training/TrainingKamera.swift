import LichtstandKit
import LichtstandUI
import SwiftUI

/// Die Aufnahmeseite für ein Training: oben, was dort gerade läuft, unten der Weg zu seinen Fotos. Das Training läuft dahinter unverändert weiter.
struct TrainingKamera: View {
    let training: UUID
    /// Führt zurück zur Fotoseite, von der die Kamera kam. Ohne ihn öffnet sie sich als Blatt darüber.
    var openPhotos: (() -> Void)?
    var kept: (StoredPhoto) -> Void = { _ in }
    @Environment(AppModel.self) private var model
    @State private var photos = Trainingsfotos.shared
    @State private var showsPhotos = false

    var body: some View {
        let session = model.fotoSession(training), generation = model.dataGeneration
        FotoAufnahme(note: note(session?.title), openPhotos: { if let openPhotos { openPhotos() } else { showsPhotos = true } }, isCovered: showsPhotos) {
            if let control = TrainingAblauf.shared.control, control.id == training, !control.isClosed { FotoStand(control: control) } else if let session { FotoKapsel { KraftEineZeile(text: session.title) } }
        } keep: { photo, date in
            kept(try await photos.add(photo, to: training, date: date, model, generation: generation))
        }
        .onAppear { photos.load(training, model) }
        .sheet(isPresented: $showsPhotos) { TrainingsfotosSeite(training: training, isAboveCamera: true) }
    }

    private func note(_ title: String?) -> String {
        let place = title.map { "Kommt zu „\($0)“." } ?? "Kommt zu deinem Training."
        // Mit eingeschalteter Sicherung wäre „nur“ falsch.
        return photos.isBackedUp ? place : "\(place) Nur auf diesem iPhone."
    }
}

extension AppModel {
    /// Das Training zu einem Foto. Läuft es noch, mit dem Stand der Trainingsseite: Der ist neuer als der gesicherte.
    func fotoSession(_ id: UUID) -> StrengthSession? {
        if let control = TrainingAblauf.shared.control, control.id == id, !control.isClosed { return control.session }
        return data.sessions.first { $0.id == id }
    }

    /// Was unter einem Foto steht: „Pause, Bankdrücken“.
    func fotoTitle(_ photo: StoredPhoto, in session: StrengthSession?) -> String {
        switch session?.photoMoment(at: photo.date) {
        case .working(let id)?: exerciseName(id)
        case .resting(let id)?: "Pause, \(exerciseName(id))"
        case .beforeFirstSet?: "Vor dem ersten Satz"
        case .afterLastSet?: "Nach dem letzten Satz"
        case .beforeTraining?: "Vor dem Training"
        case .afterTraining?: "Nach dem Training"
        case .unknown?, nil: "Foto"
        }
    }
}

/// „Pause 01:12“ oben auf der Kamera, im selben Takt wie die Trainingsseite.
private struct FotoStand: View {
    @Environment(AppModel.self) private var model
    let control: KraftSteuerung

    var body: some View {
        KraftTakt(start: control.clockStart) { now in
            FotoKapsel {
                HStack(spacing: Theme.Space.s) {
                    KraftBalken(isWorking: control.stage == .working)
                    Text(line(at: now)).lineLimit(1).monospacedDigit()
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(line(at: now)).accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func line(at now: Date) -> String {
        let words = KraftWorte(control: control, model: model)
        return switch control.stage {
        case .resting: "Pause \(TrainingText.running(words.restLeft(at: now)))"
        case .working: "\(words.setTitle) \(words.setTime(at: now))"
        case .ready: words.setTitle.isEmpty ? control.session.title : words.setTitle
        case .paused: "Pausiert"
        case .allDone: words.name
        }
    }
}

private struct FotoKapsel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        content().font(.callout.weight(.semibold)).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).frame(minHeight: 40).background(Theme.Fitness.cameraGlass, in: .capsule)
    }
}
