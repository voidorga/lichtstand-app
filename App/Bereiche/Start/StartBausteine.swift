import LichtstandKit
import LichtstandUI
import SwiftUI

/// Aufbau jeder Seite der Einrichtung: Bild, Überschrift, höchstens ein Satz, Inhalt. Steht in der Mitte, solange alles passt, sonst rollt es.
struct StartSeite<Art: View, Content: View>: View {
    let title: String, text: String?, isLarge: Bool, art: Art, content: Content
    @Environment(\.startHeading) private var showsHeading

    /// `isLarge`: Überschrift der ersten Seite.
    init(title: String, text: String? = nil, isLarge: Bool = false, @ViewBuilder art: () -> Art = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.text = text; self.isLarge = isLarge; self.art = art(); self.content = content()
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: Theme.Space.xl) {
                    art
                    VStack(spacing: Theme.Space.s) {
                        Text.ganz(title).font(.system(isLarge ? .largeTitle : .title, weight: .semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                        // Etwas breiter als die Karten, sonst bräche „Berechnet aus deinen Angaben und Apple Health.“ wegen weniger Punkte um.
                        if let text { Text.ganz(text).font(.callout).foregroundStyle(Theme.text.opacity(0.78)).padding(.horizontal, -Theme.Space.s) }
                    }
                    .multilineTextAlignment(.center).auftritt(0, isIn: showsHeading)
                    content
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Space.xl).padding(.vertical, Theme.Space.l)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            .unterLeisteAusblenden(isBelowPills: true)
            // Über den Knöpfen endet langer Text weich, wie oben.
            .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Theme.Space.l) } }
        }
    }
}

/// Fortschritt über alle Seiten, ein durchgehender Balken.
struct StartFortschritt: View {
    let step: StartStep
    private var count: Int { StartStep.allCases.count }

    var body: some View {
        Capsule().fill(Theme.text.opacity(0.2))
            .overlay(alignment: .leading) { Capsule().fill(Theme.selected).frame(width: 130 * Double(step.rawValue + 1) / Double(count)) }
            .frame(width: 130, height: 5)
            .accessibilityElement(children: .ignore).accessibilityLabel("Schritt \(step.rawValue + 1) von \(count)")
    }
}

/// Eingabekarte. Auch ihr Rand öffnet das Feld.
struct StartFeld<Field: View>: View {
    @ViewBuilder let field: (FocusState<Bool>.Binding) -> Field
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { field($isFocused) }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
            .glassCard(padding: 0).tippKasten($isFocused)
    }
}

/// Antworten als Karten untereinander, genau eine gilt.
struct StartAuswahl<Value: Hashable>: View {
    struct Option { let value: Value, name: String; var detail: String?; var symbol: String?; var color = Theme.accent }
    let options: [Option]
    @Binding var selection: Value?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }

    var body: some View {
        VStack(spacing: 10) { ForEach(options, id: \.value) { (option: Option) in card(option) } }
    }

    private func card(_ option: Option) -> some View {
        let isOn = selection == option.value
        // In großer Schrift steht der Haken neben dem Zeichen statt neben dem Text, sonst bräche „Bewegung“ auf dem kleinen iPhone mitten im Wort.
        let isStacked = typeSize.isAccessibilitySize && option.symbol != nil
        // Beim Tipp statt am Wechsel der Auswahl: So antwortet auch die schon gewählte Karte, und jeder Tipp genau einmal.
        return Button { Haptic.select.play(); selection = option.value } label: {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center) {
                    if let symbol = option.symbol {
                        HStack(spacing: 0) {
                            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(option.color)
                                .frame(width: 42, height: 42).background(option.color.opacity(0.16), in: .circle).accessibilityHidden(true)
                            if isStacked { Spacer(minLength: 0); mark(isOn) }
                        }
                    }
                } content: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text.ganz(option.name).font(.headline).foregroundStyle(Theme.text)
                        if let detail = option.detail { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textSoft) }
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                if !isStacked { Spacer(minLength: 0); mark(isOn) }
            }
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).glassCard(padding: 14, radius: 22)
            .overlay { if isOn { shape.strokeBorder(Theme.selected, lineWidth: 2) } }
            .contentShape(shape)
            // Der Knopfstil blendet beim Loslassen, die Auswahl soll einfach wechseln.
            .animation(nil, value: isOn)
        }
        .buttonStyle(.card(nil)).accessibilityLabel(option.name).accessibilityValue(option.detail ?? "").accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private func mark(_ isOn: Bool) -> some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 24, weight: .light)).foregroundStyle(isOn ? Theme.selected : Theme.textFaint)
            .accessibilityHidden(true)
    }
}

/// Zeichen, Titel und Satz auf einer Karte.
struct StartPunkt: View {
    let symbol: String, color: Color, title: String, text: String

    var body: some View {
        ZeichenReihe(alignment: .center) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 42, height: 42).background(color.opacity(0.16), in: .circle).accessibilityHidden(true)
        } content: {
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(text).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
    }
}

/// Schalter mit Zeichen und einem Satz darunter.
struct StartSchalter: View {
    let symbol: String, color: Color, title: String, text: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Toggle(isOn: $isOn) {
                ZeichenReihe(alignment: .center) {
                    Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                        .frame(width: 42, height: 42).background(color.opacity(0.16), in: .circle).accessibilityHidden(true)
                } content: {
                    Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).blassWennGesperrt()
                }
            }
            .toggleStyle(SchalterStil()).tint(Theme.accent)
            Text.ganz(text).font(.footnote).foregroundStyle(Theme.textSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading).glassCard(padding: 14, radius: 22)
    }
}
