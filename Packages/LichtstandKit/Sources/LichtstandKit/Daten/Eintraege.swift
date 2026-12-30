import Foundation

/// Mitgelieferte Tagebuch-Einträge. Ab Werk sind nur wenige an, die übrigen schaltet man dazu. `all` steht im Vertrag mit dem Server, Kennungen und
/// Reihenfolge ändern sich nicht. Die IDs `alcohol` und `smoking` liest auch das biologische Alter.
public enum DefaultTags {
    public static let all: [JournalTag] = [
        JournalTag(id: "mood", name: "Stimmung", symbol: "face.smiling", input: .scale, daypart: .evening, isPinned: true),
        JournalTag(id: "soreness", name: "Muskelkater", symbol: "figure.strengthtraining.traditional", input: .scale, daypart: .morning, isActive: false),
        JournalTag(id: "illness", name: "Krank gefühlt", symbol: "facemask.fill", daypart: .morning, isActive: false),
        JournalTag(id: "pain", name: "Schmerzen", symbol: "bandage.fill", daypart: .morning, isActive: false),
        JournalTag(id: "morning-light", name: "Morgens Tageslicht", symbol: "sun.max.fill", daypart: .morning, isActive: false),
        JournalTag(id: "creatine", name: "Kreatin", symbol: "pill.fill", daypart: .morning, isActive: false),
        JournalTag(id: "vitamin-d", name: "Vitamin D", symbol: "sun.min.fill", daypart: .morning, isActive: false),
        JournalTag(id: "stress-day", name: "Stressiger Tag", symbol: "bolt.fill", daypart: .day, isActive: false),
        JournalTag(id: "stretching", name: "Dehnen", symbol: "figure.flexibility", daypart: .day, isActive: false),
        JournalTag(id: "sauna", name: "Sauna", symbol: "thermometer.sun.fill", daypart: .day, isActive: false),
        JournalTag(id: "cold-shower", name: "Kalt geduscht", symbol: "snowflake", daypart: .day, isActive: false),
        JournalTag(id: "meditation", name: "Meditation", symbol: "brain.head.profile", daypart: .day, isActive: false),
        JournalTag(id: "social", name: "Zeit mit Freunden", symbol: "person.2.fill", daypart: .day, isActive: false),
        JournalTag(id: "travel", name: "Auf Reisen", symbol: "airplane", daypart: .day, isActive: false),
        JournalTag(id: "smoking", name: "Rauchen", symbol: "smoke.fill", input: .amount(unit: "Zigaretten", step: 1), daypart: .day, isActive: false),
        JournalTag(id: "late-caffeine", name: "Koffein nach 15 Uhr", symbol: "cup.and.saucer.fill", daypart: .day, isActive: false),
        JournalTag(id: "alcohol", name: "Alkohol", symbol: "wineglass.fill", input: .amount(unit: "Gläser", step: 1), daypart: .evening, isPinned: true),
        JournalTag(id: "late-meal", name: "Spät gegessen", symbol: "fork.knife", daypart: .evening),
        JournalTag(id: "late-training", name: "Spät trainiert", symbol: "figure.run", daypart: .evening),
        JournalTag(id: "screen-in-bed", name: "Bildschirm im Bett", symbol: "iphone", daypart: .evening),
        JournalTag(id: "reading", name: "Im Bett gelesen", symbol: "book.fill", daypart: .evening, isActive: false),
        JournalTag(id: "magnesium", name: "Magnesium", symbol: "pills.fill", daypart: .evening, isActive: false),
        JournalTag(id: "melatonin", name: "Melatonin", symbol: "moon.zzz.fill", daypart: .evening, isActive: false),
        JournalTag(id: "cool-bedroom", name: "Kühles Schlafzimmer", symbol: "thermometer.snowflake", daypart: .evening, isActive: false),
        JournalTag(id: "earplugs", name: "Ohrstöpsel", symbol: "ear.fill", daypart: .evening, isActive: false),
    ]
    /// Wie die Nacht war, eingetragen am Tag vor ihr wie alles für die Nacht. Geht an keine KI und keinen Server,
    /// auch der Vertrag kennt den Eintrag nicht. Nur der Gesamtexport enthält ihn.
    /// Er ist ein Ergebnis der Nacht und kein Einfluss, deshalb fehlt er in den Einblicken.
    public static let morningFeeling = JournalTag(id: "custom-5b0c6d1e-7a42-4c39-9d58-2f1e8a3b6c70", name: "Gefühl am Morgen", symbol: "sunrise.fill", input: .scale, daypart: .morning)
    /// Womit eine neue App beginnt.
    public static let start = all + [morningFeeling]
    static let nightIDs: Set<String> = ["late-meal", "late-training", "screen-in-bed", "reading", "magnesium", "melatonin", "cool-bedroom", "earplugs", morningFeeling.id]

    /// Die frühere, längere Vorgabe. Daran ist zu erkennen, ob jemand selbst ausgewählt hat. Nicht mehr ändern.
    static let former: [String: (isActive: Bool, isPinned: Bool)] = [
        "mood": (true, true),
        "soreness": (true, false),
        "illness": (true, false),
        "pain": (false, false),
        "morning-light": (true, false),
        "creatine": (true, false),
        "vitamin-d": (false, false),
        "stress-day": (true, true),
        "stretching": (true, false),
        "sauna": (true, false),
        "cold-shower": (true, false),
        "meditation": (true, false),
        "social": (true, false),
        "travel": (false, false),
        "smoking": (true, false),
        "late-caffeine": (true, true),
        "alcohol": (true, true),
        "late-meal": (true, false),
        "late-training": (true, false),
        "screen-in-bed": (true, true),
        "reading": (true, false),
        "magnesium": (true, false),
        "melatonin": (false, false),
        "cool-bedroom": (true, false),
        "earplugs": (false, false),
    ]
    /// Die heutige Vorgabe für alle, die nichts ausgewählt hatten. Beantwortete Einträge bleiben an, eigene und die Reihenfolge ändern sich nicht.
    static func renewed(_ tags: [JournalTag], answered: Set<String>) -> [JournalTag] {
        let known = tags.filter { former[$0.id] != nil }
        guard Set(known.map(\.id)).count == former.count, known.allSatisfy({ tag in former[tag.id].map { $0 == (tag.isActive, tag.isPinned) } ?? false }) else { return tags }
        let new = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }
        return tags.map { tag in
            guard let preset = new[tag.id] else { return tag }
            var copy = tag
            copy.isPinned = preset.isPinned; copy.isActive = preset.isActive || (tag.isActive && answered.contains(tag.id))
            return copy
        }
    }
}
