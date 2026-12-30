import LichtstandKit
import LichtstandUI
import PhotosUI
import SwiftUI

/// Profilbild auswählen, aufnehmen und entfernen. Ist ein Foto gewählt, zeigt dasselbe Blatt den Ausschnitt.
struct ProfilbildBlatt: View {
    /// Das gewählte Foto, noch nicht gesichert.
    private struct Draft { let image: UIImage, generation: Int }

    let profile: UserProfile
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var photos = Fotomappe.shared
    @State private var draft: Draft?
    @State private var crop: PhotoCrop?
    @State private var picked: PhotosPickerItem?
    /// Gelesen wird die Aufnahme erst, wenn die Kamera zu ist.
    @State private var shot: UIImage?
    @State private var showsCamera = false
    @State private var isReading = false
    @State private var isSaving = false
    @State private var isDenied = false
    @State private var asksToRemove = false
    @State private var problem: String?

    var body: some View {
        CompactSheet("Profilbild", pinsActions: true, discards: draft != nil, isLocked: isSaving) {
            if let problem { note(problem) }
            if let draft, let crop {
                ProfilbildZuschnitt(image: draft.image, crop: Binding(get: { self.crop ?? crop }, set: { self.crop = $0 })).disabled(isSaving)
            } else {
                choice
            }
        } actions: {
            if draft != nil {
                Button(ganz: isSaving ? "Wird gesichert" : "Sichern", action: save).buttonStyle(.main(nil)).disabled(isSaving)
                Button(ganz: "Anderes Foto") { discard() }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).buttonStyle(TextButtonStyle()).disabled(isSaving)
            }
        }
        // Beim Schieben des Fotos ginge das Blatt sonst mit nach unten.
        .interactiveDismissDisabled(draft != nil)
        .onChange(of: picked) { if let item = picked { picked = nil; readPicked(item) } }
        .fullScreenCover(isPresented: $showsCamera, onDismiss: readShot) {
            EssenFotoKamera(isSelfie: true) { image in shot = image; showsCamera = false }.ignoresSafeArea()
        }
        .rueckfrage("Bild entfernen?", isPresented: $asksToRemove) {
            Button("Entfernen", role: .destructive, action: remove)
            Button("Abbrechen", role: .cancel) { asksToRemove = false }
        } message: { Text("Lichtstand löscht es von deinem iPhone.") }
    }

    // MARK: Woher

    @ViewBuilder private var choice: some View {
        ProfilKreis(profile: profile, size: 148)
        VStack(spacing: 0) {
            picker
            if hasCamera {
                divider
                Button { openCamera() } label: { row { Zielzeile { FarbLabel("Foto aufnehmen", "camera.fill", Theme.water) } } }.buttonStyle(.tap)
            }
            if photos.portrait != nil {
                divider
                Button { asksToRemove = true } label: { row { FarbLabel("Bild entfernen", "trash.fill", Theme.alert, titleColor: Theme.alert) } }.buttonStyle(.tap)
            }
        }
        .disabled(isReading).glassCard(padding: 0)
        if isDenied { denied }
        Text.ganz("Nur für dich. Dein Bild geht nie an den Assistenten, eine verbundene KI oder unseren Server.")
            .font(.footnote).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var picker: some View {
        #if DEBUG
        if FotoBeispiel.isOn {
            Button { let sample = FotoBeispiel.next(); read { sample?.data } } label: { pickerRow }.buttonStyle(.tap)
        } else { systemPicker }
        #else
        systemPicker
        #endif
    }

    /// Die Auswahl von iOS braucht keine Erlaubnis, Lichtstand sieht nur das gewählte Foto.
    private var systemPicker: some View { PhotosPicker(selection: $picked, matching: .images) { pickerRow }.buttonStyle(.tap) }
    private var pickerRow: some View { row { Zielzeile { FarbLabel(isReading ? "Foto wird gelesen" : "Foto auswählen", "photo.fill", Theme.accent) } } }

    /// Beginnt unter dem Text. In sehr großer Schrift steht das Zeichen darüber, dann beginnt sie am Rand.
    private var divider: some View {
        Divider().overlay(Theme.line).padding(.leading, typeSize.isAccessibilitySize ? 0 : 44).padding(.horizontal, Theme.Space.l)
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        content().multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 56).contentShape(.rect)
    }

    private var hasCamera: Bool {
        #if DEBUG
        if Probefoto.deniesCamera { return true }
        #endif
        return EssenFotoKamera.isAvailable
    }

    private func openCamera() {
        Task {
            var isAllowed = false
            #if DEBUG
            if !Probefoto.deniesCamera { isAllowed = await EssenFotoKamera.isAllowed() }
            #else
            isAllowed = await EssenFotoKamera.isAllowed()
            #endif
            isDenied = !isAllowed; showsCamera = isAllowed
        }
    }

    // MARK: Lesen

    private func readPicked(_ item: PhotosPickerItem) { read { try? await item.loadTransferable(type: Data.self) } }

    private func readShot() {
        guard let image = shot else { return }
        shot = nil
        read { image.jpegData(compressionQuality: 0.95) }
    }

    private func read(_ load: @escaping @Sendable () async -> Data?) {
        guard !isReading else { return }
        isReading = true; problem = nil
        let generation = model.dataGeneration
        Task {
            defer { isReading = false }
            guard let data = await load() else { fail(.notLoaded); return }
            let image = await Task.detached(priority: .userInitiated) { Fotoleser.small(data, for: .profile) }.value
            guard let image, let fresh = PhotoCrop(width: image.size.width, height: image.size.height) else { fail(.unreadable); return }
            isDenied = false; crop = fresh; draft = Draft(image: image, generation: generation)
        }
    }

    private func discard() { draft = nil; crop = nil; problem = nil }

    // MARK: Sichern und entfernen

    private func save() {
        guard !isSaving, let draft, let crop else { return }
        isSaving = true; problem = nil
        Task {
            defer { isSaving = false }
            let image = draft.image
            guard let photo = await Task.detached(priority: .userInitiated, operation: { Fotoleser.cut(image, crop, for: .profile) }).value else { fail(.unreadable); return }
            do { try await photos.setPortrait(photo, model, generation: draft.generation); Haptic.success.play(); dismiss() } catch { fail(error as? FotoFehler ?? .notSaved) }
        }
    }

    private func remove() {
        do { try photos.removePortrait(); Haptic.success.play(); dismiss() } catch { fail(error as? FotoFehler ?? .notRemoved) }
    }

    // MARK: Hinweise

    private func fail(_ reason: FotoFehler) {
        Haptic.warning.play()
        problem = reason.localizedDescription
        AccessibilityNotification.Announcement(reason.localizedDescription).post()
    }

    private var denied: some View {
        VStack(alignment: .leading, spacing: 0) {
            note("Lichtstand darf die Kamera nicht benutzen. Erlaube sie in den iPhone-Einstellungen oder wähle ein Foto aus.")
            Button { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } label: {
                Text.ganz("Einstellungen öffnen").font(.subheadline.weight(.semibold)).underline().foregroundStyle(Theme.text)
            }
            .buttonStyle(TextButtonStyle(alignment: .leading))
        }
    }

    private func note(_ text: String) -> some View {
        Label { Text.ganz(text).foregroundStyle(Theme.text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.attention) }.labelStyle(ZeichenUeberText())
            .font(.subheadline).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}
