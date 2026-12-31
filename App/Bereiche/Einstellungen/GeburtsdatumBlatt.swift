import LichtstandKit
import LichtstandUI
import SwiftUI

/// Geburtsdatum im Profil: eine Zeile mit dem Stand, ändern und entfernen steht im Blatt dahinter.
struct GeburtsdatumZeile: View {
    @Binding var date: Date?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isOpen = false

    var body: some View {
        Button { Haptic.tap.play(); isOpen = true } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) { name; value }.frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: Theme.Space.s) { name; Spacer(minLength: Theme.Space.s); value }
                }
            }
            .fixedSize(horizontal: false, vertical: true).tapArea(maxWidth: .infinity)
        }
        .blassWennGesperrt().formularZeile()
        .sheet(isPresented: $isOpen) { GeburtsdatumBlatt(date: $date) }
    }

    private var name: some View { Text.ganz("Geburtsdatum").foregroundStyle(Theme.text).multilineTextAlignment(.leading) }
    private var value: some View {
        Text.ganz(date?.formatted(Date.FormatStyle(locale: KoerperText.german).day().month(.abbreviated).year()) ?? "Eintragen").foregroundStyle(date == nil ? Theme.accent : Theme.text)
    }
}

/// Das Datum gilt erst mit „Übernehmen“, entfernen lässt es sich hier auch.
private struct GeburtsdatumBlatt: View {
    @Binding var date: Date?
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Date?

    private var shown: Date { chosen ?? date ?? GeburtsdatumFeld.suggestion }

    var body: some View {
        CompactSheet("Geburtsdatum", pinsActions: true, discards: true) {
            DatePicker(selection: Binding(get: { shown }, set: { chosen = $0 }), in: GeburtsdatumFeld.range, displayedComponents: .date) { Text.ganz("Geburtsdatum") }
                .datePickerStyle(.wheel).labelsHidden().environment(\.locale, KoerperText.german).frame(maxWidth: .infinity)
        } actions: {
            Button(ganz: "Übernehmen") { date = shown; dismiss() }.buttonStyle(.main)
            if date != nil { Button(ganz: "Geburtsdatum entfernen") { date = nil; dismiss() }.buttonStyle(TextButtonStyle()).foregroundStyle(Theme.alert) }
        }
    }
}
