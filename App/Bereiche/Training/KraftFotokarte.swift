import LichtstandKit
import LichtstandUI
import SwiftUI

/// Fotos im Abschluss: ansehen, ein Abschlussfoto machen und das Training teilen. Liest und öffnet alles selbst.
struct KraftFotokarte: View {
    let session: StrengthSession
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var photos = Trainingsfotos.shared
    @State private var sharing: Ziel?
    @State private var shown: StoredPhoto?
    @State private var showsCamera = false
    @State private var showsPhotos = false
    /// Gewählt, solange Kamera oder Fotoseite noch offen sind. Geteilt wird, sobald sie zu sind.
    @State private var chosen: StoredPhoto?

    /// `photo`: `nil` beginnt mit dem neuesten Foto.
    private struct Ziel: Identifiable { let id = UUID(), photo: StoredPhoto? }

    var body: some View {
        let list = photos.all(of: session.id), isWide = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Theme.Space.s) {
                Text.ganz("Fotos").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { sharing = Ziel(photo: nil) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                        Text("Teilen").lineLimit(1).fixedSize().font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Theme.text).padding(.horizontal, 13).frame(minHeight: 30).background(Theme.Fitness.chip, in: .capsule).tapArea()
                }
                .buttonStyle(.tap)
            }
            if list.count < 3, !isWide {
                HStack(spacing: Theme.Space.s) { ForEach(list) { tile($0) }; camera }
            } else {
                VStack(spacing: Theme.Space.s) {
                    if !list.isEmpty {
                        ScrollView(.horizontal) { HStack(spacing: Theme.Space.s) { ForEach(list) { tile($0) } }.padding(.horizontal, Theme.Space.l) }
                            .scrollIndicators(.hidden).padding(.horizontal, -Theme.Space.l)
                    }
                    camera
                }
            }
        }
        .padding(.top, -7).fitnessCard()
        .onAppear { photos.load(session.id, model) }
        .sheet(item: $sharing) { TeilenSeite(session: session, first: $0.photo) }
        .fullScreenCover(item: $shown) { FotoGross(training: session.id, first: $0) }
        .fullScreenCover(isPresented: $showsCamera, onDismiss: shareChosen) { AbschlussKamera(session: session) { if showsCamera { chosen = $0 } } }
        .sheet(isPresented: $showsPhotos, onDismiss: shareChosen) { TrainingsfotosSeite(training: session.id) { photo in chosen = photo; showsPhotos = false } }
    }

    /// Mit zehn Fotos passt keins mehr dazu, dann stehen die vorhandenen zur Wahl.
    private func open() {
        // Geteilt wird nur, was die Person ab jetzt wählt.
        chosen = nil
        if photos.photos(of: session.id).count < Trainingsfotos.most { showsCamera = true } else { showsPhotos = true }
    }

    private func shareChosen() {
        guard let photo = chosen else { return }
        chosen = nil; sharing = Ziel(photo: photo)
    }

    private func tile(_ photo: StoredPhoto) -> some View {
        Button { shown = photo } label: {
            FotoBild(photo: photo, side: 300, alignment: photo.isShared ? .bottom : .center).frame(width: 70, height: 88).background(Theme.Fitness.picture)
                .overlay(alignment: .topLeading) {
                    if photo.isShared { Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text).shadow(color: Theme.Fitness.textShade, radius: 4).padding(8) }
                }
                .clipShape(.rect(cornerRadius: 16, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(.card).accessibilityLabel("\(photo.isShared ? "Geteiltes Bild" : "Foto") von \(TrainingText.fotoTime(photo.date, in: session))")
    }

    private var camera: some View {
        Button(action: open) {
            FitnessKnopfText("Abschlussfoto", symbol: "camera").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 88).modifier(GestrichelterRand(radius: 16))
        }
        .buttonStyle(.card)
    }
}

/// Die Kamera nach dem Training: Der Text liegt schon über dem Bild, und nach dem Auslösen geht es ohne Rückfrage weiter.
/// `done` bekommt das neue Foto oder eines, das die Person aus den vorhandenen wählt. Danach schließt die Seite.
/// Wer sie gleich nach dem Auslösen schließt, behält das Foto am Training. Gewählt ist es dann nicht, `done` kommt nicht mehr.
struct AbschlussKamera: View {
    let session: StrengthSession, done: (StoredPhoto) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var photos = Trainingsfotos.shared
    @State private var showsPhotos = false
    @State private var chosen: StoredPhoto?
    @State private var page = Seitenstand()

    init(session: StrengthSession, done: @escaping (StoredPhoto) -> Void) { self.session = session; self.done = done }

    var body: some View {
        let facts = model.shareFacts(session)
        FotoAufnahme(note: "Kommt zu „\(session.title)“.", openPhotos: { showsPhotos = true }, isCovered: showsPhotos, keepsAtOnce: true, page: page, overlay: AnyView(text(facts))) {
            if let line = facts.summary {
                FotoKapsel {
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Fitness.doneText).accessibilityHidden(true)
                        Text(line).lineLimit(1).monospacedDigit()
                    }
                }
            }
        } keep: { photo, date, moment in
            let stored = try await photos.add(photo, to: session.id, date: date, model, since: moment)
            if page.isSeen { done(stored) }
        }
        // Die Fotoseite geht nur auf, wenn gerade nichts gesichert wird, sie verdeckt also keinen Grund.
        .modifier(Seitenmelder(page: page, isCovered: false))
        .sheet(isPresented: $showsPhotos, onDismiss: { if let chosen { done(chosen); dismiss() } }) {
            TrainingsfotosSeite(training: session.id, isAboveCamera: true) { photo in chosen = photo; showsPhotos = false }
        }
    }

    private func text(_ facts: ShareFacts) -> some View {
        TeilUnten(content: ShareContent(facts, overlay: .quiet)).modifier(TeilSchrift()).padding(.horizontal, 26)
    }
}
