import LichtstandKit
import LichtstandUI
import SwiftUI

/// Trainingsfotos: ob sie in die iPhone-Sicherung kommen, wie viel Platz sie brauchen, und alle auf einmal löschen.
struct TrainingsfotosEinstellungen: View {
    @Environment(AppModel.self) private var model
    @State private var photos = Trainingsfotos.shared
    /// Beendete Trainings mit Fotos, für „Trainings mit Fotos ansehen“. Das laufende steht noch in keiner Liste.
    @State private var trainings: Set<UUID> = []
    @State private var showsTrainings = false
    @State private var asksRemove = false
    @State private var isRemoving = false
    @State private var problem: String?

    private var count: Int { photos.usage?.photos ?? 0 }

    var body: some View {
        CompactSheet("Trainingsfotos", look: .fitness) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 11) {
                    FitnessGruppe {
                        Toggle(isOn: backup) { FitnessText(title: "In der iPhone-Sicherung", detail: photos.isBackedUp ? "Kommt mit auf ein neues iPhone." : "Aus. Deine Fotos bleiben nur hier.") }
                            .toggleStyle(SchalterStil()).tint(Theme.Fitness.doneMark).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(minHeight: 76)
                    }
                    note
                }
                SectionHeader("Speicher").padding(.top, Theme.Space.s)
                VStack(alignment: .leading, spacing: 9) {
                    FitnessGruppe(inset: Theme.Space.l) {
                        usage
                        if !trainings.isEmpty { Button { showsTrainings = true } label: { history }.buttonStyle(.tap) }
                    }
                    Text.ganz("Bis zu \(Trainingsfotos.most) Fotos je Training, automatisch verkleinert.").font(.footnote).foregroundStyle(Theme.Fitness.soft)
                        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs)
                }
                if let problem { FotoFehlerzeile(text: problem) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            if count > 0 { Button { asksRemove = true } label: { FitnessKnopfText("Alle Trainingsfotos löschen", symbol: "trash") }.buttonStyle(.fitness(.remove)).disabled(isRemoving) }
        }
        .task(id: photos.usage == nil) {
            trainings = photos.trainings(model)
            if photos.usage == nil { await photos.readUsage(model) }
        }
        .sheet(isPresented: $showsTrainings, onDismiss: { trainings = photos.trainings(model) }) {
            RisingPage { TrainingVerlauf(only: trainings) }.environment(TrainingAblauf.shared)
        }
        .rueckfrage("Alle Fotos löschen?", isPresented: $asksRemove) {
            Button(TrainingText.count(count, "Foto löschen", "Fotos löschen"), role: .destructive) { Haptic.tap.play(); removeAll() }
            Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksRemove = false }
        } message: {
            Text("\(count == 1 ? "Dein Trainingsfoto verschwindet" : "Alle \(count) Trainingsfotos verschwinden") von diesem iPhone. Deine Trainings und Werte bleiben.")
        }
    }

    private var backup: Binding<Bool> {
        Binding(get: { photos.isBackedUp }, set: { new in
            do { try photos.setBackup(new, model); problem = nil } catch { fail(error) }
        })
    }

    private var note: some View {
        let isOn = photos.isBackedUp
        return Label {
            Text.ganz(isOn ? "Die Fotos zählen zu deinem iCloud-Speicher, wenn du dein iPhone dort sicherst." : "Ohne Sicherung fehlen die Fotos auf einem neuen iPhone. Alles andere aus deinen Trainings kommt trotzdem mit.").foregroundStyle(Theme.Fitness.mid)
        } icon: { Image(systemName: "info.circle").foregroundStyle(isOn ? Theme.Fitness.doneText : Theme.Fitness.tintText) }
            .labelStyle(ZeichenUeberText()).font(.footnote.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Space.s).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var usage: some View {
        let usage = photos.usage, isEmpty = (usage?.photos ?? 0) == 0
        return ZeichenReihe(alignment: .center, spacing: 14) {
            Image(systemName: "photo").font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.Fitness.bright).frame(width: 44, height: 44).background(Theme.Fitness.glass, in: .circle).accessibilityHidden(true)
        } content: {
            VStack(alignment: .leading, spacing: 1) {
                if let usage, !isEmpty {
                    Text(Int64(usage.bytes).formatted(.byteCount(style: .file).locale(TrainingText.german))).lineLimit(1).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz("\(TrainingText.count(usage.photos, "Foto", "Fotos")) aus \(TrainingText.count(usage.owners, "Training", "Trainings"))").font(.footnote).foregroundStyle(Theme.Fitness.soft)
                } else {
                    Text.ganz(usage == nil ? "Wird gezählt" : "Noch keine Fotos").font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m).frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
    }

    private var history: some View {
        HStack(spacing: Theme.Space.s) {
            Text.ganz("Trainings mit Fotos ansehen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            FitnessPfeil()
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 54).contentShape(.rect)
    }

    private func removeAll() {
        isRemoving = true; problem = nil
        Task {
            defer { isRemoving = false }
            do { try await photos.removeAll(model); Haptic.success.play() } catch { fail(error) }
        }
    }

    private func fail(_ error: any Error) {
        Haptic.warning.play()
        let text = (error as? FotoFehler ?? .notRemoved).localizedDescription
        problem = text
        AccessibilityNotification.Announcement(text).post()
    }
}
