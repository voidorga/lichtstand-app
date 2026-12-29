#if DEBUG
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Karten der Übersicht mit erfundenen Werten, die in den Beispieldaten nicht vorkommen. Start: `-pruefansicht uebersichtKarten`.
struct UebersichtProbe: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.section) {
                if let report = model.selected {
                    TodayVitals(vitals: Self.unusual(report.vitals))
                    StressAndEnergy(report: Self.calm(report))
                    StressAndEnergy(report: Self.averaged(report))
                    StressAndEnergy(report: Self.empty(report))
                    TodayNutrition(report: nil)
                    TodayVitals(vitals: Self.empty(report).vitals)
                }
            }
            .padding(Theme.Space.l)
        }
        .pageBackground(Theme.sleep)
    }

    /// Je Kachel ein anderer Zustand: höher, im Bereich, nicht gemessen, unter der festen Grenze, ohne Bereich und harmlos darüber.
    private static func unusual(_ vitals: [VitalReport]) -> [VitalReport] {
        vitals.map { (old: VitalReport) -> VitalReport in
            var vital = old
            func fill(_ value: Double?, _ low: Double?, _ high: Double?, _ standing: Standing) { vital.value = value; vital.low = low; vital.high = high; vital.standing = standing }
            switch vital.kind {
            case .restingHeartRate: fill(72, 50, 60, .attention)
            case .hrv: fill(60, 50, 80, .good)
            case .respiratoryRate: fill(nil, 13, 16, .unknown)
            case .oxygenSaturation: fill(90, 89, 97, .attention)
            case .wristTemperature: fill(35.5, nil, nil, .unknown)
            case .sleepDuration: fill(600, 420, 510, .okay)
            }
            return vital
        }
    }
    /// 0 ist ein echter Wert, kein fehlender.
    private static func calm(_ report: DayReport) -> DayReport {
        var report = report
        report.stress?.current = 0; report.stress?.lowest = 0; report.stress?.average = 12; report.stress?.highest = 100
        report.energy?.current = 100
        return report
    }
    private static func averaged(_ report: DayReport) -> DayReport {
        var report = report
        report.stress?.current = nil; report.stress?.lowest = 8; report.stress?.average = 45; report.stress?.highest = 78
        report.energy?.current = 0
        return report
    }
    private static func empty(_ report: DayReport) -> DayReport {
        var report = report
        report.stress = nil; report.energy = nil
        for index in report.vitals.indices { report.vitals[index].value = nil; report.vitals[index].standing = .unknown }
        return report
    }
}
#endif
