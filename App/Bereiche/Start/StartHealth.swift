import LichtstandKit
import LichtstandUI
import SwiftUI

/// Seite vor dem Dialog von Apple Health. Apple erlaubt daneben nur den einen Knopf, der ihn öffnet, und kein eigenes Bild vom Health-Symbol.
struct StartHealth: View {
    let isAvailable: Bool, problem: String?
    private static let kinds = [["Schlaf", "Puls", "Trainings"], ["Aktivität", "Gewicht", "Atmung"]]

    /// Dieselbe Rechnung gilt für alle, nur mit Lichtstand Intelligence geht etwas an den Server.
    private var privacy: String {
        ServerZugang.shared.isConfigured
            ? "Alles wird auf deinem iPhone berechnet. Nur wenn du Lichtstand Intelligence einschaltest, gehen die Werte für deine Frage über unseren Server."
            : "Alles wird auf deinem iPhone berechnet, ohne Konto und ohne Lichtstand-Server."
    }

    var body: some View {
        StartSeite(title: "Apple Health verbinden", text: isAvailable
                   ? "Lichtstand liest deine Messwerte und errechnet dir dadurch unter anderem deinen Schlaf-Score."
                   : "Auf diesem Gerät gibt es kein Apple Health. Du kannst Lichtstand trotzdem benutzen.") {
            IconRing("heart.fill", color: Theme.food).frame(width: 116, height: 116)
        } content: {
            if isAvailable {
                chips
                InfoButton("Apple Health", "Lichtstand liest Schlaf, Puls, einzelne Herzschläge, Herzfrequenzvariabilität, Atmung, Trainings, Aktivität, Körperwerte, Blutdruck, Blutzucker, Wasser und Koffein.",
                           "Geschrieben werden Trainings, Wasser, Koffein, Ernährung und Gewicht aus deinen Einträgen.",
                           "Erlaube am besten alles. Verweigerst du das Lesen einer Datenart, sagt iOS uns das nicht. Der Wert fehlt dann einfach.", privacy)
            }
            if let problem {
                Label(ganz: problem, systemImage: "exclamationmark.triangle").labelStyle(ZeichenUeberText()).font(.subheadline).foregroundStyle(Theme.attention).glassCard()
            }
        }
    }

    /// Zwei Reihen wie im Entwurf, in großer Schrift alles untereinander.
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            VStack(spacing: Theme.Space.s) { ForEach(Self.kinds, id: \.self) { (row: [String]) in HStack(spacing: Theme.Space.s) { ForEach(row, id: \.self) { chip($0) } } } }
            VStack(spacing: Theme.Space.s) { ForEach(Self.kinds.flatMap { $0 }, id: \.self) { chip($0) } }
        }
        .accessibilityElement(children: .combine)
    }

    private func chip(_ name: String) -> some View {
        Text(name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
            .padding(.horizontal, 14).padding(.vertical, Theme.Space.s).background(Theme.text.opacity(0.12), in: .capsule)
    }
}
