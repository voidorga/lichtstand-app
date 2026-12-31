import LichtstandKit
import LichtstandUI
import PhotosUI
import SwiftUI

/// Alle Fotos eines Trainings, während des Trainings und danach dieselbe Seite: ansehen, dazunehmen, sichern und löschen.
struct TrainingsfotosSeite: View {
    let training: UUID
    /// Die Kamera liegt schon darunter. „Aufnehmen“ führt dann zurück statt eine zweite zu öffnen.
    var isAboveCamera = false
    /// Ein Tipp wählt das Foto aus, statt es groß zu zeigen.
    var choose: ((StoredPhoto) -> Void)?
    var body: some View { RisingPage { TrainingsfotosListe(training: training, isAboveCamera: isAboveCamera, choose: choose) }.presentationDragIndicator(.hidden) }
}

private struct TrainingsfotosListe: View {
    let training: UUID, isAboveCamera: Bool, choose: ((StoredPhoto) -> Void)?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var photos = Trainingsfotos.shared
    @State private var picked: [PhotosPickerItem] = []
    @State private var showsPicker = false
    @State private var isReading = false
    @State private var showsCamera = false
    @State private var shown: StoredPhoto?
    @State private var removing: StoredPhoto?
    @State private var problem: String?
    @State private var saving = Fotosicherung()
    @State private var page = Seitenstand()

    private var list: [StoredPhoto] { photos.photos(of: training) }
    private var free: Int { max(0, Trainingsfotos.most - list.count) }

