import LichtstandKit
import LichtstandUI
import SwiftUI

// Die Fragen der Einrichtung. Jede schreibt nur in den Entwurf, gezählt wird erst nach „Weiter“.

struct StartName: View {
    @Binding var name: String

    var body: some View {
        StartSeite(title: "Wie heißt du?", text: "Damit begrüßt dich Lichtstand. Dein Name bleibt auf dem iPhone.") {
            StartFeld { NameFeld(name: $name, box: $0) }
        }
    }
}

struct StartGeburtstag: View {
    @Binding var birthday: Date
    private var range: ClosedRange<Date> { DayKey.today.adding(-365 * 110).start()...DayKey.today.start() }

    var body: some View {
        StartSeite(title: "Wann bist du geboren?", text: "Dein Alter bestimmt Pulszonen und Schlafbedarf.") {
            DatePicker(selection: $birthday, in: range, displayedComponents: .date) { Text.ganz("Geburtsdatum") }
                .datePickerStyle(.wheel).labelsHidden().environment(\.locale, Locale(identifier: "de_DE")).frame(maxWidth: .infinity)
        }
    }
}

struct StartGeschlecht: View {
    @Binding var sex: Sex?
    private static let options: [StartAuswahl<Sex>.Option] = [.init(value: .female, name: "Weiblich"), .init(value: .male, name: "Männlich"), .init(value: .unspecified, name: "Keine Angabe")]

    var body: some View {
        StartSeite(title: "Dein biologisches Geschlecht?", text: "Danach richten sich Kalorienziel und Vergleichswerte. Ohne Angabe gelten mittlere Werte.") {
            StartAuswahl(options: Self.options, selection: $sex)
        }
    }
}

struct StartKoerper: View {
    @Binding var height: Double?
    @Binding var weight: Double?

    var body: some View {
        StartSeite(title: "Wie groß und schwer bist du?", text: "Daraus entsteht dein Kalorienziel. Das Gewicht zählt als Messung von heute.") {
            VStack(spacing: 10) {
                StartFeld { ZahlFeld(title: "Größe", unit: "cm", range: 100...230, value: $height, box: $0) }
                StartFeld { ZahlFeld(title: "Gewicht", unit: "kg", range: 20...350, value: $weight, box: $0) }
            }
        }
    }
}

struct StartSchwerpunkt: View {
    @Binding var focus: Focus?
    private var options: [StartAuswahl<Focus>.Option] {
        Focus.allCases.map { StartAuswahl<Focus>.Option(value: $0, name: $0.name, symbol: $0.symbol, color: $0.color) }
    }

    var body: some View {
        StartSeite(title: "Was ist dir am wichtigsten?", text: "Das steht in deiner Übersicht als Erstes unter den Ringen.") {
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
    @State private var isDenied = false
    /// Je Schalter zählt der letzte Tipp, auch während die Erlaubnis noch aussteht.
    @State private var taps = Turns<WritableKeyPath<StartAnswers, Bool>>()

    var body: some View {
        StartSeite(title: "Willst du erinnert werden?", text: "Beides lässt sich später in den Einstellungen ändern.") {
            VStack(spacing: 10) {
                StartSchalter(symbol: "sunrise.fill", color: Theme.load, title: "Morgenbericht", text: "Morgens, sobald deine Nacht ausgewertet ist.", isOn: binding(\.remindsMorning))
                StartSchalter(symbol: "bed.double.fill", color: Theme.sleep, title: "Zeit fürs Bett", text: "Eine halbe Stunde vor deiner Schlafenszeit.", isOn: binding(\.remindsBedtime))
                if isDenied {
                    Text.ganz("iOS zeigt keine Mitteilungen von Lichtstand. Schalte sie in den iPhone-Einstellungen ein.").font(.footnote).foregroundStyle(Theme.attention)
                        .multilineTextAlignment(.center)
                    Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } } label: {
                        Text.ganz("iPhone-Einstellungen öffnen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                    .buttonStyle(TextButtonStyle())
                }
            }
        }
    }

    private func binding(_ path: WritableKeyPath<StartAnswers, Bool>) -> Binding<Bool> {
        Binding(get: { answers[keyPath: path] }, set: { isOn in let tap = taps.begin(path); Task { await set(path, isOn, tap) } })
    }

    private func set(_ path: WritableKeyPath<StartAnswers, Bool>, _ isOn: Bool, _ tap: Turn) async {
        if isOn {
            let isAllowed = await Reminders.requestPermission()
            guard tap.isCurrent else { return }
            guard isAllowed else { isDenied = true; return }
        }
        isDenied = false
        answers[keyPath: path] = isOn
    }
}
