import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein beendetes Training als Bild teilen: Foto, Text darüber, Format und Werte wählen. Geteiltes bleibt am Training.
struct TeilenSeite: View {
    let session: StrengthSession
    /// Mit diesem Foto beginnt es, sonst mit dem neuesten.
    var first: StoredPhoto?
    var body: some View { RisingPage { TeilenInhalt(session: session, first: first) }.presentationDragIndicator(.hidden) }
}

/// Ohne eigenes Blatt nur für `TrainingsfotosBeispiel`.
struct TeilenInhalt: View {
    let session: StrengthSession, first: StoredPhoto?
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var photos = Trainingsfotos.shared
    @State private var saving = Fotosicherung()
    /// Leer, solange noch niemand geblättert hat: `scrollPosition(id:)` übernimmt keinen Startwert.
    @State private var position: ShareOverlay?
    @State private var format = ShareFormat.story
    @State private var choice = ShareChoice()
    @State private var photo: StoredPhoto?
    @State private var image: UIImage?
    @State private var hasStarted = false
    @State private var isLoading = true
    @State private var isBusy = false
    @State private var isCopied = false
    @State private var problem: String?
    @State private var sharing: Teildatei?
    @State private var showsCamera = false
    @State private var showsPhotos = false
    @State private var pageHeight: CGFloat = 0
    @State private var page = Seitenstand()

    /// Was nach dem Schließen noch läuft, etwa „Bild sichern“, fragt hier nach. Ein Merker der Ansicht selbst gilt dann nicht mehr.
    @MainActor private final class Seitenstand {
        var isClosed = false
        private var last: (text: String, time: ContinuousClock.Instant)?
        func note(_ text: String) { last = (text, .now) }
        /// Gleitet die Seite gerade zu, gilt sie noch als offen. Ein Grund aus diesem Moment war kaum zu lesen und steht deshalb danach noch einmal über der App.
        var missed: String? { last.flatMap { $0.time.duration(to: .now) < .seconds(1.5) ? $0.text : nil } }
    }

    private var overlay: ShareOverlay { position ?? .quiet }
    /// Das Bild entsteht oder wird gerade gesichert. Antwortet iOS darauf nicht, endet das mit der Frist (`Fotosicherung.isLate`).
    private var isLocked: Bool { isBusy || saving.isBusy }

    var body: some View {
        content(model.shareFacts(session))
            .background { TeilenBlatt(file: sharing, done: shared).frame(width: 0, height: 0).accessibilityHidden(true) }
            .modifier(FotosicherungFrage(saving: saving))
            .onAppear { page.isClosed = false }.onDisappear(perform: close)
            .task(id: photo?.id) { await read() }
            .fullScreenCover(isPresented: $showsCamera) { AbschlussKamera(session: session) { take($0) } }
            .sheet(isPresented: $showsPhotos) { TrainingsfotosSeite(training: session.id) { photo in showsPhotos = false; take(photo) } }
    }

    private func close() {
        page.isClosed = true
        // Unter der Kamera verschwindet die Seite auch, kommt aber mit ihrem Grund wieder.
        if !showsCamera, let missed = page.missed { model.notice = missed }
    }

