import LichtstandKit
import LichtstandUI
import PhotosUI
import SwiftUI

/// Ganze Seite zum Fotografieren: Kamera, danach das Foto mit „Nochmal“ und „Behalten“. Weiß nichts vom Training, was daran hängt, gibt der Aufrufer hinein.
/// `note`: was mit dem Foto geschieht. `openPhotos`: der Knopf links unten, ohne ihn steht dort nichts. `status`: Kapsel oben in der Mitte.
/// `keepsAtOnce`: ohne Rückfrage gleich behalten. Das läuft auch nach dem Schließen zu Ende, `page` sagt dann, ob ein Grund noch auf der Seite zu sehen wäre. `overlay` liegt dabei über dem Bild der Kamera.
/// `keep` sichert das Foto und bekommt den Stand vom Tipp: vom Auslösen oder Auswählen, wenn es ohne Rückfrage behalten wird, sonst von „Behalten“. Wirft es, bleibt das Foto stehen und der Grund steht darüber, sonst schließt die Seite.
struct FotoAufnahme<Status: View>: View {
    /// Das fertige Foto, noch nicht gesichert. `date`: wann es entstand.
    private struct Draft { let photo: CleanPhoto, image: UIImage, date: Date }

    let note: String, openPhotos: (() -> Void)?
    /// Ein Blatt liegt darüber. Solange ruht die Kamera.
    var isCovered = false
    var keepsAtOnce = false
    var page: Seitenstand?
    var overlay: AnyView?
    @ViewBuilder let status: () -> Status
    let keep: (CleanPhoto, Date, Trainingsfotos.Moment) async throws -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = Kamera()
    @State private var draft: Draft?
    @State private var picked: PhotosPickerItem?
    @State private var isReading = false
    @State private var isKeeping = false
    @State private var problem: String?

    var body: some View {
        Group { if draft == nil, camera.phase == .denied || camera.phase == .broken { blocked } else { shooting } }
            .background { Theme.Fitness.camera.ignoresSafeArea() }
            .umbruchwache()
            // Größer nähmen die Knöpfe auf einem kleinen iPhone dem Bild den Platz.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .task { if !isCovered { await camera.open() } }
            .onDisappear { camera.close() }
            .onChange(of: isCovered) { _, covered in if covered { camera.close() } else { Task { await camera.open() } } }
            .onChange(of: scenePhase) { _, phase in if phase == .active, camera.phase == .denied || camera.phase == .broken { Task { await camera.open() } } }
            .onChange(of: picked) { if let item = picked { picked = nil; read(date: nil, since: now) { try? await item.loadTransferable(type: Data.self) } } }
    }

    // MARK: Kamera und Vorschau

