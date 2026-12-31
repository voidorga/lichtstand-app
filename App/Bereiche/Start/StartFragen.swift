import LichtstandKit
import LichtstandUI
import SwiftUI

// Die Fragen der Einrichtung. Jede schreibt nur in den Entwurf, gezählt wird erst nach „Weiter“.

struct StartName: View {
    @Binding var name: String

    var body: some View {
        StartSeite(title: "Wie möchtest du genannt werden?") {
            StartFeld { NameFeld(name: $name, box: $0) }
        }
    }
}

struct StartGeburtstag: View {
    @Binding var birthday: Date
    private var range: ClosedRange<Date> { DayKey.today.adding(-365 * 110).start()...DayKey.today.start() }

    var body: some View {
        StartSeite(title: "Wann bist du geboren?") {
            DatePicker(selection: $birthday, in: range, displayedComponents: .date) { Text.ganz("Geburtsdatum") }
                .datePickerStyle(.wheel).labelsHidden().environment(\.locale, Locale(identifier: "de_DE")).frame(maxWidth: .infinity)
        }
    }
}

struct StartGeschlecht: View {
    @Binding var sex: Sex?
    private static let options: [StartAuswahl<Sex>.Option] = [.init(value: .female, name: "Weiblich"), .init(value: .male, name: "Männlich"), .init(value: .unspecified, name: "Keine Angabe")]

    var body: some View {
        StartSeite(title: "Dein biologisches Geschlecht?") {
            StartAuswahl(options: Self.options, selection: $sex)
        }
    }
}

struct StartKoerper: View {
    @Binding var height: Double?
    @Binding var weight: Double?
    /// In einem der Felder steht etwas Unmögliches.
    @Binding var isWrong: Bool
    @State private var isHeightWrong = false
    @State private var isWeightWrong = false

    var body: some View {
        StartSeite(title: "Wie groß und schwer\nbist du?") {
            VStack(spacing: 10) {
                StartFeld { ZahlFeld(title: "Größe", unit: "cm", range: 100...230, value: $height, isWrong: $isHeightWrong, box: $0) }
                StartFeld { ZahlFeld(title: "Gewicht", unit: "kg", range: 20...350, value: $weight, isWrong: $isWeightWrong, box: $0) }
            }
        }
        .onChange(of: isHeightWrong || isWeightWrong) { _, isWrong in self.isWrong = isWrong }
    }
}

struct StartAktivitaet: View {
    @Binding var activity: ActivityLevel?
    private var options: [StartAuswahl<ActivityLevel>.Option] {
        ActivityLevel.allCases.map { StartAuswahl<ActivityLevel>.Option(value: $0, name: $0.title, detail: $0.detail, symbol: $0.symbol, color: $0.color) }
    }

    var body: some View { StartSeite(title: "Wie aktiv bist du?") { StartAuswahl(options: options, selection: $activity) } }
}

private extension ActivityLevel {
    var symbol: String { switch self { case .sitting: "sofa.fill"; case .light: "shoeprints.fill"; case .active: "figure.run"; case .veryActive: "flame.fill" } }
    var color: Color { switch self { case .sitting: Theme.sleep; case .light: Theme.recovery; case .active: Theme.load; case .veryActive: Theme.alert } }
}

struct StartSchwerpunkt: View {
    @Binding var focus: Focus?
    private var options: [StartAuswahl<Focus>.Option] {
        Focus.allCases.map { StartAuswahl<Focus>.Option(value: $0, name: $0.name, symbol: $0.symbol, color: $0.color) }
    }

    var body: some View {
        StartSeite(title: "Was ist dir am wichtigsten?") {
            StartAuswahl(options: options, selection: $focus)
        }
    }
}

/// Name, Zeichen und Farbe, in Einrichtung, Übersicht und Einstellungen gleich.
extension Focus {
    var name: String { switch self { case .sleep: "Schlaf"; case .recovery: "Erholung"; case .training: "Training"; case .food: "Essen" } }
    var symbol: String { switch self { case .sleep: "moon.fill"; case .recovery: "leaf.fill"; case .training: "figure.run"; case .food: "fork.knife" } }
    var color: Color { switch self { case .sleep: Theme.sleep; case .recovery: Theme.recovery; case .training: Theme.load; case .food: Theme.nutrition } }
}

/// Mitteilungen, die es in den Einstellungen auch gibt. iOS fragt erst, wenn jemand eine einschaltet.
struct StartErinnerungen: View {
    @Binding var answers: StartAnswers
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDenied = false
    /// Zählt jede Absage, damit der Hinweis auch beim zweiten Schalter zu sehen ist.
    @State private var denials = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Je Schalter zählt der letzte Tipp, auch während die Erlaubnis noch aussteht.
    @State private var taps = Turns<WritableKeyPath<StartAnswers, Bool>>()

    private static let hintID = "hinweis"

    var body: some View {
        ScrollViewReader { reader in
            page.onChange(of: denials) {
                Task {
                    try? await Task.sleep(for: .milliseconds(50))       // bis der Hinweis Platz hat
                    // In größter Schrift passt er nicht ganz, dann steht sein Anfang oben.
                    withAnimation(reduceMotion ? nil : .default) { reader.scrollTo(Self.hintID, anchor: typeSize.isAccessibilitySize ? .top : .bottom) }
                }
            }
        }
        // Wer die Mitteilungen gerade in den iPhone-Einstellungen erlaubt hat, soll den alten Hinweis nicht mehr sehen.
        .onChange(of: scenePhase) { _, phase in if phase == .active, isDenied { Task { isDenied = await Reminders.isDenied() } } }
    }

    private var page: some View {
        StartSeite(title: "Willst du erinnert werden?") {
            VStack(spacing: 10) {
                StartSchalter(symbol: "sunrise.fill", color: Theme.load, title: "Morgenbericht", text: "Morgens, sobald deine Nacht ausgewertet ist.", isOn: binding(\.remindsMorning))
                StartSchalter(symbol: "bed.double.fill", color: Theme.sleep, title: "Zeit fürs Bett", text: "Eine halbe Stunde vor deiner Schlafenszeit.", isOn: binding(\.remindsBedtime))
                if isDenied { hint }
            }
        }
    }

    /// Der Platz darum hält ihn beim Rollen aus dem weichen Rand der Seite heraus.
    private var hint: some View {
        VStack(spacing: 10) {
            Text.ganz("iOS zeigt keine Mitteilungen von Lichtstand. Schalte sie in den iPhone-Einstellungen ein.").font(.footnote).foregroundStyle(Theme.attention)
                .multilineTextAlignment(.center)
            Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } } label: {
                Text.ganz("iPhone-Einstellungen öffnen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            }
            .buttonStyle(TextButtonStyle())
        }
        .padding(.vertical, Theme.Space.l).id(Self.hintID).padding(.vertical, -Theme.Space.l)
    }

    private func binding(_ path: WritableKeyPath<StartAnswers, Bool>) -> Binding<Bool> {
        Binding(get: { answers[keyPath: path] }, set: { isOn in let tap = taps.begin(path); Task { await set(path, isOn, tap) } })
    }

    private func set(_ path: WritableKeyPath<StartAnswers, Bool>, _ isOn: Bool, _ tap: Turn) async {
        if isOn {
            let isAllowed = await Reminders.requestPermission()
            guard tap.isCurrent else { return }
            guard isAllowed else { isDenied = true; denials += 1; return }
        }
        isDenied = false
        answers[keyPath: path] = isOn
    }
}
