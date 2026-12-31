import LichtstandKit
import LichtstandUI
import SwiftUI

/// Eigene Seite für ein Ziel: X, „Sichern“ und eine Rückfrage, wenn beim Schließen Änderungen verloren gingen.
struct ZielSeite<Content: View>: View {
    let title: String
    /// Etwas weicht vom gesicherten Stand ab.
    let isChanged: Bool
    /// `false`: Eine Eingabe passt noch nicht.
    var isValid = true
    /// Die Zeilen zeigen Griffe zum Verschieben.
    var isEditing = false
    /// Was beim Schließen verloren ginge.
    var unsaved = "Dein neues Ziel ist noch nicht gesichert."
    /// Zahlenfeld der Seite. Die Zifferntastatur hat keine Taste zum Schließen, dafür steht dann „Fertig“ darüber.
    var typing: FocusState<Bool>.Binding?
    let save: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var asksToDiscard = false

    var body: some View {
        RisingPage(close: { if isChanged { asksToDiscard = true } else { dismiss() } }) {
            Form { content }
                .environment(\.editMode, .constant(isEditing ? .active : .inactive))
                .unterLeisteAusblenden().hauptknopf("Sichern", isLocked: !isChanged || !isValid) { save(); dismiss() }.lichtForm()
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        if let typing, typing.wrappedValue { Spacer(); Button("Fertig") { Haptic.tap.play(); typing.wrappedValue = false }.fontWeight(.semibold) }
                    }
                }
                .rueckfrage("Änderungen verwerfen?", isPresented: $asksToDiscard) {
                    Button("Verwerfen", role: .destructive) { Haptic.tap.play(); dismiss() }
                    Button("Abbrechen", role: .cancel) { Haptic.tap.play(); asksToDiscard = false }
                } message: { Text(verbatim: unsaved) }
        }
        .interactiveDismissDisabled(isChanged)
    }
}

/// Minus und Plus um eine große Zahl. In den Bedienungshilfe-Größen stehen beide darunter, sonst bliebe für die Zahl kein Platz.
struct ZielStufen<Figure: View>: View {
    /// Für VoiceOver, „Mehr Wasser“.
    let name: String
    let range: GoalRange
    /// `nil`: noch keine Zahl, dann sind beide Knöpfe gesperrt.
    @Binding var value: Double?
    @ViewBuilder let figure: Figure
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: Theme.Space.m) { figure; HStack { less; Spacer(minLength: Theme.Space.m); more } }
        } else {
            HStack(spacing: Theme.Space.m) { less; figure.frame(maxWidth: .infinity); more }
        }
    }

    private var less: some View { button("Weniger \(name)", "minus", up: false) }
    private var more: some View { button("Mehr \(name)", "plus", up: true) }
    private func button(_ label: String, _ symbol: String, up: Bool) -> some View {
        TagebuchRundknopf(label: label, symbol: symbol) { if let value { self.value = range.stepped(value, up: up) } }
            .disabled(value.map { !range.canStep($0, up: up) } ?? true)
    }
}

/// Große Zahl mit ihrer Einheit daneben.
struct ZielZahl: View {
    let value: String, unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text.ganz(value).scaledFigure(44, relativeTo: .largeTitle).foregroundStyle(Theme.text).contentTransition(.numericText())
            Text.ganz(unit).font(.title3.weight(.semibold)).foregroundStyle(Theme.textSoft)
        }
        .lineLimit(1).minimumScaleFactor(0.5).accessibilityElement(children: .combine)
    }
}

/// Der Satz unter der Zahl.
struct ZielSatz: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text.ganz(text).font(.subheadline).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
    }
}

extension View {
    /// Karte mit der großen Zahl in einem Formular.
    func zielKarte() -> some View { padding(.vertical, Theme.Space.m).listRowBackground(Theme.card) }
}

/// Ziele in Worten, überall gleich geschrieben.
enum ZielText {
    /// Solange Apple Health liest, wäre jede andere Aussage geraten.
    static let reading = "Deine Werte werden noch gelesen"

    static func liters(_ ml: Double) -> String { Format.number(ml / 1000, digits: ml.truncatingRemainder(dividingBy: 100) == 0 ? 1 : 2) }
    /// Eine Stelle nach dem Komma, bei feineren älteren Zielen zwei. Ohne Tausenderpunkt, damit `TagebuchZahl.parse` es wieder liest.
    static func decimal(_ value: Double) -> String {
        String(format: abs(value * 10 - (value * 10).rounded()) < 0.001 ? "%.1f" : "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }
    /// Für eine Zeile: „62 kg“, „62,5 kg“.
    static func kg(_ value: Double) -> String { "\(value == value.rounded() ? Format.number(value) : decimal(value)) kg" }
}
