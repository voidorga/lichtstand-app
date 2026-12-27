import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Fragt beim ersten Öffnen am Tag nach der letzten Nacht. Ob und für welchen Tag, entscheidet `NightQuestion`.
@MainActor
enum NachtFrage {
    private static let key = "journal.nachtfrage.1"

    /// Läuft bei jedem Aktivwerden, sobald die Daten geladen sind.
    static func askIfDue(_ model: AppModel, _ router: AppRouter) async {
        #if DEBUG
        guard Pruefansicht.asksForNight else { return }
        #endif
        // Eine angetippte Mitteilung kommt erst kurz nach dem Aktivwerden an und geht vor.
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, model.isFullyLoaded, model.data.settings.onboardingDone, !model.data.settings.demoMode,
              isFree(router), !isTraining(model),
              let day = NightQuestion.day(at: Date(), asked: asked, tags: model.data.tags, journal: model.data.journal) else { return }
        router.show(.nacht(day))
    }

    /// Das Blatt mit den Antworten dieses Tages ist zu sehen. Damit ist die Frage für den Tag danach verbraucht, auch ohne Antwort.
    static func shown(for day: DayKey) { save(day.adding(1)) }
    /// Direkt nach der Einrichtung kommt nicht noch eine Frage.
    static func skipToday() { save(.today) }

    private static var asked: DayKey? { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(DayKey.self, from: $0) } }
    private static func save(_ day: DayKey) { if let data = try? JSONEncoder().encode(day) { UserDefaults.standard.set(data, forKey: key) } }

    /// Kein Blatt offen oder unterwegs, auch keines, das eine Seite selbst geöffnet hat, und keine Mitteilung wartet.
    private static func isFree(_ router: AppRouter) -> Bool {
        let target = Mitteilungsziel.shared
        guard router.sheet == nil, router.next == nil, target.checkIn == nil, !target.opensChanges else { return false }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return !scenes.flatMap(\.windows).contains { $0.rootViewController?.presentedViewController != nil }
    }

    /// Eine vergessene Einheit von gestern hält die Frage nicht auf.
    private static func isTraining(_ model: AppModel) -> Bool {
        model.openSession.map { Date().timeIntervalSince($0.start) < 12 * 3600 } ?? false
    }
}

/// „Wie war die letzte Nacht?“: alle eingeschalteten Einträge für nachts auf einem Blatt. Jede Antwort ist sofort gespeichert.
struct NachtBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Tag der Antworten, der vor der Nacht. Bleibt, auch über Mitternacht.
    let day: DayKey

    /// „Gefühl am Morgen“ zuerst, sonst wie im Journal.
    private var tags: [JournalTag] {
        let all = model.data.tags.shown(in: .night), first = DefaultTags.morningFeeling.id
        return all.filter { $0.id == first } + all.filter { $0.id != first }
    }
    private var hasAnswer: Bool { tags.contains { model.entry($0.id, on: day) != nil } }
    private var question: String { day == model.day.adding(-1) ? "Wie war die letzte Nacht?" : "Wie war die Nacht?" }

    var body: some View {
        TagebuchBlatt(title: JournalTag.Category.night.title, detents: [.large], fitsContent: true) {
            VStack(spacing: Theme.Space.xs) {
                Text.ganz(question).font(.title2.weight(.bold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text.ganz(JournalNight.span(after: day), spoken: JournalNight.spoken(after: day)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.center)
            VStack(spacing: 10) {
                ForEach(tags) { tag in NachtZeile(tag: tag, day: day) }
            }
        } actions: {
            // Nebeneinander: Fällt „Überspringen“ nach der ersten Antwort weg, bleibt das Blatt gleich hoch.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.xs)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
            layout {
                if !hasAnswer {
                    Button(ganz: "Überspringen") { dismiss() }
                        .buttonStyle(TextButtonStyle()).font(.headline).foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity)
                }
                Button("Fertig") { dismiss() }.buttonStyle(.main)
            }
        }
        .onAppear { NachtFrage.shown(for: day) }
    }
}

/// Ein Eintrag, der sich ohne weiteres Blatt beantworten lässt.
private struct NachtZeile: View {
    @Environment(AppModel.self) private var model
    let tag: JournalTag, day: DayKey

    private var value: Double? { model.entry(tag.id, on: day)?.value }

    var body: some View {
        content.sensoryFeedback(.selection, trigger: value)
    }

    @ViewBuilder private var content: some View {
        switch tag.input {
        case .yesNo:
            TagebuchReihe(emoji: TagebuchEmoji.of(tag), title: tag.name) {
                TagebuchDreierschalter(name: tag.name, value: value) { answer($0) }
            }
        case .scale:
            card {
                TagebuchSkalaWahl(name: tag.name, selected: value.map { Int($0) }, isMood: model.isMoodScale(tag)) { picked in answer(picked.map { Double($0) }) }
            }
        case .amount(let unit, let step):
            card { amount(unit, step: step > 0 ? step : 1) }
        }
    }

    private func answer(_ value: Double?) { model.setEntry(tag.id, on: day, value: value) }

    private func card(@ViewBuilder _ control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: 10) {
                Text.ganz(TagebuchEmoji.of(tag)).font(.system(size: 19)).accessibilityHidden(true)
                Text.ganz(tag.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            control().frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
        .rowCard()
    }

    /// Ohne Antwort steht dort „–“, das erste Minus trägt 0 ein.
    private func amount(_ unit: String, step: Double) -> some View {
        HStack(spacing: Theme.Space.m) {
            TagebuchRundknopf(label: "\(tag.name): Weniger", symbol: "minus") { change(by: -step) }.disabled(value == 0)
            VStack(spacing: 0) {
                Text.ganz(value.map { TagebuchZahl.text($0) } ?? "–").scaledFigure(32, relativeTo: .title).foregroundStyle(Theme.text).contentTransition(.numericText())
                Text.ganz(unit).font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tag.name)
            .accessibilityValue(value.map { "\(TagebuchZahl.text($0)) \(unit)" } ?? "nicht beantwortet")
            TagebuchRundknopf(label: "\(tag.name): Mehr", symbol: "plus") { change(by: step) }
        }
    }

    /// Rundet auf Tausendstel wie `TagebuchMengenwahl`.
    private func change(by amount: Double) {
        answer(min(max((((value ?? 0) + amount) * 1000).rounded() / 1000, 0), 100_000))
    }
}
