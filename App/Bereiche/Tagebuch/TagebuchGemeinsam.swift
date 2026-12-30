import LichtstandKit
import LichtstandUI
import SwiftUI

// Kleine Helfer für Journal, Ernährung und Schnelleintrag.

enum TagebuchDatum {
    private static let german = Date.FormatStyle(locale: Locale(identifier: "de_DE"))

    static func noon(_ day: DayKey) -> Date { day.start().addingTimeInterval(43_200) }
    static func month(_ day: DayKey) -> String { noon(day).formatted(german.month(.abbreviated).year()) }
    /// „Mo.“, für die Wochenleiste.
    static func weekday(_ day: DayKey) -> String { noon(day).formatted(german.weekday(.short)) }
    static func short(_ day: DayKey) -> String { noon(day).formatted(german.day().month(.wide)) }
    static func long(_ day: DayKey) -> String { noon(day).formatted(german.weekday(.wide).day().month(.wide)) }

    /// `today` ist `AppModel.day`: Nur der wird um Mitternacht neu gezeichnet.
    static func title(_ day: DayKey, today: DayKey) -> String {
        if day == today { return "Heute" }
        if day == today.adding(-1) { return "Gestern" }
        return long(day)
    }

    /// Für den Satz „Eintrag für …“.
    static func inSentence(_ day: DayKey, today: DayKey) -> String {
        if day == today { return "heute" }
        if day == today.adding(-1) { return "gestern" }
        return long(day)
    }

    /// Zeitpunkt für einen Eintrag: heute jetzt, an früheren Tagen die angegebene Stunde.
    static func moment(on day: DayKey, hour: Int = 12) -> Date {
        day == .today ? Date() : day.start().addingTimeInterval(Double(hour) * 3600)
    }

    /// Vorschlag für eine Mahlzeit. Blieb das Blatt über Mitternacht offen, gilt die Zeit, zu der es aufging, nicht 12 Uhr.
    static func moment(on day: DayKey, opened: Date) -> Date {
        day != .today && DayKey(opened) == day ? opened : moment(on: day)
    }
}

/// Überschrift in einem Formular mit der Erklärung hinter dem „i“ statt als Kleintext darunter.
struct InfoKopf: View {
    let title: String
    /// Worum es in der Erklärung geht, falls die Überschrift mehr nennt.
    var topic: String?
    let paragraphs: [String]

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Text.ganz(title)
            Spacer(minLength: 0)
            InfoButton(topic ?? title, paragraphs: paragraphs).infoAtEdge()
        }
    }
}

/// Uhrzeit einer Mahlzeit, höchstens jetzt.
struct TagebuchUhrzeit: View {
    let day: DayKey
    /// Nennt der Eintrag schon eine spätere Zeit, bleibt sie wählbar.
    var latest: Date?
    @Binding var date: Date

    private var limit: Date {
        let now = min(Date(), day.adding(1).start().addingTimeInterval(-60))
        return max(date, latest ?? now, now)
    }

    var body: some View {
        DatePicker("Uhrzeit", selection: $date, in: day.start()...limit, displayedComponents: .hourAndMinute)
            .foregroundStyle(Theme.text).tint(Theme.accent).formularZeile()
    }
}

/// Nennt im Blatt den Tag des Eintrags, wenn er nicht heute ist, auch wenn das Blatt über Mitternacht offen blieb.
struct TagebuchTagHinweis: View {
    @Environment(AppModel.self) private var model
    let day: DayKey

    var body: some View {
        if day != model.day {
            Text.ganz("Eintrag für \(TagebuchDatum.inSentence(day, today: model.day))").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
        }
    }
}

enum TagebuchZahl {
    /// Liest „12,5“ wie „12.5“; leer oder ungültig ergibt `nil`.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value.isFinite, value >= 0 else { return nil }
        return value
    }

    /// Menge eines Lebensmittels: über 0 und höchstens 5.000 g.
    static func grams(_ text: String) -> Double? { parse(text).flatMap { $0 > 0 && $0 <= 5000 ? $0 : nil } }

    static func text(_ value: Double) -> String {
        Format.number(value, digits: value == value.rounded() ? 0 : 1)
    }

    /// Wie `text`, aber ohne Tausenderpunkt, damit `parse` den Wert wieder lesen kann.
    static func input(_ value: Double, digits: Int = 1) -> String {
        if value == value.rounded() { return String(Int(value)) }
        var text = String(format: "%.\(digits)f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text.replacingOccurrences(of: ".", with: ",")
    }
}

