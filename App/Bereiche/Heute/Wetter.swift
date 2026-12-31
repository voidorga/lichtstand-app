import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

// Alles, was Wetter zeigt. Apple verlangt die Nennung: Wo eine Temperatur steht, führt ein Tipp zum `WetterBlatt` mit `WetterQuelle`.

/// Kleine Kapsel unter der Begrüßung.
struct KopfKapsel: View {
    let text: String, symbol: String, action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                // In sehr großer Schrift braucht der Text die ganze Breite.
                if !typeSize.isAccessibilitySize { Image(systemName: symbol).symbolRenderingMode(.hierarchical).foregroundStyle(Theme.textSoft).accessibilityHidden(true) }
                Text.ganz(text).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
            }
            .font(.footnote.weight(.semibold)).padding(.horizontal, Theme.Space.m).padding(.vertical, 6).frame(minHeight: 33)
            .background(Theme.cardStrong, in: .rect(cornerRadius: 17)).tapArea()
        }
        .buttonStyle(.tap)
    }
}

/// Unter der Begrüßung: Ort und Temperatur, sonst kurz, was fehlt. `open` zeigt das `WetterBlatt`.
struct WetterKopf: View {
    @Environment(AppModel.self) private var model
    let open: () -> Void

    var body: some View {
        let service = WeatherService.shared
        if !model.data.settings.weatherEnabled {
            KopfKapsel(text: "Wetter einschalten", symbol: "cloud.sun.fill", action: open)
        } else if let now = service.current {
            Button(action: open) {
                HStack(spacing: 7) {
                    if let place = now.place { Text.ganz("\(place) ·").accessibilityHidden(true) }
                    WetterZeile(now: now)
                }
            }
            .buttonStyle(TextButtonStyle(alignment: .leading)).accessibilityHint("Öffnet das Wetter")
        } else if service.lacksLocation {
            KopfKapsel(text: "Standort gesperrt", symbol: "location.slash.fill", action: open)
        } else if service.problem != nil {
            KopfKapsel(text: "Wetter nicht geladen", symbol: "exclamationmark.icloud.fill", action: open)
        } else {
            Text.ganz("Wetter lädt …").tapArea()
        }
    }
}

/// Aktuelles Wetter als kleine Kapsel. Ohne Wetterdaten steht hier nichts.
struct WetterKapsel: View {
    @Environment(AppModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        if model.data.settings.weatherEnabled, let now = WeatherService.shared.current {
            Button { isOpen = true } label: {
                WetterZeile(now: now).font(.footnote.weight(.semibold))
                    .padding(.horizontal, Theme.Space.m).frame(minHeight: 33)
                    .background(Theme.cardStrong, in: .capsule).tapArea(isWide: true)
            }
            .buttonStyle(.tap).accessibilityHint("Öffnet das Wetter")
            .sheet(isPresented: $isOpen) { WetterBlatt() }
        }
    }
}

/// Symbol und Temperatur, vorgelesen mit Wetterlage und Ort.
private struct WetterZeile: View {
    let now: WeatherService.Current
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: now.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(Theme.textSoft)
            Text.ganz("\(Format.number(now.temperature)) °C").monospacedDigit().foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(now.text), \(Format.number(now.temperature)) Grad\(now.place.map { " in \($0)" } ?? "")")
    }
}

/// Das Wetter mit seiner Quelle. Ausgeschaltet steht hier vor dem Einschalten, was dafür das iPhone verlässt.
struct WetterBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var turnsOn = false

    private var service: WeatherService { .shared }
    private var isOn: Bool { model.data.settings.weatherEnabled }

    var body: some View {
        CompactSheet("Wetter") {
            if !isOn {
                paragraph(WeatherService.privacy)
            } else if let now = service.current {
                values(now)
            } else if let problem = service.problem {
                paragraph(problem)
            } else {
                Wartezeile(text: "Wetter lädt …")
            }
        } actions: {
            if !isOn {
                Button(ganz: "Einschalten") { turnsOn = true; dismiss() }.buttonStyle(.main)
            } else if service.current == nil, service.lacksLocation {
                Button(ganz: "iPhone-Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.main)
            } else if service.current == nil, service.problem != nil {
                Button(ganz: "Erneut versuchen") { Task { await service.retry() } }.buttonStyle(.main)
            }
        }
        // Erst wenn das Blatt zu ist: Sonst wechselte beim Schließen noch sein Inhalt.
        .onDisappear {
            guard turnsOn else { return }
            model.update(\.settings, recompute: false) { $0.weatherEnabled = true }
            Task { await service.refresh() }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text.ganz(text).font(.body).lineSpacing(4).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Theme.Space.s)
    }

    private func values(_ now: WeatherService.Current) -> some View {
        VStack(spacing: Theme.Space.l) {
            VStack(spacing: Theme.Space.xs) {
                Image(systemName: now.symbol).font(.system(size: 40)).symbolRenderingMode(.hierarchical).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
                Text.ganz("\(Format.number(now.temperature)) °C").scaledFigure(44).foregroundStyle(Theme.text)
                Text.ganz(now.place.map { "\(now.text) in \($0)" } ?? now.text).font(.callout.weight(.medium)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
            }
            WetterQuelle()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Apples Zeichen und der Weg zur Rechtsseite mit allen Datenquellen. Ohne Antwort von Apple steht das Zeichen als Text da.
struct WetterQuelle: View {
    var alignment = HorizontalAlignment.center
    /// Zeichen links und Verweis rechts, in großer Schrift untereinander.
    var isWide = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 14

    var body: some View {
        let source = WeatherService.shared.source
        Link(destination: source.legalPage) {
            layout {
                AsyncImage(url: scheme == .dark ? source.darkMark : source.lightMark) { image in
                    image.resizable().scaledToFit().frame(height: height).accessibilityLabel("Apple Weather")
                } placeholder: {
                    Text.ganz(WeatherService.mark, spoken: "Apple Weather").font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                }
                if isWide, !typeSize.isAccessibilitySize { Spacer(minLength: Theme.Space.m) }
                Text.ganz("Quellen der Wetterdaten").font(.footnote.weight(.medium)).foregroundStyle(Theme.accent)
            }
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            .tapArea(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        }
        .linkHaptic()
    }

    private var layout: AnyLayout {
        isWide && !typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(alignment: alignment, spacing: Theme.Space.xs))
    }
}