    private var shooting: some View {
        VStack(spacing: 0) {
            Color.clear
                .overlay { picture }
                .clipShape(.rect(bottomLeadingRadius: 34, bottomTrailingRadius: 34, style: .continuous))
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .top) { head.padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.xs) }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 21) {
                        if let overlay, !asks { overlay.allowsHitTesting(false).accessibilityHidden(true) }
                        if !asks, !camera.zooms.isEmpty { zooms }
                    }
                    .padding(.bottom, Theme.Space.xl)
                }
            Group { if let draft, asks { choice(draft) } else { controls } }.frame(maxWidth: .infinity, minHeight: 126)
        }
    }

    /// „Nochmal“ und „Behalten“ stehen da. Ohne Rückfrage nur, wenn das Sichern gescheitert ist.
    private var asks: Bool { draft != nil && (!keepsAtOnce || problem != nil) }

    @ViewBuilder private var picture: some View {
        if let draft {
            // Hochkant füllt es dieselbe Fläche wie vorher die Kamera, quer ist es ganz zu sehen.
            Image(uiImage: draft.image).resizable().aspectRatio(contentMode: draft.photo.height > draft.photo.width ? .fill : .fit).accessibilityLabel("Dein Foto")
        } else if camera.phase == .live {
            live.opacity(camera.isShooting || isReading ? 0.35 : 1).accessibilityElement().accessibilityLabel("Bild der Kamera").accessibilityAddTraits(.isImage)
        }
    }

    @ViewBuilder private var live: some View {
        #if DEBUG
        if FotoBeispiel.isOn { FotoBeispiel.live } else { KameraBild(session: camera.device.session, lens: camera.lens) }
        #else
        KameraBild(session: camera.device.session, lens: camera.lens)
        #endif
    }

    private var head: some View {
        HStack(spacing: Theme.Space.s) {
            close
            status().frame(maxWidth: .infinity)
            if draft == nil, camera.hasFlash {
                Button { camera.usesFlash.toggle() } label: { FotoKnopf(camera.usesFlash ? "bolt.fill" : "bolt", sign: camera.usesFlash ? Theme.Fitness.tintText : Theme.text) }
                    .buttonStyle(.tap(.toggle)).accessibilityLabel("Blitz").accessibilityValue(camera.usesFlash ? "An" : "Aus")
            } else {
                Color.clear.frame(width: 46, height: 46).accessibilityHidden(true)
            }
        }
    }
    private var close: some View { Button { dismiss() } label: { FotoKnopf("xmark") }.buttonStyle(.tap).accessibilityLabel("Schließen").disabled(isKeeping) }

    private var zooms: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(camera.zooms) { zoom in
                let isOn = zoom == camera.zoom, name = Format.number(zoom.shown, digits: zoom.shown < 1 ? 1 : 0)
                Button { camera.choose(zoom) } label: {
                    Text(isOn ? "\(name)×" : name).lineLimit(1).fixedSize().font(.system(size: isOn ? 15 : 14, weight: .semibold)).foregroundStyle(isOn ? Theme.Fitness.tintText : Theme.text)
                        .frame(width: 44, height: 44).background(Theme.Fitness.cameraGlass.opacity(isOn ? 1 : 0.75), in: .circle).tapSquare()
                }
                .buttonStyle(.tap(.select)).accessibilityLabel("Zoom \(name)-fach").accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private var controls: some View {
        VStack(spacing: Theme.Space.s) {
            if let problem { FotoFehlerzeile(text: problem) }
            HStack(spacing: 0) {
                if let openPhotos {
                    Button(action: openPhotos) {
                        Image(systemName: "photo").font(.system(size: 22, weight: .medium)).foregroundStyle(Theme.text).frame(width: 54, height: 54)
                            .background(LinearGradient(colors: [Theme.Fitness.albumTop, Theme.Fitness.albumEnd], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 17, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }.contentShape(.rect)
                    }
                    .buttonStyle(.tap).disabled(camera.isShooting || isReading || draft != nil).accessibilityLabel("Fotos öffnen")
                } else { empty }
                Spacer()
                Button(action: shoot) {
                    Circle().strokeBorder(Theme.text, lineWidth: 4).frame(width: 82, height: 82).overlay { Circle().fill(Theme.text).frame(width: 64, height: 64) }.contentShape(.circle)
                }
                .buttonStyle(.tap).disabled(!canShoot).opacity(camera.phase == .live ? 1 : 0.4).accessibilityLabel("Foto aufnehmen").accessibilityIdentifier("ausloeser")
                Spacer()
                if camera.canSwitch {
                    Button { Task { if await !camera.switchSide(), camera.phase == .live, isOpen { fail(.notSwitched) } } } label: { FotoKnopf("arrow.triangle.2.circlepath.camera", size: 54, fill: Theme.Fitness.glass, rim: Theme.Fitness.rim) }
                        .buttonStyle(.tap).disabled(!canShoot).accessibilityLabel("Kamera wechseln")
                } else { empty }
            }
        }
        .padding(.horizontal, 34).padding(.top, Theme.Space.xl).padding(.bottom, 18)
    }
    private var empty: some View { Color.clear.frame(width: 54, height: 54).accessibilityHidden(true) }
    private var canShoot: Bool { camera.phase == .live && !camera.isShooting && !isReading && draft == nil }

    private func choice(_ draft: Draft) -> some View {
        VStack(spacing: Theme.Space.l) {
            if let problem { FotoFehlerzeile(text: problem) } else { Text.ganz(note).font(.footnote).foregroundStyle(Theme.Fitness.mid).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 9) {
                Button(ganz: "Nochmal") { self.draft = nil; problem = nil }.buttonStyle(.fitness(.second)).containerRelativeFrame(.horizontal) { width, _ in max(0, width - 49) * 0.4 }
                Button(ganz: isKeeping ? "Wird gesichert" : "Behalten") { save(draft, since: now) }.buttonStyle(.fitness)
            }
            .disabled(isKeeping)
        }
        .padding(.horizontal, 20).padding(.top, Theme.Space.l)
    }

    // MARK: Ohne Kamera

    private var blocked: some View {
        let isDenied = camera.phase == .denied
        return VStack(spacing: 0) {
            HStack { close; Spacer() }.padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.xs)
            ScrollView {
                VStack(spacing: 0) {
                    Image(systemName: "camera").font(.system(size: 44, weight: .medium)).foregroundStyle(Theme.text).frame(width: 112, height: 112).background(Theme.Fitness.group, in: .circle)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: isDenied ? "lock" : "exclamationmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.Fitness.finishText)
                                .frame(width: 38, height: 38).background(Theme.Fitness.finish, in: .circle)
                        }
                        .accessibilityHidden(true)
                    Text.ganz(isDenied ? "Kein Zugriff auf die Kamera" : "Die Kamera startet nicht").font(.title2.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader).padding(.top, 26)
                    Text.ganz(isDenied ? "Erlaub die Kamera in den Einstellungen. Oder nimm ein Foto, das du schon hast." : "Vielleicht benutzt sie gerade eine andere App. Du kannst auch ein Foto nehmen, das du schon hast.")
                        .font(.callout).foregroundStyle(Theme.Fitness.mid).padding(.top, Theme.Space.s)
                    if let problem { FotoFehlerzeile(text: problem).padding(.top, Theme.Space.l) }
                }
                .multilineTextAlignment(.center).padding(.horizontal, 30).padding(.vertical, Theme.Space.xl).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment).scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 9) {
                if isDenied {
                    Button(ganz: "Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.fitness)
                } else {
                    Button(ganz: "Nochmal versuchen") { Task { await camera.open() } }.buttonStyle(.fitness)
                }
                picker
            }
            .disabled(isReading).padding(.horizontal, 20).padding(.vertical, Theme.Space.s)
        }
    }

    /// Die Auswahl von iOS braucht keine Erlaubnis, Lichtstand sieht nur das gewählte Foto.
    @ViewBuilder private var picker: some View {
        #if DEBUG
        if FotoBeispiel.isOn {
            Button { let sample = FotoBeispiel.next(); read(date: nil, since: now) { sample?.data } } label: { FitnessKnopfText("Aus Fotos wählen", symbol: "photo") }.buttonStyle(.fitness(.second))
        } else { systemPicker }
        #else
        systemPicker
        #endif
    }
    private var systemPicker: some View { PhotosPicker(selection: $picked, matching: .images) { FitnessKnopfText("Aus Fotos wählen", symbol: "photo") }.buttonStyle(.fitness(.second)) }

    // MARK: Ablauf

    private var now: Trainingsfotos.Moment { Trainingsfotos.shared.moment(model) }
    private var isOpen: Bool { page?.isSeen ?? true }

    private func shoot() {
        guard canShoot else { return }
        problem = nil
        let moment = now
        Task {
            guard let shot = await camera.shoot() else { fail(.notTaken); return }
            read(date: shot.date, since: moment) { shot.data }
        }
    }

    /// `date`: `nil` bei einem ausgewählten Foto, dann gilt seine eigene Zeit.
    private func read(date: Date?, since moment: Trainingsfotos.Moment, _ load: @escaping @Sendable () async -> Data?) {
        guard !isReading else { return }
        isReading = true; problem = nil
        Task {
            defer { isReading = false }
            guard let data = await load() else { fail(.notLoaded); return }
            guard let read = await FotoEingang.read(data, date: date), let image = UIImage(data: read.photo.data) else { fail(.unreadable); return }
            let new = Draft(photo: read.photo, image: await image.byPreparingForDisplay() ?? image, date: read.date)
            draft = new
            if keepsAtOnce { save(new, since: moment) }
        }
    }

    private func save(_ draft: Draft, since moment: Trainingsfotos.Moment) {
        guard !isKeeping else { return }
        isKeeping = true; problem = nil; page?.forget()
        Task {
            defer { isKeeping = false }
            do { try await keep(draft.photo, draft.date, moment); Haptic.success.play(); if isOpen { dismiss() } } catch { fail(error as? FotoFehler ?? .notSaved) }
        }
    }

    private func fail(_ reason: FotoFehler) {
        // Immer: Ohne ihn fehlten nach einem Fehler „Nochmal“ und „Behalten“, und der Auslöser bliebe gesperrt.
        problem = reason.localizedDescription
        if let page, !page.shows(reason.localizedDescription, model) { return }
        Haptic.warning.play()
        AccessibilityNotification.Announcement(reason.localizedDescription).post()
    }
}

