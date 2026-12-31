import LichtstandKit
import LichtstandUI
import SwiftUI

/// Knöpfe der ersten Seite. Eigene Datei, damit die Anmeldung mit Apple genau hier dazukommt: oben „Mit Apple fortfahren“, darunter „Ohne Konto starten“.
struct StartKnoepfe: View {
    /// Zur ersten Frage.
    let begin: () -> Void

    var body: some View {
        Button(action: begin) { Text.ganz("Los geht’s") }.buttonStyle(.main)
    }
}
