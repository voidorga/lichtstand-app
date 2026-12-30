#if DEBUG
import Foundation
import LichtstandAktionen
import LichtstandKit

/// `-plan-wartet`: ein laufender Plan, dessen heutige Einheit nur ein Training aus Apple Health belegt, und ein offenes Gespräch mit dem
/// Vorschlag, ihn zu pausieren. Zusammen mit `-laden-haelt` lässt sich „Übernehmen“ antippen, bevor das Training gelesen ist.
@MainActor enum Ladeprobe {
    /// Sobald die eigenen Daten da sind.
    static func prepare(_ model: AppModel) {
        let today = DayKey.today, now = Gespraeche.now
        let units = [PlannedWorkout(weekday: today.weekday, title: "Lauf am See", kind: .running, targetMinutes: 30), PlannedWorkout(weekday: 1, title: "Langer Lauf", kind: .running)]
        let plan = TrainingPlan(name: "Laufplan", start: today.trainingMonday, weeks: [[units[0]], [units[1]]], status: .active)
        let record = ChangeRecord(id: UUID(), date: now, source: .assistant, actionID: "set_plan_status", summary: "Plan „Laufplan“ pausieren", state: .waiting,
                                  arguments: ["plan_id": .string(plan.id.uuidString), "status": "paused"])
        var talk = Conversation(at: now.addingTimeInterval(-600), usesMemory: true, provider: .claude, isThorough: false, persona: .calm, sharing: "")
        var answer = Conversation.Item(isQuestion: false, text: "")
        answer.parts = [.text("Dann machen wir eine Pause."), .change(record.id)]
        talk.items = [Conversation.Item(isQuestion: true, text: "Ich brauche eine Pause vom Laufen."), answer]
        let new = talk
        model.update(\.plans, recompute: false) { $0 = [plan] }
        model.update(\.changes, recompute: false) { $0 = [record] }
        model.update(\.talks, recompute: false) { $0.removeAll(); $0.put(new) }
        Gespraeche.shared.open(new.id, model)
    }

    /// Was Apple Health liefert, mit dem Lauf von heute, der letzten Nacht oder zwei Wochen Bewegung.
    static func completed(_ records: [DayKey: DayRecord]) -> [DayKey: DayRecord] {
        var all = records
        let today = DayKey.today, start = today.start()
        if Pruefansicht.hasWaitingPlan {
            all[today, default: DayRecord(day: today)].workouts.append(Workout(kind: .running, start: start.addingTimeInterval(3600), end: start.addingTimeInterval(5400)))
        }
        if Pruefansicht.hasNight {
            all[today, default: DayRecord(day: today)].sleep = SleepSession(segments: [SleepSegment(start: start.addingTimeInterval(-3600), end: start.addingTimeInterval(21_600), stage: .core)])
        }
        if Pruefansicht.hasMovement {
            for back in 1...14 {
                let day = today.adding(-back)
                all[day, default: DayRecord(day: day)].steps = 8400
                all[day]?.basalKcal = 1780; all[day]?.activeKcal = 620
            }
        }
        return all
    }
}
#endif