/// Ein neues Foto auf dem Weg in den Speicher: verkleinert, aufrecht, ohne Ort und Aufnahmedaten.
enum FotoEingang {
    static func read(_ data: Data, date: Date?) async -> (photo: CleanPhoto, date: Date)? {
        await Task.detached(priority: .userInitiated) {
            // Eine Kamera mit falscher Uhr legt kein Foto in die Zukunft.
            Fotoleser.whole(data, for: .training).map { (photo: $0, date: min(date ?? Fotoleser.takenAt(data) ?? Date(), Date())) }
        }.value
    }
}

// MARK: Bausteine

/// Runder Knopf über einem Foto.
struct FotoKnopf: View {
    let symbol: String, size: CGFloat, fill: Color, sign: Color, rim: Color
    init(_ symbol: String, size: CGFloat = 46, fill: Color = Theme.Fitness.cameraKnob, sign: Color = Theme.text, rim: Color = Theme.Fitness.barRim) {
        self.symbol = symbol; self.size = size; self.fill = fill; self.sign = sign; self.rim = rim
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(sign)
            .frame(width: size, height: size).background(fill, in: .circle)
            .overlay { Circle().strokeBorder(rim, lineWidth: 1) }.contentShape(.circle)
    }
}

struct FotoFehlerzeile: View {
    let text: String
    var body: some View {
        Label { Text.ganz(text).foregroundStyle(Theme.text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.Fitness.tintText) }.labelStyle(ZeichenUeberText())
            .font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
    }
}

/// Heller Hinweis nach dem Sichern, mit dem Foto oder einem Haken davor.
struct FotoMeldung<Sign: View>: View {
    let text: String
    @ViewBuilder let sign: () -> Sign
    var body: some View {
        HStack(spacing: 9) {
            sign().accessibilityHidden(true)
            Text(text).lineLimit(1).fixedSize().font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.onSign)
        }
        .padding(.leading, Theme.Space.s).padding(.trailing, 18).frame(minHeight: 46).background(Theme.Fitness.notice, in: .capsule)
        .shadow(color: Theme.Fitness.noticeShade, radius: 15, y: 10).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityElement(children: .combine)
    }
}
