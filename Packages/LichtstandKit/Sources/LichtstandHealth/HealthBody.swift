#if canImport(HealthKit)
import Foundation
import HealthKit
import LichtstandKit

// Selbst eingetragene Körperwerte. Die Rechte dafür fragt iOS erst beim ersten Eintrag ab, deshalb stehen sie nicht in `HealthTypes`.
private extension BodyKind {
    /// Datenart, Einheit und Faktor zum Wert in Lichtstand (Körperfett zählt Apple Health von 0 bis 1). Beim Blutdruck erst der obere, dann der untere.
    var parts: [(type: HKQuantityType, unit: HKUnit, factor: Double)] {
        switch self {
        case .weight: [(HKQuantityType(.bodyMass), .gramUnit(with: .kilo), 1)]
        case .bodyFat: [(HKQuantityType(.bodyFatPercentage), .percent(), 100)]
        case .leanMass: [(HKQuantityType(.leanBodyMass), .gramUnit(with: .kilo), 1)]
        case .waist: [(HKQuantityType(.waistCircumference), .meterUnit(with: .centi), 1)]
        case .bmi: [(HKQuantityType(.bodyMassIndex), .count(), 1)]
        case .bloodPressure: [(HKQuantityType(.bloodPressureSystolic), .millimeterOfMercury(), 1), (HKQuantityType(.bloodPressureDiastolic), .millimeterOfMercury(), 1)]
        case .bloodGlucose: [(HKQuantityType(.bloodGlucose), .milligramPerDeciliter, 1)]
        case .muscleMass, .bodyWater, .boneMass, .visceralFat, .ffmi, .muscleProtein, .basalRate: []
        }
    }
    static func types(_ groups: Set<HealthGroup>) -> Set<HKQuantityType> {
        Set(allCases.filter { $0.healthGroup.map(groups.contains) == true }.flatMap { $0.parts.map(\.type) })
    }
}

extension HealthProblem: BodyAccessProblem {
    public var isNeverAsked: Bool { if case .notAsked = self { true } else { false } }
}

extension HealthGateway: BodyStore {
    public func needsBodyAccess(_ groups: Set<BodyKind.HealthGroup>) async -> Bool {
        guard Self.isAvailable else { return false }
        let types = BodyKind.types(groups)
        return await withCheckedContinuation { continuation in
            store.getRequestStatusForAuthorization(toShare: types, read: types) { status, error in
                continuation.resume(returning: status == .shouldRequest || error.map(HealthProblem.isMissingAccess) == true)
            }
        }
    }

    public func requestBodyAccess(_ groups: Set<BodyKind.HealthGroup>) async throws {
        guard Self.isAvailable else { throw HealthProblem.unavailable }
        let types = BodyKind.types(groups)
        do { try await store.requestAuthorization(toShare: types, read: types) } catch { throw HealthProblem.translate(error, while: .asking) }
    }

    public func ownBody() async throws -> [BodyResult] {
        guard Self.isAvailable else { return [] }
        var all: [BodyResult] = []
        for kind in BodyKind.allCases { all += try await samples(kind, matching: HKQuery.predicateForObjects(from: HKSource.default())).compactMap { Self.result($0, kind) } }
        return all
    }

    public func body(like result: BodyResult) async throws -> [BodyResult] {
        guard Self.isAvailable else { return [] }
        let day = HKQuery.predicateForSamples(withStart: result.day.start(), end: result.day.adding(1).start(), options: .strictStartDate)
        return try await samples(result.kind, matching: day, needsAsked: false).compactMap { Self.result($0, result.kind) }
    }

    /// Erst der neue Eintrag, dann weg mit dem alten: Bei einem Fehler geht so nichts verloren.
    public func saveBody(_ result: BodyResult) async throws {
        try checkBody(result.kind, isChange: false)
        // Ein Eintrag mit gleicher oder höherer Nummer ist schon da: Dann nähme Apple Health den neuen nicht an.
        let old = try await samples(result.kind, matching: Self.isSame(result)).compactMap { ($0.metadata?[HKMetadataKeySyncVersion] as? NSNumber)?.intValue }.max()
        let version = max(Int((result.changed.timeIntervalSince1970 * 1000).rounded()), (old ?? 0) + 1)
        let metadata: [String: Any] = [HKMetadataKeyWasUserEntered: true, HKMetadataKeyTimeZone: TimeZone.current.identifier, HKMetadataKeyExternalUUID: result.id.uuidString]
        let whole = metadata.merging([HKMetadataKeySyncIdentifier: result.id.uuidString, HKMetadataKeySyncVersion: version]) { $1 }
        let isPair = result.kind == .bloodPressure
        let values = zip(result.kind.parts, [result.value, result.lower].compactMap { $0 }).map { part, value in
            HKQuantitySample(type: part.type, quantity: HKQuantity(unit: part.unit, doubleValue: value / part.factor), start: result.date, end: result.date, metadata: isPair ? metadata : whole)
        }
        guard values.count == result.kind.parts.count, let first = values.first else { throw HealthProblem.writeFailed("Der Wert ist unvollständig.") }
        let new: HKSample = isPair ? HKCorrelation(type: HKCorrelationType(.bloodPressure), start: result.date, end: result.date, objects: Set(values), metadata: whole) : first
        try await finish { self.store.save(new, withCompletion: $0) }
        try await removeAll(of: result, except: Set(values.map(\.uuid) + [new.uuid]))
    }

