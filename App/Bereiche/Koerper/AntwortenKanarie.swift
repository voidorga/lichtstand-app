#if DEBUG
import LichtstandKit
import SwiftUI

/// Probe für `Kanarienprobe`: Rauchen und Alkohol aus der Einrichtung des biologischen Alters.
extension Kanarienprobe {
    static let antworten = Kanarienprobe(
        clear: { model in model.update(\.profile, recompute: false) { $0.lifestyle = nil } },
        fill: { model in
            model.update(\.profile, recompute: false) { $0.lifestyle = Lifestyle(smoking: .former(stopped: 2023, perDay: 37), drinking: .current(perWeek: 41), isDone: true) }
            return true
        },
        // Auf der Seite muss sich das Alter ändern, sonst wäre die Probe blind.
        arrived: { model in model.output.bioAge.map { $0.biological != model.output.shareableBioAge?.biological } == true },
        words: ["rauchfrei seit", "kein Alkohol mehr"])
}
#endif
