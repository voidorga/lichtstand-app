import Foundation
import LichtstandAktionen
import LichtstandKit
import Observation
import SwiftUI

/// Welche Hauptseite offen ist und welches Sheet darüber liegt.
@MainActor @Observable
final class AppRouter {
    enum Section: Hashable { case heute, tagebuch, training, koerper }
    enum Sheet: Identifiable {
        case eintrag(SchnellZiel), assistent, einstellungen, aenderungen, plan(UUID), routine(Routine), score(DayScore)
        /// Frage nach der letzten Nacht, mit dem Tag der Antworten.
        case nacht(DayKey)
        /// Das laufende Krafttraining. Jedes andere Blatt macht daraus die kleine Leiste.
        case kraft(KraftSteuerung)
        var id: String {
            switch self {
            case .eintrag(let target): "eintrag \(target.id)"
            case .assistent: "assistent"
            case .einstellungen: "einstellungen"
            case .aenderungen: "aenderungen"
            case .plan(let id): "plan \(id)"
            case .routine(let routine): "routine \(routine.id)"
            case .nacht(let day): "nacht \(day)"
            case .score(let score): "score \(score.id)"
            case .kraft(let control): "kraft \(control.id)"
            }
        }
        var isScore: Bool { if case .score = self { true } else { false } }
        var isTraining: Bool { if case .kraft = self { true } else { false } }
    }
    var section: Section
    /// Reihenfolge der Blätter. Von außen öffnet `show`, das gilt auch, während noch eines schließt.
    private var flow = SheetFlow<Sheet>() {
        didSet {
            if flow.sheet != nil || flow.next != nil { closeEntryMenu() }
            // Erst im nächsten Durchlauf, wie `barShowsClose`.
            let isOpen = flow.sheet?.isTraining == true
            if isOpen != oldValue.sheet?.isTraining ?? false { DispatchQueue.main.async { self.showsTraining = self.sheet?.isTraining == true } }
        }
    }
    var sheet: Sheet? {
        get { flow.sheet }
        set { flow.sheet = newValue }
    }
    /// Das Training liegt groß über der App. Die kleine Leiste darunter ist dann für VoiceOver nicht da, sonst stünde alles doppelt da.
    private(set) var showsTraining = false
    /// Das Menü hinter dem Plus ist offen. Kein Blatt: Es gehört zur Leiste, siehe `eintragMenue`. Jedes Blatt schließt es, siehe `flow`.
    private(set) var isEntryMenuOpen = false {
        didSet { if oldValue != isEntryMenuOpen { DispatchQueue.main.async { self.barShowsClose = self.isEntryMenuOpen } } }
    }
    /// Dasselbe für die Leiste, immer erst im nächsten Durchlauf. Ändert es sich mitten in einer Geste oder während iOS die Leiste nach dem Plus fragt,
    /// erfährt `RootView` nichts davon: Das Menü war zu, das X und die fehlende Frageleiste blieben stehen (gemessen auf iOS 26 und 27).
    private(set) var barShowsClose = false
    private var menuChanged: ContinuousClock.Instant?
    /// Rückmeldung nach einem Eintrag über das Plus, siehe `eintragMeldung`.
    var entryHint: TagebuchHinweis?
    /// Kommt, sobald das offene Blatt zu ist.
    var next: Sheet? { flow.next }
    /// Frage, mit der das Gespräch beginnt. Der Assistent nimmt sie heraus, sobald er offen ist.
    var question: CoachQuestion?
    /// Die Frage gehört in ein eigenes Gespräch.
    var startsNewTalk = false
    /// Check-in, den der Assistent öffnet, sobald er zu sehen ist.
    var checkIn: CheckInNotice.Target?
    /// Karte vom Assistenten, zu der die Frage gehört.
    var card: AssistantCard?
    /// Zählt, wie oft das letzte Blatt zu war und keines folgte.
    private(set) var timesClear = 0
    init(section: Section = .heute) { self.section = section }

    /// So lange zählt ein weiterer Tipp auf das Plus noch nicht.
    var plusPause: Duration {
        guard let menuChanged else { return .zero }
        return max(.milliseconds(500) - menuChanged.duration(to: .now), .zero)
    }
    /// Das Plus öffnet das Menü und schließt es als X. So kurz danach gilt ein Tipp als zweiter eines Doppeltipps.
    func toggleEntryMenu() {
        if plusPause > .zero { return }
        menuChanged = .now
        // Eine Meldung vom letzten Eintrag läge sonst über den Knöpfen.
        if !isEntryMenuOpen { entryHint = nil }
        isEntryMenuOpen.toggle()
    }
    /// Die halbe Sekunde zählt erst, wenn das Menü zu sehen ist, auch wenn die App beim Aufbau hängt.
    func entryMenuAppeared() { menuChanged = .now }
    func closeEntryMenu() { isEntryMenuOpen = false }

    /// Schließt erst jedes offene Blatt. Über einem zweiten Blatt ginge auf der Planseite kein Menü auf: iOS baut das untere dabei neu,
    /// die Seite darüber beginnt von vorn und schließt, was sie gerade geöffnet hat.
    /// Aus dem Gespräch geöffnet, geht es danach dort weiter.
    func openAlone(_ wanted: Sheet) {
        var origin: Sheet?
        if case .assistent = sheet { origin = .assistent }
        flow.openAlone(wanted, returningTo: origin)
    }
    /// Ein Blatt ist ganz zu. Jetzt kommt das gewünschte, danach das Gespräch, aus dem es kam.
    func closed() { flow.closed(); if sheet == nil, next == nil { timesClear += 1 } }
    /// Aus Belastung, Erholung oder Schlaf heraus schließt erst deren Blatt und kommt danach wieder. Das Training kommt nicht von selbst wieder, es steht
    /// dann als Leiste da. Ist es schon offen, tut ein weiterer Tipp nichts.
    func show(_ wanted: Sheet) {
        if wanted.isTraining || sheet?.isTraining == true {
            if sheet?.id != wanted.id { flow.replace(with: wanted) }
            return
        }
        guard let sheet, sheet.isScore else { flow.show(wanted); return }
        if !wanted.isScore { flow.openAlone(wanted, returningTo: sheet) }
    }

    /// Öffnet das Gespräch, auf Wunsch gleich mit einer Frage.
    func ask(_ question: CoachQuestion? = nil, inNewTalk: Bool = false) { startsNewTalk = inNewTalk; self.question = question; show(.assistent) }
    func open(_ target: CheckInNotice.Target) { checkIn = target; show(.assistent) }
    /// Immer in einem eigenen Gespräch.
    func ask(about card: AssistantCard) { self.card = card; show(.assistent) }
}