    private func content(_ facts: ShareFacts) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                TeilVorschau(facts: facts, format: format, choice: choice, image: image, isLoading: isLoading, height: previewHeight, position: $position)
                dots.padding(.top, 2)
                card(facts).padding(.horizontal, Theme.Space.l)
                    .overlay(alignment: .top) { FotosicherungMeldung(saving: saving).alignmentGuide(.top) { $0[.bottom] } }
            }
            .padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xl)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        .unterLeisteAusblenden()
        .untenFest(ground: Theme.Fitness.sheet) { buttons(facts) }
        .background { Theme.Fitness.sheet.ignoresSafeArea() }.umbruchwache()
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { pageHeight = $0 }
        .navigationTitle("Teilen").navigationBarTitleDisplayMode(.inline)
        // Sonst läge die Auswahl vor dem Teilen-Blatt, das gerade entsteht.
        .toolbar { ToolbarItem(placement: .primaryAction) { photoButton.disabled(isLocked) } }
    }

    /// Alles andere auf der Seite braucht in normaler Schrift 434 Punkt. In großer Schrift rollt sie.
    private var previewHeight: CGFloat { min(max(pageHeight - 434, 230), 420) }

    // MARK: Foto

    private func start() {
        guard !hasStarted else { return }
        hasStarted = true
        photos.load(session.id, model)
        photo = first ?? photos.photos(of: session.id).last
    }
    private func take(_ new: StoredPhoto) { photo = new }

    private func read() async {
        start()
        guard let photo else { image = nil; isLoading = false; return }
        isLoading = true
        let found = await photos.picture(photo, side: PhotoKind.training.longestSide)
        guard !Task.isCancelled else { return }
        image = found; isLoading = false
        // Eine Datei, die sich nicht lesen lässt, hinterlässt ein Bild ohne Foto. Dann soll es auch so heißen.
        if found == nil { self.photo = nil }
    }

    @ViewBuilder private var photoButton: some View {
        if photo == nil {
            Button { Haptic.tap.play(); if photos.photos(of: session.id).isEmpty { showsCamera = true } else { showsPhotos = true } } label: { Image(systemName: "photo") }.accessibilityLabel("Foto dazunehmen")
        } else {
            Button { Haptic.tap.play(); openCamera() } label: { Image(systemName: "camera") }.accessibilityLabel("Neues Foto")
        }
    }
    /// Mit zehn Fotos passt keins mehr dazu, dann stehen die vorhandenen zur Wahl.
    private func openCamera() { if photos.photos(of: session.id).count < Trainingsfotos.most { showsCamera = true } else { showsPhotos = true } }

    // MARK: Overlay, Format und Werte

    /// Ein Knopf statt vier: So eng wie im Entwurf überlappten sich vier Tippflächen. Jeder Tipp zeigt das nächste Overlay, nach dem letzten das erste.
    private var dots: some View {
        Button {
            let all = ShareOverlay.allCases, place = all.firstIndex(of: overlay) ?? 0
            withAnimation(.snappy) { position = all[(place + 1) % all.count] }
        } label: {
            HStack(spacing: 0) {
                ForEach(ShareOverlay.allCases, id: \.self) { item in
                    Capsule().fill(item == overlay ? Theme.text : Theme.Fitness.dot).frame(width: item == overlay ? 18 : 7, height: 7).frame(width: 20)
                }
            }
            .animation(.snappy, value: overlay).tapArea()
        }
        .buttonStyle(.tap(.select)).accessibilityLabel("Overlay \(overlay.rawValue)").accessibilityHint("Zeigt das nächste").accessibilityIdentifier("overlay-wahl")
    }

    private func card(_ facts: ShareFacts) -> some View {
        // Die Tippflächen sind höher als das, was man sieht, deshalb rückt es zusammen.
        VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 0 : -6) {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
            layout {
                Text.ganz("Das steht auf dem Bild").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                formatMenu
            }
            KapselFluss(spacing: 6, rowSpacing: -4) {
                ForEach(choice.fields(in: overlay, facts)) { field in chip(field) }
            }
        }
        .padding(.top, -10).padding(.bottom, -7).fitnessCard(padding: 14)
    }

    private var formatMenu: some View {
        Menu {
            ForEach(ShareFormat.allCases) { item in
                Button { Haptic.select.play(); format = item } label: { if item == format { Label(item.name, systemImage: "checkmark") } else { Text(item.name) } }
            }
        } label: {
            HStack(spacing: 4) {
                Text(format.name).lineLimit(1).fixedSize()
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.Fitness.bright).tapArea()
        }
        .buttonStyle(.plain).accessibilityLabel("Format").accessibilityValue(format.name)
    }

    private func chip(_ field: ShareField) -> some View {
        let isOn = choice.shows(field, in: overlay)
        return Button { choice.toggle(field, in: overlay) } label: {
            HStack(spacing: 4) {
                if isOn { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                Text(field.name).lineLimit(1).fixedSize()
            }
            .font(.footnote.weight(.semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.mid).padding(.horizontal, isOn ? 10 : 12).frame(minHeight: 34)
            .background(isOn ? Theme.Fitness.button : Color.clear, in: .capsule).overlay { if !isOn { Capsule().strokeBorder(Theme.Fitness.offRim, lineWidth: 1) } }
            .tapArea()
        }
        .buttonStyle(.tap(.toggle)).accessibilityLabel("\(field.name): \(isOn ? "an" : "aus")")
    }

    // MARK: Knöpfe

    private func buttons(_ facts: ShareFacts) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 9))
        return VStack(spacing: 9) {
            if saving.isLate { FotoFehlerzeile(text: Fotosicherung.lateText) }
            if let problem { FotoFehlerzeile(text: problem) }
            Button { finish(facts) { picture in if !page.isClosed { sharing = try Teilausgang.file(picture) } } } label: { FitnessKnopfText("Teilen", symbol: "square.and.arrow.up") }.buttonStyle(.fitness)
            layout {
                Button(ganz: "Bild sichern") { finish(facts) { picture in save(picture) } }.buttonStyle(.fitness(.second, isLow: true)).disabled(saving.isBusy)
                if photo == nil {
                    Button(ganz: isCopied ? "Kopiert" : "Kopieren") { finish(facts) { picture in await copy(picture) } }.buttonStyle(.fitness(.second, isLow: true))
                } else {
                    Button(ganz: "Ohne Foto") { photo = nil }.buttonStyle(.fitness(.second, isLow: true))
                }
            }
        }
        .disabled(isLoading).allowsHitTesting(!isLocked).padding(.horizontal, 20).padding(.top, Theme.Space.s)
        .accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten")
    }

    /// Zeichnet genau das, was gerade zu sehen ist, und gibt es weiter.
    private func finish(_ facts: ShareFacts, _ use: @escaping @MainActor (CleanPhoto) async throws -> Void) {
        guard !isLocked, !isLoading else { return }
        isBusy = true; problem = nil
        let shown = Teilbild(content: ShareContent(facts, overlay: overlay, choice: choice), overlay: overlay, format: format, photo: image)
        Task {
            defer { isBusy = false }
            do {
                guard let picture = await Teilausgang.picture(shown) else { throw FotoFehler.notDrawn }
                try await use(picture)
            } catch { fail((error as? FotoFehler ?? .notDrawn).localizedDescription) }
        }
    }

    /// Läuft auch nach dem Schließen der Seite zu Ende. „Bild gesichert“ steht erst da, wenn auch die Kopie am Training liegt.
    /// Ein eigener Auftrag, damit die Seite nach der Frist wieder frei ist. Kommt die Antwort danach, gilt sie dem Bild von damals, nicht dem, was inzwischen zu sehen ist.
    private func save(_ picture: CleanPhoto) {
        guard let file = try? Teilausgang.file(picture) else { fail(FotoFehler.notSaved.localizedDescription); return }
        let moment = photos.moment(model)
        Task {
            // Erst nach der Antwort: Bis dahin liest iOS die Datei vielleicht noch.
            defer { Teilausgang.remove(file) }
            switch await saving.save(file.url, date: Date(), whenLate: { note(Fotosicherung.lateText) }) {
            case .saved: if await keep(picture, after: .saved, since: moment) { saving.tell() }
            case .denied: note(Fotosicherung.deniedText)
            case .failed: if !page.isClosed { Haptic.warning.play() }; note(Fotosicherung.failedText)
            case .busy: break
            }
        }
    }
    /// Solange die Seite offen ist, steht der Satz schon da (`FotosicherungFrage`, `isLate`).
    private func note(_ text: String) { if page.isClosed { fail(text) } else { page.note(text) } }

    private func copy(_ picture: CleanPhoto) async {
        Teilausgang.copy(picture)
        guard await keep(picture, after: .copied, since: photos.moment(model)) else { return }
        isCopied = true
        AccessibilityNotification.Announcement("Kopiert").post()
        Task { await Kurzmeldung.wait(.seconds(2)); isCopied = false }
    }

    private func shared(_ file: Teildatei, _ isDone: Bool) {
        Teilausgang.remove(file)
        if sharing == file { sharing = nil }
        if isDone { Task { await keep(file.picture, after: .shared, since: photos.moment(model)) } }
    }

    /// Das geteilte Bild bleibt am Training. Klappt nur das nicht, sagt der Satz auch, was geklappt hat.
    /// `moment`: von dem Tipp darauf. Hat die Person seitdem alles gelöscht, entsteht keine Kopie mehr.
    @discardableResult private func keep(_ picture: CleanPhoto, after way: ShareText.Way, since moment: Trainingsfotos.Moment) async -> Bool {
        do {
            try await photos.addShared(picture, to: session.id, model, since: moment)
            return true
        } catch FotoFehler.notSaved {
            fail(ShareText.missingCopy(after: way))
            return false
        } catch { return true } // Das Training oder alle Fotos sind inzwischen gelöscht, dann fehlt auch keine Kopie.
    }

    /// Ist die Seite schon zu, steht der Grund als Hinweis über der App.
    private func fail(_ text: String) {
        guard !page.isClosed else { model.notice = text; return }
        Haptic.warning.play()
        problem = text; page.note(text)
        AccessibilityNotification.Announcement(text).post()
    }
}