    var body: some View {
        let session = model.fotoSession(training)
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                if saving.isLate(on: page) { FotoFehlerzeile(text: Fotosicherung.lateText) }
                if let problem { FotoFehlerzeile(text: problem) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 18) {
                    ForEach(list) { tile($0, session) }
                    if free > 0 {
                        Button(action: openCamera) { FotoPlatz(title: "Aufnehmen", symbol: "camera") }.buttonStyle(.card)
                        picker
                    }
                }
                ZeichenReihe(spacing: Theme.Space.s) {
                    Image(systemName: "lock").font(.footnote.weight(.medium)).foregroundStyle(Theme.Fitness.soft)
                } content: {
                    Text.ganz(privacy).font(.footnote).foregroundStyle(Theme.Fitness.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl).disabled(isReading)
        }
        .unterLeisteAusblenden().background { Theme.page.ignoresSafeArea() }.umbruchwache()
        .navigationTitle("Fotos").navigationSubtitle(subtitle(session)).navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) { FotosicherungMeldung(saving: saving).padding(.bottom, Theme.Space.l) }
        .modifier(FotosicherungFrage(saving: saving))
        .modifier(Seitenmelder(page: page, isCovered: showsCamera || showsPicker || shown != nil || removing != nil))
        .onAppear { photos.load(training, model) }
        .photosPicker(isPresented: $showsPicker, selection: $picked, maxSelectionCount: max(1, free), matching: .images)
        .onChange(of: picked) { if !picked.isEmpty { addPicked() } }
        .fullScreenCover(isPresented: $showsCamera) { TrainingKamera(training: training, openPhotos: { showsCamera = false }) }
        .fullScreenCover(item: $shown) { FotoGross(training: training, first: $0) }
        .rueckfrage("Foto löschen?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { photo in
            Button("Foto löschen", role: .destructive) { Haptic.tap.play(); remove(photo) }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); removing = nil }
        } message: { _ in Text(FotoGross.removeText) }
    }

    private func subtitle(_ session: StrengthSession?) -> String { "\(session.map { "\($0.title) · " } ?? "")\(list.count) von \(Trainingsfotos.most)" }
    private var privacy: String {
        photos.isBackedUp ? "Die Fotos bleiben auf diesem iPhone und in dessen Sicherung. Keine KI sieht sie, der Ort wird entfernt." : "Die Fotos bleiben auf diesem iPhone. Keine KI sieht sie, der Ort wird entfernt."
    }

    private func tile(_ photo: StoredPhoto, _ session: StrengthSession?) -> some View {
        let title = model.fotoTitle(photo, in: session), time = TrainingText.fotoTime(photo.date, in: session)
        return VStack(alignment: .leading, spacing: 9) {
            Button { if let choose { choose(photo) } else { shown = photo } } label: { FotoBild(photo: photo, side: 900).aspectRatio(0.8, contentMode: .fit).clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect) }
                .buttonStyle(.card).accessibilityLabel("Foto von \(time)").accessibilityHint(title)
                .overlay(alignment: .topTrailing) { menu(photo).padding(5) }
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).accessibilityIdentifier("foto-titel")
                Text(time).lineLimit(1).font(.footnote).foregroundStyle(Theme.Fitness.soft)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs)
        }
    }

    private func menu(_ photo: StoredPhoto) -> some View {
        Menu {
            Button("In Fotos sichern", systemImage: "square.and.arrow.down") { Haptic.tap.play(); Task { await saving.save(photo, on: page, model) } }
            Section { Button("Foto löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); removing = photo } }
        } label: { FitnessKreis("ellipsis", size: 34, fill: Theme.Fitness.cameraKnob, hasRim: false) }
            .buttonStyle(.plain).accessibilityLabel("Foto sichern oder löschen")
    }

    // MARK: Dazunehmen

    @ViewBuilder private var picker: some View {
        #if DEBUG
        if FotoBeispiel.isOn {
            Button { let sample = FotoBeispiel.next(); add([{ await sample?.loaded() }]) } label: { pickerLabel }.buttonStyle(.card)
        } else { systemPicker }
        #else
        systemPicker
        #endif
    }
    /// Die Auswahl von iOS braucht keine Erlaubnis, Lichtstand sieht nur die gewählten Fotos.
    private var systemPicker: some View { Button { showsPicker = true } label: { pickerLabel }.buttonStyle(.card) }
    private var pickerLabel: some View { FotoPlatz(title: isReading ? "Wird gelesen" : "Auswählen", symbol: "photo") }

    private func openCamera() { if isAboveCamera { dismiss() } else { showsCamera = true } }

    private func addPicked() {
        let items = picked
        picked = []
        add(items.map { item in
            let load: @Sendable () async -> Data? = { try? await item.loadTransferable(type: Data.self) }
            return load
        })
    }

    /// Eines nach dem anderen, damit nie mehrere große Bilder zugleich im Speicher liegen. Was klappt, bleibt, auch wenn ein anderes scheitert.
    private func add(_ sources: [@Sendable () async -> Data?]) {
        guard !isReading else { return }
        isReading = true; problem = nil
        // Vom Tipp auf die Auswahl, für alle. Löscht die Person inzwischen alle Trainingsfotos, kommt auch keines der übrigen mehr dazu.
        let moment = photos.moment(model)
        Task {
            defer { isReading = false }
            var reason: FotoFehler?
            for load in sources {
                guard let data = await load() else { reason = .notLoaded; continue }
                guard let read = await FotoEingang.read(data, date: nil) else { reason = .unreadable; continue }
                do { try await photos.add(read.photo, to: training, date: read.date, model, since: moment) } catch { reason = error as? FotoFehler ?? .notSaved; break }
            }
            if let reason { fail(reason) } else { Haptic.success.play() }
        }
    }

    private func remove(_ photo: StoredPhoto) {
        do { try photos.remove(photo, of: training, model); problem = nil } catch { fail(error as? FotoFehler ?? .notRemoved) }
    }

    /// Das Lesen läuft nach dem Schließen weiter. Der Grund steht dann über der App.
    private func fail(_ reason: FotoFehler) {
        guard page.shows(reason.localizedDescription, model) else { return }
        Haptic.warning.play()
        problem = reason.localizedDescription
        AccessibilityNotification.Announcement(reason.localizedDescription).post()
    }
}

// MARK: Bausteine

extension TrainingText {
    /// Uhrzeit, und wenn das Foto von einem anderen Tag ist als das Training, das Datum davor.
    static func fotoTime(_ date: Date, in session: StrengthSession?) -> String {
        if let session, DayKey(session.start) != DayKey(date) { return "\(shortDate(date)), \(Format.time(date))" }
        return Format.time(date)
    }
}

/// Ein Foto aus dem Speicher, füllt seine Fläche. `side`: längere Kante in Pixeln, die es dafür braucht.
struct FotoBild: View {
    let photo: StoredPhoto, side: Int
    var isWhole = false
    /// Welcher Teil bleibt, wenn das Foto höher ist als seine Fläche.
    var alignment = Alignment.center
    /// Rundet das Foto selbst, nicht seine Fläche. Nur mit `isWhole`.
    var corner: CGFloat = 0
    @State private var image: UIImage?
    @State private var isBroken = false

    var body: some View {
        Color.clear
            .overlay(alignment: alignment) {
                if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: isWhole ? .fit : .fill).clipShape(.rect(cornerRadius: corner, style: .continuous)) } else {
                    ZStack { Theme.Fitness.picture; if isBroken { Image(systemName: "photo").font(.title2).foregroundStyle(Theme.Fitness.soft) } }
                }
            }
            .clipped().accessibilityHidden(true)
            .task(id: photo.id) { image = await Trainingsfotos.shared.picture(photo, side: side); isBroken = image == nil }
    }
}

/// Gestrichelter Platz für das nächste Foto.
struct FotoPlatz: View {
    let title: String, symbol: String
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Image(systemName: symbol).font(.system(size: 24, weight: .medium)).accessibilityHidden(true)
            Text.ganz(title, isNarrow: true).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(Theme.Fitness.bright).multilineTextAlignment(.center).padding(Theme.Space.m).frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(0.8, contentMode: .fit)
        .modifier(GestrichelterRand(radius: 24))
    }
}
