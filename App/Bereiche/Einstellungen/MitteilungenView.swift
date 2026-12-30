import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Tägliche Mitteilungen von Lichtstand.
struct MitteilungenView: View {
    var body: some View {
        Form {
            NachrichtenAbschnitt()
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Mitteilungen").navigationBarTitleDisplayMode(.inline)
    }
}

/// Zeile in den Einstellungen. Sie sagt auch, wenn iOS die Mitteilungen gar nicht zeigt.
struct MitteilungenZeile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDenied = false

    var body: some View {
        NavigationLink { MitteilungenView() } label: { FarbLabel("Mitteilungen", "bell.fill", Theme.load, detail: summary) }
            .task { isDenied = await Reminders.isDenied() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { isDenied = await Reminders.isDenied() } } }
    }

    private var summary: String {
        let settings = model.data.settings
        let chosen = [settings.notifyMorning ? "Morgenbericht" : nil, settings.notifyBedtime ? "Zeit fürs Bett" : nil].compactMap { $0 }
        if chosen.isEmpty { return "Aus" }
        if settings.demoMode { return "Pausiert, Demo-Modus ist an" }
        return isDenied ? "In iOS ausgeschaltet" : chosen.joined(separator: ", ")
    }
}

private struct NachrichtenAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDenied = false
    /// Je Schalter zählt der letzte Tipp, auch während die Erlaubnis noch aussteht.
    @State private var taps = Turns<WritableKeyPath<AppSettings, Bool>>()

    var body: some View {
        Section {
            Toggle(isOn: binding(\.notifyMorning)) { FarbLabel("Morgenbericht", "sunrise.fill", Theme.load) }
            Toggle(isOn: binding(\.notifyBedtime)) { FarbLabel("Zeit fürs Bett", "bed.double.fill", Theme.sleep) }
            if isDenied {
                Text.ganz("iOS zeigt keine Mitteilungen von Lichtstand. Schalte sie in den iPhone-Einstellungen ein.").font(.footnote).foregroundStyle(Theme.attention)
                Button(ganz: "iPhone-Einstellungen öffnen") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        } footer: { if let note { Text.ganz(note) } }
        .listRowBackground(Theme.card)
        .task { isDenied = await Reminders.isDenied() }
        // Zurück aus den iPhone-Einstellungen kann es sich geändert haben.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await checkAgain() } } }
    }

    private var note: String? {
        let settings = model.data.settings
        if settings.demoMode { return "Im Demo-Modus kommen keine Mitteilungen." }
        guard settings.notifyMorning || settings.notifyBedtime, !Reminders.knowsTimes(today: model.today) else { return nil }
        return "Die Uhrzeiten entstehen aus deinem Schlaf. Sobald die erste Nacht ausgewertet ist, geht es los."
    }

    private func checkAgain() async {
        let wasDenied = isDenied
        isDenied = await Reminders.isDenied()
        if wasDenied && !isDenied { Reminders.reschedule(settings: model.data.settings, today: model.today) }
    }

    private func binding(_ path: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.data.settings[keyPath: path] }, set: { isOn in let tap = taps.begin(path); Task { await set(path, isOn, tap) } })
    }

    private func set(_ path: WritableKeyPath<AppSettings, Bool>, _ isOn: Bool, _ tap: Turn) async {
        if isOn {
            let isAllowed = await Reminders.requestPermission()
            guard tap.isCurrent else { return }
            guard isAllowed else { isDenied = true; return }
        }
        isDenied = false
        model.update(\.settings, recompute: false) { $0[keyPath: path] = isOn }
        Reminders.reschedule(settings: model.data.settings, today: model.today)
    }
}