/// Alle vier Overlays nebeneinander. In der Mitte steht das fertige Bild, daneben nur sein Platz.
private struct TeilVorschau: View {
    let facts: ShareFacts, format: ShareFormat, choice: ShareChoice, image: UIImage?, isLoading: Bool, height: CGFloat
    @Binding var position: ShareOverlay?
    @State private var width: CGFloat = 0

    var body: some View {
        // Beide Formate sind gleich breit, ein Beitrag ist nur niedriger.
        let scale = height / CGFloat(ShareFormat.story.height), side = CGFloat(format.width) * scale
        ScrollView(.horizontal) {
            HStack(spacing: 28) {
                // `scrollPosition` vergleicht mit der Kennung aus `ForEach`, sie braucht deshalb denselben Typ.
                ForEach(ShareOverlay.allCases, id: \.self) { item in page(item, scale: scale) }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, max(0, (width - side) / 2), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always)).scrollPosition(id: $position, anchor: .center)
        .scrollIndicators(.hidden).scrollClipDisabled().frame(height: height)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// In der Mitte das Bild, daneben blendet es in eine leere Fläche über.
    private func page(_ item: ShareOverlay, scale: CGFloat) -> some View {
        let side = CGFloat(format.width) * scale, shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let spoken: String = ShareContent(facts, overlay: item, choice: choice).spoken
        return ZStack {
            shape.fill(Theme.Fitness.pane).frame(width: side * 0.935, height: height * 0.874)
                .visualEffect { content, proxy in content.opacity(Self.distance(proxy)) }
            picture(item, scale: scale).clipShape(shape).compositingGroup().shadow(color: Theme.Fitness.pictureShade, radius: 20, y: 14)
                .visualEffect { content, proxy in content.opacity(1 - Self.distance(proxy)) }
        }
        .frame(width: side, height: height).accessibilityElement(children: .ignore)
        .accessibilityLabel("Vorschau mit Overlay \(item.rawValue): \(spoken)").accessibilityAddTraits(.isImage)
        .accessibilityHidden(item != (position ?? .quiet)).accessibilityIdentifier("teilbild-\(item.rawValue)")
    }

    private func picture(_ item: ShareOverlay, scale: CGFloat) -> some View {
        let size = CGSize(width: CGFloat(format.width) * scale, height: CGFloat(format.height) * scale)
        return Teilbild(content: ShareContent(facts, overlay: item, choice: choice), overlay: item, format: format, photo: image)
            .scaleEffect(scale, anchor: .topLeading).frame(width: size.width, height: size.height, alignment: .topLeading)
            .background { if image == nil { if isLoading { Theme.Fitness.picture } else { TeilKaro() } } }
    }

    /// 0 in der Mitte, 1 ab einem Bild daneben.
    private nonisolated static func distance(_ proxy: GeometryProxy) -> Double {
        guard let page = proxy.bounds(of: .scrollView(axis: .horizontal)) else { return 0 }
        return min(1, Double(abs(page.midX - proxy.size.width / 2) / max(proxy.size.width, 1)))
    }
}

/// Karo wie in Bildprogrammen: Hier ist das Bild durchsichtig.
private struct TeilKaro: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.Fitness.checkDark))
            let side: CGFloat = 10, columns = Int(size.width / side) + 1, rows = Int(size.height / side) + 1
            var light = Path()
            for row in 0..<rows { for column in 0..<columns where (row + column).isMultiple(of: 2) { light.addRect(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side)) } }
            context.fill(light, with: .color(Theme.Fitness.checkLight))
        }
    }
}

extension AppModel {
    /// Was dieses Training zum Teilen hergibt. Übungen, die es nicht mehr gibt, fehlen, geschätzte Energie heißt „ca.“.
    func shareFacts(_ session: StrengthSession) -> ShareFacts {
        let workouts = trainingActivities(on: DayKey(session.start)).filter { strengthSession(for: $0)?.id == session.id }
        let own: Double? = session.end.map { session.activeSeconds(from: session.start, to: $0) / 60 }, minutes: Double? = workouts.first.map { activeMinutes(of: $0) } ?? own
        let lifts: [ShareExercise] = session.bestSets.compactMap { best in exercise(best.exerciseID).map { ShareExercise(name: $0.name, result: TrainingText.result(best.set)) } }
        let energy = self.energy(of: session)
        return ShareFacts(title: session.title, start: session.start, minutes: minutes, sets: session.shareableSets, volumeKg: session.volumeKg, exercises: lifts,
                          pulse: workouts.compactMap(\.averageHeartRate).first, energyKcal: energy?.active, isEnergyMeasured: energy?.isMeasured ?? false)
    }
}
