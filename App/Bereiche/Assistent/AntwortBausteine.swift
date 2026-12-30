import LichtstandAktionen
import LichtstandKit
import LichtstandUI
import SwiftUI

extension View {
    /// Lässt den Inhalt enden, bevor er unter Uhrzeit und Kopfleiste rollt. Ausgeblendet statt zugedeckt: So bleibt der farbige Seitengrund, wie er ist.
    /// Der Übergang liegt in der Lücke unter den Knöpfen und nimmt der Seite keine Höhe. `isBelowPills`: Dort liegen Filter, dann beginnt er erst
    /// in der Seite selbst, die oben so viel Abstand braucht.
    /// Den eigenen Übergang von iOS braucht es dann nicht: Ab iOS 27 läge er als Fläche mit gerader Kante über dem Grund.
    func unterLeisteAusblenden(isBelowPills: Bool = false) -> some View {
        scrollEdgeEffectHidden(true, for: .top).mask {
            VStack(spacing: 0) {
                // Ganz oben schon ganz weg, sonst bleiben unter den runden Knöpfen Reste von Buchstaben stehen.
                LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).frame(height: Theme.Space.m)
                Color.black
            }
            // Unten reicht die Maske weit über den Rand: Hinter der Eingabe blendet deren eigener Grund aus.
            .padding(.top, isBelowPills ? 0 : -Theme.Space.m).padding(.bottom, -1000).padding(.horizontal, -100)
        }
    }

    /// Eine Leiste, die unten fest steht, immer mit Grund. Einziger Weg dafür: Ohne Grund läge ein Knopf mitten auf dem Text, der dahinter rollt.
    /// Der Grund beginnt schon `Theme.Space.xl` über der Leiste und deckt an ihrem Rand ganz, so viel Abstand braucht der Inhalt an seinem Ende. `distance`: noch mehr davon.
    func untenFest(distance: CGFloat = 0, @ViewBuilder _ bar: () -> some View) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { bar().leistenGrund().padding(.top, distance) }
    }

    /// Dasselbe für die Handlungen eines Blatts, die auch fehlen dürfen: Ohne Handlung steht hier nichts, auch kein Grund und kein Abstand. Den Rand setzt deshalb diese
    /// Leiste und nicht der Aufrufer, sonst bliebe von einer leeren Leiste ein dunkler Block mitten auf der Karte. `height` ist dann 0.
    /// An der Kennung sehen die Bedientests, wo die Leiste beginnt: Ein Tipp dahinter träfe sie statt der Seite. Die Eingabeleiste im Gespräch hat ihre eigene (`eingabe`).
    func untenFest(_ actions: some View, margins: EdgeInsets, distance: CGFloat = 0, height: @escaping (CGFloat) -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Group(subviews: actions) { parts in
                    if !parts.isEmpty { VStack(spacing: Theme.Space.xs) { ForEach(parts) { $0 } }.padding(margins).accessibilityElement(children: .contain).accessibilityIdentifier("leiste-unten").leistenGrund().padding(.top, distance) }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: height)
        }
    }

    private func leistenGrund() -> some View {
        background {
            // Feste Höhe für den Übergang: Die Fläche reicht bis unter die Tastatur, ein Anteil davon läge dann erst hinter dem Eingabefeld.
            VStack(spacing: 0) {
                LinearGradient(colors: [Theme.page.opacity(0), Theme.page], startPoint: .top, endPoint: .bottom).frame(height: Theme.Space.xl)
                Theme.page
            }
            .padding(.top, -Theme.Space.xl).ignoresSafeArea().allowsHitTesting(false)
        }
    }
}

/// Blatt mit einem Text und einer Handlung, die unten fest steht. Es wird so hoch wie sein Inhalt, bei sehr großer Schrift nimmt es die ganze Höhe.
struct Textblatt<Content: View, Actions: View>: View {
    let glow: Color
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var contentHeight: CGFloat = 0
    @State private var headHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0

