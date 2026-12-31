import Testing
@testable import LichtstandKit

/// Reihenfolge der Blätter, wenn „Öffnen“, Schließen und eine Mitteilung aufeinandertreffen.
@Suite struct BlattwechselTests {
    /// Das Gespräch ist offen, „Öffnen“ ist angetippt, das Gespräch schließt gerade.
    private func switching() -> SheetFlow<String> {
        var flow = SheetFlow<String>()
        flow.show("Gespräch"); flow.openAlone("Plan", returningTo: "Gespräch")
        return flow
    }

    @Test func oeffnenUndZurueck() {
        var flow = switching()
        #expect(flow.sheet == nil && flow.next == "Plan")
        flow.closed(); #expect(flow.sheet == "Plan" && flow.next == nil)
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == "Gespräch")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil, "Das Gespräch geht nur einmal wieder auf")
    }

    @Test func mitteilungMittenImWechsel() {
        var flow = switching()
        flow.show("Check-in"); #expect(flow.sheet == nil, "Das alte Blatt schließt noch")
        flow.closed(); #expect(flow.sheet == "Check-in" && flow.next == nil)
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil, "Danach geht nichts Zweites auf")
    }

    @Test func mitteilungUeberDemGeoeffneten() {
        var flow = switching(); flow.closed()
        flow.show("Check-in"); #expect(flow.sheet == "Check-in")
        flow.closed(); #expect(flow.sheet == "Check-in", "Das Schließen des Plans nimmt den Check-in nicht mit")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil)
    }

    @Test func doppeltippAufOeffnen() {
        var flow = switching()
        flow.openAlone("Plan", returningTo: nil); flow.closed(); #expect(flow.sheet == "Plan")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == "Gespräch")
    }

    /// Aus dem Blatt eines Werts heraus nachgefragt: erst schließt es, nach dem Gespräch ist es wieder da, und danach nichts mehr.
    @Test func nachfragenAusEinemWert() {
        var flow = SheetFlow<String>()
        flow.show("Schlaf"); flow.openAlone("Gespräch", returningTo: "Schlaf")
        #expect(flow.sheet == nil && flow.next == "Gespräch", "Nie liegen zwei übereinander")
        flow.closed(); #expect(flow.sheet == "Gespräch")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == "Schlaf")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil)
    }

    @Test func ohneGespraechGehtNichtsWiederAuf() {
        var flow = SheetFlow<String>()
        flow.openAlone("Plan", returningTo: nil); flow.closed(); #expect(flow.sheet == "Plan")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil)
    }

    /// Ein anderes Blatt über dem laufenden Training: erst schließt das Training, dann kommt es. Danach bleibt die kleine Leiste.
    @Test func andereBlaetterUeberDemTraining() {
        var flow = SheetFlow<String>()
        flow.show("Training"); flow.replace(with: "Check-in")
        #expect(flow.sheet == nil && flow.next == "Check-in", "Nie liegen zwei übereinander")
        flow.replace(with: "Änderungen"); #expect(flow.sheet == nil && flow.next == "Änderungen", "Mitten im Schließen zählt das Neuere")
        flow.closed(); #expect(flow.sheet == "Änderungen")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil, "Das Training geht nicht von selbst wieder auf")
    }

    @Test func trainingOhneOffenesBlatt() {
        var flow = SheetFlow<String>()
        flow.replace(with: "Training"); #expect(flow.sheet == "Training" && flow.next == nil)
        // Aus einem Gespräch heraus geöffnet, vergisst es den Rückweg dorthin.
        flow = switching(); flow.replace(with: "Training"); flow.closed(); #expect(flow.sheet == "Training")
        flow.sheet = nil; flow.closed(); #expect(flow.sheet == nil)
    }
}
