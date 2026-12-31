#if DEBUG
import LichtstandKit
import SwiftUI

/// Nur für Bilder und Tests: ein beendetes Beispieltraining mit fünf Fotos, als Fotoseite oder auf der Seite des Trainings.
struct TrainingsfotosBeispiel: View {
    let showsDetail: Bool
    @Environment(AppModel.self) private var model
    @State private var isReady = false

    var body: some View {
        Group {
            if isReady, let workout, let session = model.strengthSession(for: workout) {
                if showsDetail { TrainingDetailView(workout: workout) } else { TrainingsfotosSeite(training: session.id) }
            } else { Color.clear }
        }
        .task(id: model.phase == .ready) {
            guard model.phase == .ready, !isReady, let workout, let session = model.strengthSession(for: workout) else { return }
            for index in 0..<5 {
                guard let data = (index.isMultiple(of: 2) ? FotoBeispiel.berge : .see).data, let read = await FotoEingang.read(data, date: session.start.addingTimeInterval(Double(index + 1) * 420)) else { return }
                _ = try? await Trainingsfotos.shared.add(read.photo, to: session.id, date: read.date, model, generation: model.dataGeneration)
            }
            isReady = true
        }
    }

    private var workout: Workout? { model.allWorkouts.first { model.strengthSession(for: $0) != nil } }
}
#endif