    private var detents: Set<PresentationDetent> {
        typeSize.isAccessibilitySize ? [.large] : contentHeight > 0 && barHeight > 0 ? [.height(contentHeight + headHeight + barHeight)] : [.medium]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m, content: content)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    .umbruchwache()     // am Text selbst, damit der Bedientest sie im Blatt findet und nicht auf der Seite dahinter
                    .accessibilityElement(children: .contain).accessibilityIdentifier("blatttext")
                    .padding(.horizontal, Theme.Space.xl).padding(.bottom, Theme.Space.xl)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { headHeight = $0 }
            .scrollBounceBehavior(.basedOnSize).unterLeisteAusblenden()
            .untenFest(actions(), margins: EdgeInsets(top: Theme.Space.s, leading: Theme.Space.xl, bottom: Theme.Space.s, trailing: Theme.Space.xl)) { barHeight = $0 }
            .pageBackground(glow, strength: 0.16)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
        .blattHoehe(detents)
    }
}

/// Text einer Antwort. Aufzählungen bekommen einen Punkt und einen hängenden Einzug, am Wortlaut ändert sich nichts.
struct AntwortText: View {
    let text: String, isTorn: Bool
    init(_ text: String, isTorn: Bool = false) { self.text = text; self.isTorn = isTorn }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let lines = AnswerLine.split(text)
        Group {
            if lines.contains(where: { $0.marker != nil }) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    ForEach(lines.indices, id: \.self) { index in
                        if let marker = lines[index].marker, typeSize.isAccessibilitySize {
                            // Der Einzug nähme hier zu viel Breite.
                            styled("\(marker) \(lines[index].text)")
                        } else if let marker = lines[index].marker {
                            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) { Text.ganz(marker).foregroundStyle(Theme.textSoft); styled(lines[index].text) }
                        } else { styled(lines[index].text) }
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(text)).accessibilityAddTraits(.isStaticText)
            } else { styled(text) }
        }
        .font(.subheadline).lineSpacing(4).foregroundStyle(isTorn ? Theme.textFaint : Theme.text).textSelection(.enabled).padding(.top, 4)
    }

    private func styled(_ text: String) -> Text { Text(Self.parsed(text.withGluedNumbers)).typesettingLanguage(Umbruchwache.language).accessibilityLabel(Self.spoken(text)) }

    nonisolated private static func parsed(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    /// Der Wortlaut für VoiceOver, ohne die Zeichen der Auszeichnung und ohne Adressen.
    nonisolated static func spoken(_ text: String) -> String {
        AnswerLine.split(text).map { line in
            let words = String(parsed(line.text).characters)
            return if let marker = line.marker, marker != "•" { "\(marker) \(words)" } else { words }
        }.joined(separator: "\n")
    }
}

extension String {
    /// Nur für die Anzeige: Zahl und Einheit, „Im Notfall“ und eine Telefonnummer mit Vorwahl bleiben in einer Zeile.
    var withGluedNumbers: String {
        replacing(#/\b0\d{2,4}(?: \d{1,8})+\b/#) { $0.output.replacingOccurrences(of: " ", with: "\u{A0}") }.replacingOccurrences(of: "Im Notfall", with: "Im\u{A0}Notfall").tidyUnits
    }

    /// Eine Zahl bleibt bei dem kurzen Wort danach: „4 Wochen“, „30 Min.“, „28. Dez.“, „4 von 5“, „6 × 2“, „110 kcal“. Lange Wörter dürfen in die nächste Zeile.
    var tidyUnits: String {
        replacing(#/(\d) (von|×) (\d)/#) { "\($0.1)\u{A0}\($0.2)\u{A0}\($0.3)" }
            .replacing(#/(\d\.) (Jan|Feb|März|Apr|Mai|Jun|Jul|Aug|Sep|Okt|Nov|Dez)/#) { "\($0.1)\u{A0}\($0.2)" }
            .replacing(#/(\d) (%|°|\p{L}{1,10}(?!\p{L}))/#) { "\($0.1)\u{A0}\($0.2)" }
    }
}
