import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

// Zeilen und kleine Blätter für Name, Tag, Zeit und Dauer, gemeinsam für „Bearbeiten“ und „Nachtragen“.

/// Rechts in der Zeile: der Wert und ein Pfeil.
struct TrainingWert: View {
    let text: String
    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            Text.ganz(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.bright).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            FitnessPfeil()
        }
    }
}

/// Eine Angabe, die sich in einem Blatt ändern lässt.
struct TrainingAngabe: View {
    let title: String, value: String, symbol: String, action: () -> Void
    init(_ title: String, value: String, symbol: String, action: @escaping () -> Void) { self.title = title; self.value = value; self.symbol = symbol; self.action = action }
    var body: some View {
        Button(action: action) { FitnessZeile(title, detail: "", symbol: symbol) { TrainingWert(text: value) } }
            .buttonStyle(.tap).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(title).accessibilityValue(value)
    }
}

/// Eine Angabe zum Auswählen aus einem Menü.
struct TrainingAuswahl<Value: Hashable>: View {
    let title: String, value: String, symbol: String, options: [(value: Value, name: String)]
    @Binding var selection: Value
    var body: some View {
        Menu {
            Picker(title, selection: $selection.haptic(.select)) { ForEach(options, id: \.value) { option in Text(option.name).tag(option.value) } }
        } label: { FitnessZeile(title, detail: "", symbol: symbol) { TrainingWert(text: value) } }
            .buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(value)
    }
}

struct TrainingNameBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let prompt: String, save: (String) -> Void
    @State private var text: String
    @FocusState private var isFocused: Bool
    init(name: String, prompt: String, save: @escaping (String) -> Void) { self.prompt = prompt; self.save = save; _text = State(initialValue: name) }

    var body: some View {
        CompactSheet("Name", look: .fitness) {
            TextField(leise: prompt, text: $text).submitLabel(.done).focused($isFocused).accessibilityLabel("Name des Trainings").fitnessFeld().tippKasten($isFocused).onSubmit(finish)
        } actions: {
            Button(ganz: "Fertig", action: finish).buttonStyle(.fitness)
        }
        .onAppear { isFocused = true }
    }
    private func finish() { save(text.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
}

struct TrainingTagBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let range: ClosedRange<DayKey>, save: (DayKey) -> Void
    @State private var day: DayKey
    init(day: DayKey, range: ClosedRange<DayKey>, save: @escaping (DayKey) -> Void) { self.range = range; self.save = save; _day = State(initialValue: day) }

    var body: some View {
        CompactSheet("Tag", look: .fitness) { PlanKalender(day: $day, range: range) } actions: {
            Button(ganz: "Fertig") { save(day); dismiss() }.buttonStyle(.fitness)
        }
    }
}

/// Beginn, auf Wunsch auch das Ende.
struct TrainingZeitBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let save: (TrainingSpan) -> Void
    private let hasEnd: Bool
    @State private var span: TrainingSpan
    init(span: TrainingSpan, hasEnd: Bool, save: @escaping (TrainingSpan) -> Void) { self.save = save; self.hasEnd = hasEnd; _span = State(initialValue: span) }

    var body: some View {
        CompactSheet(hasEnd ? "Zeit" : "Beginn", look: .fitness) {
            if hasEnd {
                VStack(spacing: 0) {
                    picker("Beginn", $span.start)
                    Theme.Fitness.line.frame(height: 1).padding(.leading, Theme.Space.l).accessibilityHidden(true)
                    picker("Ende", $span.end)
                }
                .background(Theme.Fitness.group, in: .rect(cornerRadius: 26, style: .continuous))
            } else {
                DatePicker("Beginn", selection: $span.start, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden().environment(\.locale, TrainingText.german).frame(maxWidth: .infinity)
            }
        } actions: {
            Button(ganz: "Fertig") { save(hasEnd ? span.sorted() : span); dismiss() }.buttonStyle(.fitness)
        }
    }

    private func picker(_ title: String, _ date: Binding<Date>) -> some View {
        DatePicker(selection: date, displayedComponents: .hourAndMinute) { Text.ganz(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text) }
            .environment(\.locale, TrainingText.german).padding(.horizontal, Theme.Space.l).frame(minHeight: 62)
    }
}

struct TrainingDauerBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let save: (Int) -> Void
    @State private var minutes: Int
    init(minutes: Int, save: @escaping (Int) -> Void) { self.save = save; _minutes = State(initialValue: minutes) }

    private static let usual = [30, 45, 60, 75, 90, 120]

    var body: some View {
        CompactSheet("Dauer", look: .fitness) {
            VStack(spacing: Theme.Space.l) {
                Stepper(value: $minutes.haptic(.select), in: 5...600, step: 5) {
                    Text.ganz(AuswertungText.duration(Double(minutes)), spoken: AuswertungText.spokenDuration(Double(minutes))).scaledFigure(28, relativeTo: .title).foregroundStyle(Theme.text)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: Theme.Space.s)], spacing: Theme.Space.s) {
                    ForEach(Self.usual, id: \.self) { value in TrainingWahl("\(value) min", isOn: minutes == value) { minutes = value } }
                }
            }
        } actions: {
            Button(ganz: "Fertig") { save(minutes); dismiss() }.buttonStyle(.fitness)
        }
    }
}

extension TrainingSpan {
    /// Warum sich diese Zeit nicht sichern lässt.
    static func text(_ problem: Problem, _ span: TrainingSpan) -> String {
        switch problem {
        case .future: "Das Training wäre erst um \(Format.clock(span.end)) zu Ende."
        case .tooLong: "Das wären über zwölf Stunden. Stimmen Beginn und Ende?"
        }
    }
    /// So weit zurück lässt sich ein Tag wählen.
    static func days(with day: DayKey) -> ClosedRange<DayKey> { min(day, DayKey.today.adding(-3650))...max(day, .today) }
}
