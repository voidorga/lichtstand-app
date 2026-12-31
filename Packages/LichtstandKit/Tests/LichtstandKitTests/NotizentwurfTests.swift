import Testing
@testable import LichtstandKit

struct NotizentwurfTests {
    private let empty = NoteTexts()

    /// Eine Mitteilung schließt das Blatt mitten im Schreiben: Beim nächsten Öffnen steht der Text wieder da, nur bei seiner Notiz.
    @Test func entwurfBleibt() {
        var drafts = NoteDrafts<String>()
        drafts.keep(NoteTexts(main: "Lief rund"), before: empty, for: "Rückblick")
        #expect(drafts.texts(for: "Rückblick", stored: empty).main == "Lief rund")
        #expect(drafts.texts(for: "Training", stored: empty) == empty)
        // Wieder wie vorher ist kein Entwurf mehr.
        drafts.keep(empty, before: empty, for: "Rückblick")
        #expect(drafts.texts(for: "Rückblick", stored: NoteTexts(main: "Neu")).main == "Neu")
    }

    /// „Sichern“ und das X.
    @Test func entwurfIstWeg() {
        var drafts = NoteDrafts<String>()
        drafts.keep(NoteTexts(main: "a"), before: empty, for: "Rückblick")
        drafts.keep(NoteTexts(main: "b"), before: empty, for: "Training")
        drafts.drop("Rückblick")
        #expect(drafts.texts(for: "Rückblick", stored: empty) == empty && drafts.texts(for: "Training", stored: empty).main == "b")
    }

    /// Die Notiz der Routine wurde geändert, während das Training klein war. Der Entwurf bringt den alten Stand nicht zurück.
    @Test func entwurfUeberschreibtNichtsNeueres() {
        var drafts = NoteDrafts<String>()
        let before = NoteTexts(main: "", other: "Alt")
        drafts.keep(NoteTexts(main: "Bank 3", other: "Alt"), before: before, for: "Training")
        #expect(drafts.texts(for: "Training", stored: NoteTexts(main: "", other: "Neu")) == NoteTexts(main: "Bank 3", other: "Neu"))
        drafts.keep(NoteTexts(main: "", other: "Selbst geändert"), before: before, for: "Training")
        #expect(drafts.texts(for: "Training", stored: NoteTexts(main: "Da", other: "Neu")) == NoteTexts(main: "Da", other: "Selbst geändert"))
        #expect(drafts.texts(for: "Training", stored: NoteTexts(main: "Da")) == NoteTexts(main: "Da"), "Den zweiten Text gibt es nicht mehr")
    }
}