extension AppModel {
    /// Der Skalen-Eintrag für die Stimmung, falls es ihn gibt.
    var moodTag: JournalTag? {
        data.tags.first { tag in
            tag.input == .scale && (tag.id.lowercased().contains("mood") || tag.id.lowercased().contains("stimmung") || tag.name.lowercased().contains("stimmung"))
        }
    }

    /// Skala von „Sehr schlecht“ bis „Sehr gut“ statt von wenig bis viel.
    func isMoodScale(_ tag: JournalTag) -> Bool { tag.id == moodTag?.id || tag.id == DefaultTags.morningFeeling.id }

    /// Speichert die Stimmung und legt den Eintrag an, falls er fehlt.
    func saveMood(_ value: Int, on day: DayKey) {
        let tag: JournalTag
        if let existing = moodTag {
            tag = existing
        } else {
            let created = JournalTag(id: "mood", name: "Stimmung", symbol: "face.smiling", input: .scale, daypart: .evening)
            update(\.tags, recompute: false) { $0.append(created) }
            tag = created
        }
        if !tag.isActive {
            update(\.tags, recompute: false) { list in
                if let index = list.firstIndex(where: { $0.id == tag.id }) { list[index].isActive = true }
            }
        }
        setEntry(tag.id, on: day, value: Double(value))
    }

    /// Holt eine Fehlermeldung ab, damit sie im offenen Sheet erscheint statt dahinter.
    func takeNotice() -> String? {
        let message = notice
        notice = nil
        return message
    }
}

enum TagebuchSkala {
    static let faces = ["😞", "🙁", "😐", "🙂", "😄"]

    static func word(_ value: Int, isMood: Bool) -> String {
        let mood = ["Sehr schlecht", "Schlecht", "Mittel", "Gut", "Sehr gut"]
        let amount = ["Sehr wenig", "Wenig", "Mittel", "Viel", "Sehr viel"]
        let words = isMood ? mood : amount
        return words[min(max(value, 1), 5) - 1]
    }
}

extension JournalTag.Category {
    var title: String {
        switch self {
        case .everyday: "Alltag"
        case .night: "Nacht"
        }
    }
}

/// Rückmeldung nach einer Aktion. In Blättern außen an `CompactSheet` oder `NavigationStack` anbringen, sonst verschwindet sie beim Seitenwechsel.
struct TagebuchHinweis: Equatable {
    var text: String
    var isError = false
    /// Nach einer Änderung am Essen: was sie mit dem Score gemacht hat.
    var score: FoodScoreChange?
    /// Das Getränk, das „Rückgängig“ zurücknimmt. Den Knopf gibt es nur mit `undo`, siehe `tagebuchHinweis`.
    var entry: LocalValue?
    var id = UUID()

    /// Dasselbe für VoiceOver.
    var spoken: String {
        guard let score else { return text }
        let change = score.difference, reason = score.reasonText.map { ". \($0)" } ?? ""
        guard let after = score.after else { return "\(text). \(change) Punkte für den Essen-Score\(reason)" }
        guard change != 0 else { return "\(text). Essen-Score \(after)\(reason)" }
        return "\(text). Essen-Score \(after), um \(abs(change)) \(change < 0 ? "gesunken" : "gestiegen")"
    }
}

