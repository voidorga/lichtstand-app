#if DEBUG
import LichtstandKit
import SwiftUI

/// Probe für `Kanarienprobe`: ein Foto und ein geteiltes Bild am letzten Krafttraining. Der Vergleich beider Durchgänge zeigt auch, ob irgendwo steht, dass es sie gibt.
extension Kanarienprobe {
    static let trainingsfoto = Kanarienprobe(
        clear: { model in if let id = owner(model) { Trainingsfotos.shared.removeAll(of: id, model) } },
        fill: { model in
            guard let id = owner(model), let photo = FotoBeispiel.berge.data.flatMap({ Fotoleser.whole($0, for: .training) }) else { return false }
            let store = Trainingsfotos.shared.store(model)
            guard (try? store.add(photo, to: id, .training, date: Date())) != nil, (try? store.addShared(photo, to: id, .training, date: Date())) != nil else { return false }
            Trainingsfotos.shared.load(id, model)
            return true
        },
        arrived: { model in owner(model).map { !Trainingsfotos.shared.photos(of: $0).isEmpty && !Trainingsfotos.shared.shared(of: $0).isEmpty } ?? false },
        words: [FotoBeispiel.mark, "beispielfotos", "geteilt.jpg"])

    private static func owner(_ model: AppModel) -> UUID? { model.finishedSessions.max { $0.start < $1.start }?.id }
}
#endif
