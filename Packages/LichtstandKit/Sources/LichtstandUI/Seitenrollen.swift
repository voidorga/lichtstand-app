#if canImport(SwiftUI) && os(iOS)
import Foundation
import Observation
import SwiftUI

/// Ob die Seite gerade rollt. So lange zeigen ihre Diagramme ein Bild von sich, siehe `scrub(_:at:asPicture:)`.
@MainActor @Observable public final class PageRoll {
    public private(set) var isRolling = false
    /// Ohne den Nachlauf. Ändert sich im Nachlauf der Inhalt, etwa der Tag, ist sofort wieder das Diagramm da.
    @ObservationIgnored private(set) var isMoving = false
    @ObservationIgnored private var pause: Task<Void, Never>?
    public init() {}

    /// Kurze Pausen zwischen zwei Zügen zählen mit, sonst entstünden die Diagramme mitten im Rollen neu.
    public func changed(isMoving: Bool) {
        guard !Self.alwaysPictures, !Self.neverPictures else { return }
        pause?.cancel(); self.isMoving = isMoving
        if isMoving { if !isRolling { isRolling = true }; return }
        pause = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.isRolling = false }
        }
    }

    /// Für `testDiagrammbild`: Sobald das erste Bild fertig ist, bleiben alle Bilder stehen, als rollte die Seite.
    func hasPicture() { if Self.alwaysPictures, !isRolling { isRolling = true } }

    // `-diagramm-lebendig` ist die Gegenprobe zu `testRollen`.
    #if DEBUG
    private static let alwaysPictures = ProcessInfo.processInfo.arguments.contains("-diagramm-bild")
    private static let neverPictures = ProcessInfo.processInfo.arguments.contains("-diagramm-lebendig")
    #else
    private static let alwaysPictures = false, neverPictures = false
    #endif
}

private struct PageRollKey: EnvironmentKey { static let defaultValue: PageRoll? = nil }
extension EnvironmentValues {
    var pageRoll: PageRoll? { get { self[PageRollKey.self] } set { self[PageRollKey.self] = newValue } }
}

public extension View {
    /// Direkt an die rollende Seite: sagt ihren Diagrammen, wann sie rollt.
    func reportsRolling(_ roll: PageRoll) -> some View {
        environment(\.pageRoll, roll)
            // `isScrolling` wäre schon wahr, wenn der Finger nur aufliegt, also auch bei jedem Tipp und beim Streichen.
            .onScrollPhaseChange { old, phase, context in
                roll.changed(isMoving: [.interacting, .decelerating, .animating].contains(phase))
                #if DEBUG
                Zeichenzaehler.rolled(to: context.geometry.contentOffset.y, starts: old == .idle, rests: phase == .idle)
                #endif
            }
            .onDisappear { roll.changed(isMoving: false) }
    }
}
#endif