    public func deleteBody(_ result: BodyResult) async throws {
        guard Self.isAvailable, result.kind.parts.contains(where: { wasAsked($0.type) }) else { return }        // Ohne Rechte hat diese App dort nie etwas eingetragen.
        guard try await !samples(result.kind, matching: Self.isSame(result)).isEmpty else { return }
        try checkBody(result.kind, isChange: true)
        try await removeAll(of: result, except: [])
    }

    /// Beim Blutdruck das Paar und beide Werte einzeln: Apple sagt nicht zu, dass sie mit dem Paar verschwinden, und liegen gebliebene zählten im Schnitt mit.
    private func removeAll(of result: BodyResult, except kept: Set<UUID>) async throws {
        var predicate = Self.isSame(result)
        if !kept.isEmpty { predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [predicate, NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(with: kept))]) }
        let types: [HKObjectType] = (result.kind == .bloodPressure ? [HKCorrelationType(.bloodPressure)] : []) + result.kind.parts.map(\.type)
        for type in types {
            try await finish { done in self.store.deleteObjects(of: type, predicate: predicate) { success, _, error in done(success, error) } }
        }
    }

    private func checkBody(_ kind: BodyKind, isChange: Bool) throws {
        guard Self.isAvailable else { throw HealthProblem.unavailable }
        guard !kind.parts.isEmpty else { throw HealthProblem.writeFailed("Diese Art kennt Apple Health nicht.") }
        guard kind.parts.allSatisfy({ wasAsked($0.type) }) else { throw HealthProblem.notAsked }
        guard kind.parts.allSatisfy({ mayWrite($0.type) }) else { throw HealthProblem.writeDenied(kind == .weight ? "dein Gewicht" : kind.title, isChange: isChange) }
    }

    /// Eigene Einträge mit dieser Kennung, gleich ob Lichtstand oder Apple Health sie vergeben hat.
    private static func isSame(_ result: BodyResult) -> NSPredicate {
        let id = [result.id.uuidString]
        let isSame = NSCompoundPredicate(orPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: id), HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: id),
            HKQuery.predicateForObject(with: result.id),
        ])
        return NSCompoundPredicate(andPredicateWithSubpredicates: [HKQuery.predicateForObjects(from: HKSource.default()), isSame])
    }

    /// `needsAsked`: Eigene Einträge gibt es erst, seit iOS nach dem Schreiben gefragt hat. Fremde lassen sich schon vorher lesen.
    private func samples(_ kind: BodyKind, matching predicate: NSPredicate, needsAsked: Bool = true) async throws -> [HKSample] {
        guard let type = kind.parts.first?.type, !needsAsked || wasAsked(type) else { return [] }
        return try await orEmpty([]) {
            guard kind == .bloodPressure else {
                return try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: predicate)], sortDescriptors: [SortDescriptor(\.startDate)], limit: nil).result(for: self.store)
            }
            return try await HKSampleQueryDescriptor(predicates: [.correlation(type: HKCorrelationType(.bloodPressure), predicate: predicate)],
                                                     sortDescriptors: [SortDescriptor(\.startDate)], limit: nil).result(for: self.store)
        }
    }

    private static func result(_ sample: HKSample, _ kind: BodyKind) -> BodyResult? {
        let values = kind.parts.compactMap { part -> Double? in
            let found = sample as? HKQuantitySample ?? (sample as? HKCorrelation)?.objects(for: part.type).first as? HKQuantitySample
            return found.map { $0.quantity.doubleValue(for: part.unit) * part.factor }
        }
        guard values.count == kind.parts.count, let value = values.first else { return nil }
        let id = (sample.metadata?[HKMetadataKeySyncIdentifier] as? String).flatMap(UUID.init(uuidString:)) ?? sample.uuid
        return BodyResult(id: id, kind: kind, value: value, lower: values.dropFirst().first, date: sample.startDate, changed: sample.startDate)
    }
}
#endif
