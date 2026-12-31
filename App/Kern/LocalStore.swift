import Foundation
import LichtstandKit

/// Ältere Fassungen legten Pause und Planeinheit des laufenden Trainings hier ab, jetzt stehen sie im Training selbst (`Satzablauf.swift`).
/// Gelesen wird der alte Merker nur noch einmal, beim ersten Start danach.
enum AlterTrainingsmerker {
    private static let key = "training.laufendeEinheit"
    static var data: Data? { UserDefaults.standard.data(forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Sichert die eigenen Einträge in der App Group. Als Actor laufen Speicherungen nacheinander, Lesen und Schreiben selbst macht `FileStore`.
actor LocalStore {
    private static var folder: URL { SharedContainer.directory.appendingPathComponent("eigene-daten", isDirectory: true) }

    private var files = FileStore(folder: LocalStore.folder, confidentialFolder: SharedContainer.directory.appendingPathComponent("vertraulich", isDirectory: true))
    /// Nummer der letzten Speicherung oder Löschung. Was davor beauftragt wurde und später ankommt, ist überholt.
    private var latest = 0

    init() {}

    func load() async throws -> (UserCollections, PlanReading) { (try files.load(), files.plans) }

    #if DEBUG
    /// Für den Bedientest: beschädigt die Plandatei, bevor sie gelesen wird.
    func breakPlans() { try? Data("kaputt".utf8).write(to: Self.folder.appendingPathComponent("plaene.json")) }

    /// Für den Bedientest: die Einstellungen, wie sie bis 1.1 mit eingeschaltetem Demo-Modus aussahen.
    func addOldDemoMode() {
        let file = Self.folder.appendingPathComponent("einstellungen.json")
        guard let data = try? Data(contentsOf: file), var settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        settings["demoMode"] = true
        try? JSONSerialization.data(withJSONObject: settings).write(to: file)
    }
    #endif

    /// Sichert die eigenen Daten, nie die Beispieldaten.
    func save(_ data: UserData, number: Int) async throws {
        guard number > latest else { return }
        latest = number
        try files.save(data)
    }

    /// Nach dem Löschen eines Gesprächs oder einer gemerkten Zeile: auch die alten Kopien davon.
    func removeCopies(of keys: Set<String>) throws { try files.removeCopies(of: keys) }
    func removeGoalFromCopies() throws { try files.removeGoalFromCopies() }

    /// Löscht alle eigenen Einträge samt Sicherungen, Zustimmungen und Merker, den Stand für Widgets und Uhr und geplante Erinnerungen.
    func erase(number: Int) async throws {
        latest = max(latest, number)
        try files.erase()
        try Dokumentmappe.store.erase()
        try Fotomappe.store.erase()
        if let app = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: app) }
        // Der Wecker zuletzt: Er hängt als Einziges an einem Dienst von iOS, der vielleicht nicht antwortet.
        await Wecker.shared.eraseAll {
            Fotomappe.shared.forget()
            PhoneLink.shared.forget()
            SnapshotPublisher.clear()
            PhoneLink.shared.forgetPending()
            Reminders.cancelAll()
        }
    }

    /// Eigene und zuletzt benutzte Lebensmittel für die Suche.
    static func storedFoods() -> [Food] {
        (try? Data(contentsOf: folder.appendingPathComponent(UserCollections.foodsFile + ".json"))).flatMap { try? JSONDecoder().decode([Food].self, from: $0) } ?? []
    }
}
