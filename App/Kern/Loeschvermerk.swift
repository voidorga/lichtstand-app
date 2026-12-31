import Foundation
import LichtstandKit

/// Offene Löschungen auf der Platte, siehe `OpenDeletions`. Nicht bei den Trainings: Der Vermerk muss stehen, bevor deren Datei ohne das Training gesichert ist,
/// und darin steht nur, was zu tun ist, nichts aus dem Training selbst.
@MainActor enum Loeschvermerk {
    private static let key = "training.loeschungen"

    static var open: OpenDeletions {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(OpenDeletions.self, from: $0) } ?? OpenDeletions()
    }
    static func change(_ edit: (inout OpenDeletions) -> Void) {
        var list = open
        edit(&list)
        if list.orders.isEmpty { clear() } else { UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key) }
    }
    /// Auch bei „Alle eigenen Daten löschen“.
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
