import LichtstandHealth
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Verbindet die eigenen Körperwerte mit der App. Was wohin gehört, entscheidet `BodyBook`.
extension AppModel: BodyHost {
    var isBodyDemo: Bool { showsSamples }
    var bodyGeneration: Int { dataGeneration }
    var phoneBody: [BodyResult] { data.bodyResults }
    func changePhoneBody(_ change: (inout [BodyResult]) -> Void) async throws {
        update(\.bodyResults, change)
        try await saveNow()
    }
    func beginBodyWrite() -> RecordCache.Ticket { cache.beginWrite() }
    func endBodyWrite(_ ticket: RecordCache.Ticket, _ result: BodyResult?, changed: Bool) {
        cache.endWrite(ticket, changed ? { records in if let result { records.add([result]) } } : nil)
    }

    /// Trägt ein. Was nicht nach Apple Health kam, bleibt in Lichtstand, und ein Hinweis sagt warum.
    /// `refusal`: Warum `body.ask` scheiterte.
    func enterBody(_ results: [BodyResult], refusal: (any Error)? = nil, tellsKnown: Bool = true) async {
        do {
            let outcome = try await body.add(results)
            finishBody()
            if let problem = refusal ?? outcome.problem { reportUnsynced(results.count == 1 ? "Der Eintrag" : "Ein Teil deiner Einträge", problem, perKind: true) }
            else if tellsKnown, !outcome.known.isEmpty { tell(KoerperwertText.known(outcome.known.map(\.kind)), title: "Schon eingetragen", haptic: .warning) }
        } catch { notice = "Sichern fehlgeschlagen: \(error.localizedDescription)" }
    }

    func changeBody(_ id: UUID, to new: BodyResult) async {
        do { try await body.change(id, to: new); finishBody() }
        catch { tell("Es gilt weiter der alte Wert. \(error.localizedDescription)", title: "Nicht geändert", haptic: .warning) }
    }

    func removeBody(_ result: BodyResult) async {
        do { try await body.remove(result); finishBody() }
        catch { tell("Der Eintrag ist noch da. \(error.localizedDescription)", title: "Nicht gelöscht", haptic: .warning) }
    }

    /// Mehrere Messungen am Tag mittelt Apple Health, und nach dem Löschen gilt dort vielleicht ein anderer Wert. Beides steht erst nach neuem Laden da.
    private func finishBody() {
        recalculate()
        if !showsSamples { Task { await refresh() } }
    }
}

enum KoerperwertText {
    static func known(_ kinds: [BodyKind]) -> String {
        let names = kinds.map(\.title).formatted(.list(type: .and).locale(KoerperText.german))
        return "\(names) \(kinds.count == 1 ? "steht" : "stehen") für diesen Tag schon mit demselben Wert da."
    }
    static func issue(_ issue: BodyIssue) -> String {
        switch issue {
        case .notANumber: "Hier fehlt eine Zahl, zum Beispiel 18,5."
        case .implausible(let maybe): maybe.map { "Fehlt ein Komma? Gemeint ist vielleicht \($0)." } ?? "Das kann nicht stimmen. Prüfe Komma und Einheit."
        case .incomplete: "Trag beide Werte ein, zum Beispiel 120 und 80."
        case .reversed: "Der erste Wert muss größer sein als der zweite."
        }
    }
    /// „3. Dezember“, in einem anderen Jahr mit Jahr. Bricht nicht nach dem Punkt um.
    static func day(_ day: DayKey) -> String {
        let format = Date.FormatStyle(locale: KoerperText.german).day().month(.wide)
        return day.start().formatted(day.year == DayKey.today.year ? format : format.year()).replacingOccurrences(of: ". ", with: ".\u{a0}")
    }
}

extension BodyKind {
    var symbol: String {
        switch self {
        case .weight: "scalemass.fill"
        case .bodyFat: "percent"
        case .leanMass: "figure.arms.open"
        case .muscleMass: "figure.strengthtraining.traditional"
        case .bodyWater: "drop.fill"
        case .boneMass: "figure.stand"
        case .visceralFat: "circle.dashed"
        case .waist: "ruler.fill"
        case .bmi, .ffmi: "function"
        case .muscleProtein: "figure.strengthtraining.functional"
        case .basalRate: "flame.fill"
        case .bloodPressure: "gauge.with.needle"
        case .bloodGlucose: "drop.fill"
        }
    }
    var color: Color {
        switch self {
        case .bloodPressure: Theme.accent
        case .bloodGlucose: Theme.food
        case .bodyWater: Theme.water
        default: Theme.strength
        }
    }
}

extension TrendMetric {
    /// Was man für diesen Verlauf selbst eintragen kann.
    var bodyKind: BodyKind? {
        switch self {
        case .weight: .weight
        case .bodyFat: .bodyFat
        case .leanMass: .leanMass
        case .bloodPressure: .bloodPressure
        case .bloodGlucose: .bloodGlucose
        default: nil
        }
    }
}
