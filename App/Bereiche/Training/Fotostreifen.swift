import LichtstandKit
import LichtstandUI
import SwiftUI

/// Geteilte Bilder und Fotos eines Trainings als Streifen, der am rechten Rand weiterläuft. Ohne Fotos eine Zeile, um das erste dazuzunehmen.
/// Gehört in eine Seite mit dem Rand `Theme.Space.l`. Liest und öffnet alles selbst, die Seite gibt nur das Training hinein.
struct Fotostreifen: View {
    let session: StrengthSession
    @Environment(AppModel.self) private var model
    @State private var photos = Trainingsfotos.shared
    @State private var shown: StoredPhoto?
    @State private var showsAll = false

    var body: some View {
        let list = photos.all(of: session.id)
        Group { if list.isEmpty { empty } else { strip(list) } }
            .onAppear { photos.load(session.id, model) }
            .fullScreenCover(item: $shown) { FotoGross(training: session.id, first: $0) }
            .sheet(isPresented: $showsAll) { TrainingsfotosSeite(training: session.id) }
    }

    private func strip(_ list: [StoredPhoto]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 9) {
                ForEach(list.filter(\.isShared)) { picture in
                    Button { shown = picture } label: {
                        FotoBild(photo: picture, side: 800, alignment: .bottom).frame(width: 130, height: 146).background(Theme.Fitness.picture).overlay(alignment: .topLeading) { badge.padding(8) }
                            .clipShape(.rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
                    }
                    .buttonStyle(.card).accessibilityLabel("Geteiltes Bild von \(TrainingText.fotoTime(picture.date, in: session))")
                }
                ForEach(list.filter { !$0.isShared }) { photo in
                    Button { shown = photo } label: { FotoBild(photo: photo, side: 500).frame(width: 96, height: 146).clipShape(.rect(cornerRadius: 22, style: .continuous)).contentShape(.rect) }
                        .buttonStyle(.card).accessibilityLabel("Foto von \(TrainingText.fotoTime(photo.date, in: session))").accessibilityHint(model.fotoTitle(photo, in: session))
                }
                Button { showsAll = true } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.Fitness.bright).frame(width: 60, height: 146).modifier(GestrichelterRand(radius: 22))
                }
                .buttonStyle(.card).accessibilityLabel("Foto hinzufügen")
            }
            .padding(.horizontal, Theme.Space.l)
        }
        .scrollIndicators(.hidden).padding(.horizontal, -Theme.Space.l)
    }

    private var badge: some View {
        HStack(spacing: 4) {
            Image(systemName: "square.and.arrow.up").font(.system(size: 10, weight: .semibold))
            Text("Geteiltes Bild").lineLimit(1).fixedSize().font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Theme.text).padding(.horizontal, 8).frame(height: 23).background(Theme.Fitness.cameraGlass, in: .capsule)
    }

    private var empty: some View {
        Button { showsAll = true } label: {
            FitnessKnopfText("Foto hinzufügen", symbol: "camera").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.bright)
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 56).modifier(GestrichelterRand(radius: 24))
        }
        .buttonStyle(.card)
    }
}

/// Heller gestrichelter Rand: Hier ist noch Platz für etwas.
struct GestrichelterRand: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.overlay { shape.strokeBorder(Theme.Fitness.grip, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }.contentShape(shape)
    }
}