private struct TagebuchHinweisModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var hasVoiceOver
    @Binding var hint: TagebuchHinweis?
    let coversTitle: Bool
    /// Gesetzt an der Wurzel der App: Dort steht die Meldung über der Leiste mit den Bereichen und bekommt „Rückgängig“.
    let undo: ((LocalValue) -> Void)?

    /// So weit über dem unteren Bildschirmrand endet die Frageleiste, gemessen an Bildern der App.
    private static let bars: CGFloat = 140
    private var isOverPages: Bool { undo != nil }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: coversTitle ? .top : .bottom) {
                ZStack {
                    if let hint { capsule(hint) }
                }
                .frame(maxHeight: isOverPages ? .infinity : nil, alignment: .bottom)
                .padding(.bottom, isOverPages ? Self.bars : 0)
                .ignoresSafeArea(isOverPages ? .container : [], edges: .bottom)
                .animation(reduceMotion ? nil : .smooth, value: hint)
                // Ohne „Rückgängig“ gehen Tipps an die Seite darunter.
                .allowsHitTesting(isOverPages && hint?.entry != nil)
            }
            .haptic(.success, trigger: hint) { _, new in new?.isError == false }
            .haptic(.warning, trigger: hint) { _, new in new?.isError == true }
            .task(id: hint) {
                guard let current = hint else { return }
                AccessibilityNotification.Announcement(current.spoken).post()
                await Kurzmeldung.wait(.seconds(seconds(current)))
                if !Task.isCancelled { hint = nil }
            }
    }

    /// Über dem Titel bleibt links das X frei und rechts derselbe Platz, damit die Meldung mittig steht. In sehr großer Schrift steht sie unter dem X und
    /// nutzt die ganze Breite, sonst passten lange Fehler auch auf großen iPhones nicht aufs Blatt.
    private var margins: EdgeInsets {
        let edge = Theme.Space.l, close = Theme.Space.m + 47 + Theme.Space.s
        guard coversTitle else { return EdgeInsets(top: edge, leading: edge, bottom: edge, trailing: edge) }
        if typeSize.isAccessibilitySize { return EdgeInsets(top: close, leading: edge, bottom: 0, trailing: edge) }
        return EdgeInsets(top: Theme.Space.m, leading: close, bottom: 0, trailing: close)
    }

    /// Mit VoiceOver dauert der Weg zum Knopf länger.
    private func seconds(_ hint: TagebuchHinweis) -> Int {
        guard isOverPages, hint.entry != nil else { return hint.isError ? 6 : 4 }
        return hasVoiceOver ? 20 : 6
    }

    private func capsule(_ hint: TagebuchHinweis) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: Theme.Space.l))
        return layout {
            VStack(spacing: Theme.Space.s) {
                Label(ganz: hint.text, systemImage: hint.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").labelStyle(ZeichenUeberText())
                if let score = hint.score { ScoreAenderung(change: score).id(hint.id) }
            }
            .foregroundStyle(hint.isError ? Theme.attention : Theme.text)
            .padding(.vertical, Theme.Space.m)
            if let undo, let entry = hint.entry {
                // Die Haptik spielt die Meldung danach.
                Button(ganz: "Rückgängig") { undo(entry) }.buttonStyle(TextButtonStyle(haptic: nil)).foregroundStyle(Theme.accent).fixedSize()
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, Theme.Space.l)
        // Durch Glas allein schiene der Titel mitten in den Text.
        .background(coversTitle ? Theme.raised : .clear, in: .rect(cornerRadius: Theme.Radius.card))
        .glassEffect(.regular.tint(Theme.raised), in: .rect(cornerRadius: Theme.Radius.card))
        .padding(margins)
        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: coversTitle ? .top : .bottom).combined(with: .opacity))
    }
}

extension View {
    /// `coversTitle`: Die Meldung steht oben auf dem Titel eines `CompactSheet` statt unten auf seinen Handlungen.
    /// `undo`: nur an der Wurzel der App, siehe `eintragMeldung`.
    func tagebuchHinweis(_ hint: Binding<TagebuchHinweis?>, coversTitle: Bool = false, undo: ((LocalValue) -> Void)? = nil) -> some View {
        modifier(TagebuchHinweisModifier(hint: hint, coversTitle: coversTitle, undo: undo))
    }
}

/// Zahlenfeld mit Beschriftung und Einheit für Formulare.
struct TagebuchZahlFeld: View {
    let title: String
    let unit: String
    @Binding var text: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // Passt der Name nicht daneben, steht die Zahl darunter. Die Wahl hängt nie an der getippten Zahl, sonst verlöre das Feld beim Tippen die Tastatur.
                ViewThatFits(in: .horizontal) {
                    row
                    VStack(alignment: .leading, spacing: Theme.Space.xs) { Text.ganz(title); HStack { field.frame(maxWidth: .infinity); unitText } }
                }
            } else { row }
        }
        .formularZeile()
    }

    private var row: some View {
        HStack {
            Text.ganz(title)
            Spacer()
            field.frame(minWidth: 60, idealWidth: 110, maxWidth: 110)
            unitText
        }
    }

    private var field: some View {
        TextField(leise: "0", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel("\(title) in \(unit)")
    }

    private var unitText: some View { Text.ganz(unit).foregroundStyle(Theme.textFaint) }
}
