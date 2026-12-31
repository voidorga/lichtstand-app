import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Foto ganz groß, daneben die übrigen des Trainings zum Durchblättern.
struct FotoGross: View {
    static let removeText = "Es verschwindet nur aus diesem Training. Bilder, die du gesichert oder geteilt hast, bleiben."

    let training: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var photos = Trainingsfotos.shared
    @State private var chosen: UUID
    @State private var asksRemove = false
    @State private var problem: String?
    @State private var saving = Fotosicherung()
    @State private var page = Seitenstand()
    @State private var sharing: StrengthSession?

    init(training: UUID, first: StoredPhoto) { self.training = training; _chosen = State(initialValue: first.id) }

    private var list: [StoredPhoto] { photos.all(of: training) }
    private var current: StoredPhoto? { list.first { $0.id == chosen } }
    /// Teilen lässt sich erst ein beendetes Training.
    private var finished: StrengthSession? { model.fotoSession(training).flatMap { $0.end == nil ? nil : $0 } }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            head
            TabView(selection: $chosen) {
                ForEach(list) { photo in
                    FotoBild(photo: photo, side: 2048, isWhole: true, corner: photo.isShared ? 26 : 0).accessibilityHidden(false).accessibilityElement().accessibilityLabel(name(photo)).accessibilityAddTraits(.isImage).tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            if saving.isLate(on: page) { FotoFehlerzeile(text: Fotosicherung.lateText).padding(.horizontal, 20) }
            if let problem { FotoFehlerzeile(text: problem).padding(.horizontal, 20) }
            VStack(spacing: Theme.Space.l) {
                if list.count > 1 { thumbnails }
                actions
            }
            .overlay(alignment: .top) { FotosicherungMeldung(saving: saving).offset(y: -58) }
        }
        .background { Theme.Fitness.camera.ignoresSafeArea() }.umbruchwache()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .modifier(FotosicherungFrage(saving: saving))
        .modifier(Seitenmelder(page: page, isCovered: sharing != nil || asksRemove))
        .sheet(item: $sharing) { TeilenSeite(session: $0, first: current.flatMap { $0.isShared ? nil : $0 }) }
        .rueckfrage(current?.isShared == true ? "Bild löschen?" : "Foto löschen?", isPresented: $asksRemove) {
            Button(current?.isShared == true ? "Bild löschen" : "Foto löschen", role: .destructive) { Haptic.tap.play(); remove() }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksRemove = false }
        } message: { Text(Self.removeText) }
    }

    private var head: some View {
        let session = model.fotoSession(training)
        return HStack(alignment: .center, spacing: Theme.Space.s) {
            Button { dismiss() } label: { FotoKnopf("xmark", fill: Theme.Fitness.glass) }.buttonStyle(.tap).accessibilityLabel("Schließen")
            VStack(spacing: 1) {
                if let current {
                    Text.ganz(current.isShared ? "Geteiltes Bild" : model.fotoTitle(current, in: session)).font(.headline).foregroundStyle(Theme.text)
                    Text("\(current.date.formatted(Date.FormatStyle(locale: TrainingText.german).day().month(.wide))), \(Format.time(current.date))").lineLimit(1).font(.footnote).foregroundStyle(Theme.Fitness.soft)
                }
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            Color.clear.frame(width: 46, height: 46).accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.xs)
    }

    private var thumbnails: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(list) { photo in
                        let isOn = photo.id == chosen, shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        Button { chosen = photo.id } label: {
                            FotoBild(photo: photo, side: 200).frame(width: 44, height: 56).background(Theme.Fitness.picture).overlay {
                                if photo.isShared { Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).shadow(color: Theme.Fitness.textShade, radius: 4) }
                            }
                            .clipShape(shape).opacity(isOn ? 1 : 0.6)
                                .overlay { if isOn { shape.strokeBorder(Theme.text, lineWidth: 2) } }.contentShape(shape)
                        }
                        .buttonStyle(.tap(.select)).accessibilityLabel(name(photo)).accessibilityAddTraits(isOn ? .isSelected : []).id(photo.id)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment)
            .onChange(of: chosen, initial: true) { reader.scrollTo(chosen) }
        }
        .frame(height: 56)
    }

    private var actions: some View {
        HStack(spacing: 9) {
            if let finished {
                let isShared = current?.isShared == true
                Button { sharing = finished } label: { FitnessKnopfText(isShared ? "Nochmal teilen" : "Teilen", symbol: "square.and.arrow.up") }.buttonStyle(.fitness(.second)).layoutPriority(isShared ? 1 : 0)
                save(.second)
            } else { save(.main) }
            Button { asksRemove = true } label: {
                Image(systemName: "trash").font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.Fitness.danger).frame(width: 54, height: 54)
                    .background(Theme.Fitness.second.opacity(0.91), in: .circle).overlay { Circle().strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }.contentShape(.circle)
            }
            .buttonStyle(.tap).accessibilityLabel(current?.isShared == true ? "Bild löschen" : "Foto löschen")
        }
        .padding(.horizontal, 20).padding(.bottom, Theme.Space.s)
    }

    private func save(_ kind: FitnessButtonStyle.Kind) -> some View {
        Button { if let current { Task { await saving.save(current, on: page, model) } } } label: { FitnessKnopfText("Sichern", symbol: "square.and.arrow.down") }.buttonStyle(.fitness(kind)).disabled(saving.isBusy)
    }

    private func name(_ photo: StoredPhoto) -> String { "\(photo.isShared ? "Geteiltes Bild" : "Foto") von \(TrainingText.fotoTime(photo.date, in: model.fotoSession(training)))" }

    /// Danach steht das nächste da, nach dem letzten schließt die Seite.
    private func remove() {
        guard let current, let place = list.firstIndex(of: current) else { return }
        do {
            try photos.remove(current, of: training, model)
            problem = nil
            let left = list
            if left.isEmpty { Task { await Rueckfragen.closed(); dismiss() } } else { chosen = left[min(place, left.count - 1)].id }
        } catch {
            Haptic.warning.play()
            problem = (error as? FotoFehler ?? .notRemoved).localizedDescription
        }
    }
}
