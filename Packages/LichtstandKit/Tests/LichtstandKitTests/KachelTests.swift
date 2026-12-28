import LichtstandKit
import Testing

struct KachelTests {
    /// Unten, Mitte und oben des üblichen Bereichs liegen fest, weit außerhalb bleibt der Punkt auf der Skala.
    @Test func stelleAufDerSkala() {
        #expect(abs(UsualRange.place(50, in: 50...70) - 0.2) < 0.0001)
        #expect(abs(UsualRange.place(60, in: 50...70) - 0.5) < 0.0001)
        #expect(abs(UsualRange.place(70, in: 50...70) - 0.8) < 0.0001)
        #expect(UsualRange.place(-500, in: 50...70) == 0)
        #expect(UsualRange.place(500, in: 50...70) == 1)
    }

    /// Ein Bereich ohne Breite teilt nicht durch null.
    @Test func bereichOhneBreite() {
        #expect(UsualRange.place(60, in: 60...60) == 0.5)
        #expect(UsualRange.place(61, in: 60...60) == 1)
        #expect(UsualRange.place(59, in: 60...60) == 0)
    }
}
