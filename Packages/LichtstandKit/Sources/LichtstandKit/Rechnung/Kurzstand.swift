import Foundation

public extension Snapshot {
    /// Kompakter Stand eines Tages für Widgets und Watch.
    init(output: EngineOutput, day: DayKey, record: DayRecord?, profile: UserProfile, now: Date) {
        let r = output.days[day]
        self.init(day: day, updated: now, sleep: r?.sleep?.score, recovery: r?.recovery?.score, load: r?.load?.score, targetLow: r?.load?.targetLow, targetHigh: r?.load?.targetHigh,
                  stress: r?.stress?.shown, energy: r?.energy?.current, sleepMinutes: r?.sleep?.asleepMinutes, needMinutes: r?.sleep?.needMinutes,
                  energyCurve: r?.energy?.curve ?? [], stressCurve: r?.stress?.curve ?? [],
                  headline: r?.recovery?.headline ?? r?.sleep?.headline ?? r?.load?.headline ?? (r?.onlyEstimated.isEmpty == false ? "Deine Werte sind noch geschätzt" : "Noch keine Werte für diesen Tag"),
                  waterMl: record?.waterMl ?? r?.nutrition?.waterMl ?? 0, waterGoalMl: profile.waterGoalMl, bedtime: r?.sleep?.tonight.bedtime, tonightNeedMinutes: r?.sleep?.tonight.needMinutes)
        stressIsAverage = r?.stress?.showsAverage ?? false
        func estimate(_ kind: RingKind) -> Double? { r?.reading(kind).flatMap { $0.isEstimated ? $0.value : nil } }
        estimates = Estimates(load: estimate(.load), recovery: estimate(.recovery), sleep: estimate(.sleep))
    }
}
