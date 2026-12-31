#if DEBUG
import LichtstandKit
import SwiftUI

/// Nur für Bilder und Tests: ein beendetes Beispieltraining mit fünf Fotos, als Fotoseite, auf der Seite des Trainings oder zum Teilen.
struct TrainingsfotosBeispiel: View {
    let showsDetail: Bool
    var isShare = false
    /// `-ohne-fotos`: das Training hat keine. `-langer-name`: ein langer Titel, zehn Übungen und über eine Stunde.
    private static let isBare = Pruefansicht.arguments.contains("-ohne-fotos"), isLong = Pruefansicht.arguments.contains("-langer-name")
    @Environment(AppModel.self) private var model
    @State private var isReady = false

    var body: some View {
        Group {
            if isReady, let workout, let session = model.strengthSession(for: workout) {
                if isShare { TeilenInhalt(session: Self.isLong ? long(session) : session, first: nil) } else if showsDetail { TrainingDetailView(workout: workout) } else { TrainingsfotosSeite(training: session.id) }
            } else { Color.clear }
        }
        .task(id: model.phase == .ready) {
            guard model.phase == .ready, !isReady, let workout, let session = model.strengthSession(for: workout) else { return }
            for index in 0..<(Self.isBare ? 0 : 5) {
                guard let data = (FotoBeispiel.isBright ? FotoBeispiel.hell : index.isMultiple(of: 2) ? .berge : .see).data, let read = await FotoEingang.read(data, date: session.start.addingTimeInterval(Double(index + 1) * 420)) else { return }
                _ = try? await Trainingsfotos.shared.add(read.photo, to: session.id, date: read.date, model, since: Trainingsfotos.shared.moment(model))
            }
            isReady = true
        }
    }

    private func long(_ session: StrengthSession) -> StrengthSession {
        var long = session
        long.title = "Oberkörper, Rumpf und Schulterbeweglichkeit am Abend"
        // Dieselben erledigten Sätze an zehn verschiedenen Übungen.
        let sets = session.blocks.first?.sets ?? []
        long.blocks = model.exercises.sorted { ($0.name.count, $0.name) > ($1.name.count, $1.name) }.prefix(10).map { ExerciseBlock(exerciseID: $0.id, sets: sets) }
        return long
    }

    private var workout: Workout? { model.allWorkouts.first { model.strengthSession(for: $0) != nil } }
}
#endif
