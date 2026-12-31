import Testing
@testable import LichtstandKit

struct UebungsentwurfTests {
    private let start = ExerciseDraft(name: "Rudern")
    private let typed = ExerciseDraft(name: "Rudern mit Handtuch", roles: MuscleRoles(primary: [.lats]), equipment: .other, unit: .repsOnly, hint: "Schultern tief")

    /// Eine Mitteilung schließt das Blatt mittendrin: Beim nächsten Öffnen steht alles wieder da, egal ob über das Plus oder dieselbe Suche.
    @Test func angefangeneUebungBleibt() {
        var drafts = ExerciseDrafts()
        drafts.keep(typed, before: start, for: nil)
        #expect(drafts.draft(for: nil, start: ExerciseDraft()) == typed)
        #expect(drafts.draft(for: nil, start: start) == typed)
        #expect(drafts.draft(for: nil, start: ExerciseDraft(name: "Rudern mit Handtuch")) == typed)
        #expect(drafts.draft(for: "eigen-1", start: start) == start, "Der Entwurf steht in einer anderen Übung")
    }

    /// Wer danach etwas anderes sucht, legt eine andere Übung an.
    @Test func andereSucheAndereUebung() {
        var drafts = ExerciseDrafts()
        drafts.keep(typed, before: start, for: nil)
        #expect(drafts.draft(for: nil, start: ExerciseDraft(name: "Hängen")) == ExerciseDraft(name: "Hängen"))
    }

    /// „Sichern“, „Verwerfen“ und wieder wie vorher.
    @Test func uebungsentwurfIstWeg() {
        var drafts = ExerciseDrafts()
        drafts.keep(typed, before: start, for: nil); drafts.drop(nil)
        #expect(drafts.draft(for: nil, start: ExerciseDraft()) == ExerciseDraft())
        drafts.keep(typed, before: start, for: nil); drafts.keep(start, before: start, for: nil)
        #expect(drafts.draft(for: nil, start: ExerciseDraft()) == ExerciseDraft())
    }

    /// Hat sich die Übung inzwischen geändert, überschreibt der Entwurf das nicht.
    @Test func entwurfWeichtDerNeuerenUebung() {
        var drafts = ExerciseDrafts()
        drafts.keep(typed, before: start, for: "eigen-1")
        #expect(drafts.draft(for: "eigen-1", start: start) == typed)
        let newer = ExerciseDraft(name: "Rudern", hint: "Neu")
        #expect(drafts.draft(for: "eigen-1", start: newer) == newer)
    }
}
