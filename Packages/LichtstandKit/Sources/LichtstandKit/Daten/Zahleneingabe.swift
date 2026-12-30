import Foundation

/// Was in einem Zahlenfeld steht. Unmögliches ist ein eigener Fall, damit nie der letzte gültige Teil davon zählt: „705“ ist nicht 70.
public enum TypedNumber: Sendable, Equatable {
    case empty, wrong, valid(Double)

    public init(_ text: String, in range: ClosedRange<Double>) {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if cleaned.isEmpty { self = .empty } else if let value = Double(cleaned), range.contains(value) { self = .valid(value) } else { self = .wrong }
    }

    public var value: Double? { if case .valid(let value) = self { value } else { nil } }
}
