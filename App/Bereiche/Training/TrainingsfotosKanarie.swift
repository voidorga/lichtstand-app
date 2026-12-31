#if DEBUG
import LichtstandKit
import SwiftUI

/// Probe für `Kanarienprobe`: ein Foto am letzten Krafttraining. Der Vergleich beider Durchgänge zeigt auch, ob irgendwo steht, dass es eins gibt.
extension Kanarienprobe {
    static let trainingsfoto = Kanarienprobe(
        clear: { model in if let id = owner(model) { Trainingsfotos.shared.removeAll(of: id, model) } },
        fill: { model in
            guard let id = owner(model), let photo = FotoBeispiel.berge.data.flatMap({ Fotoleser.whole($0, for: .training) }) else { return false }
            guard (try? Trainingsfotos.shared.store(model).add(photo, to: id, .training, date: Date())) != nil else { return false }
            Trainingsfotos.shared.load(id, model)
            return true
        },
        arrived: { model in owner(model).map { !Trainingsfotos.shared.photos(of: $0).isEmpty } ?? false },
        words: [FotoBeispiel.mark, "beispielfotos"])

    private static func owner(_ model: AppModel) -> UUID? { model.finishedSessions.max { $0.start < $1.start }?.id }
}
#endif
