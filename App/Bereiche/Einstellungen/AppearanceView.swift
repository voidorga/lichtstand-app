import LichtstandKit
import LichtstandUI
import SwiftUI
import UIKit

/// Wie die App aussieht. Jeder Abschnitt steht für sich, ein weiterer kommt einfach dazu.
struct AppearanceView: View {
    var body: some View {
        Form {
            WetterAbschnitt()
            KulisseAbschnitt()
            GlasAbschnitt()
            NeigungAbschnitt()
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Wetter

private extension AppModel {
    /// Eingeschaltet, aber nichts da. Solange noch brauchbares Wetter da ist, fehlt nichts.
    var lacksWeather: Bool { data.settings.weatherEnabled && WeatherService.shared.current == nil && WeatherService.shared.problem != nil }
    /// Ob der Himmel gerade dem Wetter folgen kann.
    var showsWeather: Bool { data.settings.weatherEnabled && !lacksWeather }
}

private struct WetterAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    private var service: WeatherService { .shared }
    private var isOn: Bool { model.data.settings.weatherEnabled }
    private var problem: String? {
        guard model.lacksWeather else { return nil }
        let text = service.lacksLocation ? "Für das Wetter fehlt der Standort. Du kannst ihn in den iOS-Einstellungen unter Lichtstand erlauben." : "Das Wetter ließ sich nicht laden."
        return model.data.settings.scenery == .weather ? text + " Bis dahin folgt der Himmel der Uhrzeit." : text
    }

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { isOn }, set: { isOn in
                model.update(\.settings, recompute: false) { $0.weatherEnabled = isOn }
                if isOn { Task { await service.refresh() } } else { service.stop() }
            })) { FarbLabel("Wetter anzeigen", "cloud.fill", Theme.water, detail: "Temperatur und Ort") }
            if let problem { failure(problem) }
        } header: { FormTitel("Wetter") } footer: {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if isOn, problem == nil { WetterQuelle(alignment: .leading, isWide: true) }
                Text.ganz(WeatherService.switchPrivacy)
            }
        }
        .listRowBackground(Theme.card)
    }

    private func failure(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ZeichenReihe(spacing: 10) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.attention).accessibilityHidden(true)
            } content: {
                Text.ganz(text).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            if service.lacksLocation {
                Button(ganz: "iPhone-Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.trainingNebenBreit)
            } else {
                Button(ganz: "Erneut versuchen") { Task { await service.retry() } }.buttonStyle(.trainingNebenBreit)
            }
        }
        .padding(.vertical, Theme.Space.s)
    }
}

// MARK: Kulisse

private struct KulisseAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Section {
            // In den Bedienungshilfe-Größen passen nur zwei nebeneinander.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: Theme.Space.s) {
                ForEach(Scenery.allCases, id: \.self) { tile($0) }
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Kulisse")
            .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        } header: { FormTitel("Kulisse") } footer: {
            Text.ganz(sentence)
        }
        .listRowBackground(Theme.card)
    }

    private var sentence: String {
        switch model.data.settings.scenery {
        case .weather: model.showsWeather ? "Der Himmel oben in der Übersicht zeigt Wetter und Tageszeit." : "Der Himmel oben in der Übersicht folgt nur der Uhrzeit."
        case .dunes: "Oben in der Übersicht stehen die Dünen, egal wie das Wetter ist."
        case .sky: "Oben in der Übersicht steht ein klarer Himmel, egal wie das Wetter ist."
        case .none: "Oben in der Übersicht steht ein ruhiger, dunkler Grund."
        }
    }

    private func tile(_ scenery: Scenery) -> some View {
        let isChosen = model.data.settings.scenery == scenery
        return Button { model.update(\.settings, recompute: false) { $0.scenery = scenery } } label: {
            VStack(spacing: 6) {
                picture(scenery).frame(maxWidth: .infinity).frame(height: 76).clipShape(.rect(cornerRadius: 14, style: .continuous)).accessibilityHidden(true)
                Text.ganz(Self.name(scenery)).font(.footnote.weight(isChosen ? .semibold : .regular)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 3).padding(.top, 3).padding(.bottom, 7)
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(isChosen ? Theme.selected : .clear, lineWidth: 2) }
            .contentShape(.rect)
        }
        .buttonStyle(.tap(.select)).accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder private func picture(_ scenery: Scenery) -> some View {
        switch scenery {
        case .weather: image(model.showsWeather ? .himmelBedeckt : .himmelAbend)
        case .dunes: image(.landschaftDuenen)
        case .sky: image(.himmelKlar)
        case .none: Theme.page.overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.solidEdge, lineWidth: 1) }
        }
    }
    private func image(_ image: ImageResource) -> some View { Color.clear.overlay { Image(image).resizable().scaledToFill() } }

    private static func name(_ scenery: Scenery) -> String {
        switch scenery { case .weather: "Wetter"; case .dunes: "Dünen"; case .sky: "Himmel"; case .none: "Keine" }
    }
}

// MARK: Glas

private struct GlasAbschnitt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ActiveGlass private var glass

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        Section {
            VStack(spacing: 10) {
                layout { choice(true, "Mit Glas"); choice(false, "Ohne Glas") }
                    .accessibilityElement(children: .contain).accessibilityLabel("Glasoptik")
                if glass.isOn {
                    StaerkeRegler(title: "Stärke des Glases", level: Binding(get: { model.data.settings.glassLevel }, set: { level in model.update(\.settings, recompute: false) { $0.glassLevel = level } }))
                        .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                        .background(Theme.card, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
                }
            }
            .listRowInsets(EdgeInsets())
        } header: { FormTitel("Glasoptik") } footer: {
            if glass.reducesTransparency {
                Sperrgrund(text: "In den iOS-Einstellungen ist „Transparenz reduzieren“ an. Deshalb gilt hier „Ohne Glas“.")
            } else {
                Text.ganz("„Ohne Glas“ zeigt ruhige, feste Flächen ohne Durchscheinen und Spiegelung. Die Leiste unten gehört zu iOS und bleibt aus Glas." + (glass.isOn ? " Der Regler ändert Karten, Ringe und Blätter. Leisten und Knöpfe aus Glas zeichnet iOS, sie bleiben gleich." : ""))
            }
        }
        .listRowBackground(Color.clear)
    }

    private func choice(_ isGlass: Bool, _ title: String) -> some View {
        let isChosen = glass.isOn == isGlass, isLocked = glass.reducesTransparency
        return Button { model.update(\.settings, recompute: false) { $0.usesGlass = isGlass } } label: {
            VStack(spacing: 9) {
                GlasVorschau(recovery: model.report(model.day)?.recovery?.score).environment(\.glassSample, isGlass)
                HStack(spacing: Theme.Space.s) {
                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundStyle(isChosen ? Theme.selected : Theme.textFaint).accessibilityHidden(true)
                    Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                }
                .padding(.top, 2).padding(.bottom, 7)
            }
            .padding(6).frame(maxWidth: .infinity)
            .background(Theme.raised, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(isChosen ? Theme.selected : Theme.line, lineWidth: 2) }
            .contentShape(.rect(cornerRadius: Theme.Radius.card))
        }
        .buttonStyle(TapButtonStyle(haptic: .select, dims: false)).disabled(isLocked).opacity(isLocked && !isChosen ? 0.45 : 1)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Kleiner Ausschnitt der Übersicht aus den echten Bausteinen, im Ring steht die eigene Erholung von heute. Die Leiste unten ist in beiden aus Glas, wie in der App.
private struct GlasVorschau: View {
    let recovery: Double?

    var body: some View {
        VStack(spacing: 0) {
            ScoreRing(value: recovery, ramp: .recovery).frame(width: 84, height: 84)
            Spacer(minLength: Theme.Space.s)
            VStack(alignment: .leading, spacing: 3) {
                Text.ganz("Eine Karte").font(.system(size: 12, weight: .semibold))
                Text.ganz("So sehen Flächen in der App aus.").font(.system(size: 11))
            }
            .foregroundStyle(Theme.text).multilineTextAlignment(.leading).glassCard(padding: 11, radius: 18)
            Spacer(minLength: Theme.Space.s)
            bar
        }
        .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 10).frame(maxWidth: .infinity).frame(height: 244)
        .background { Image(.himmelBedeckt).resizable().scaledToFill().overlay { Theme.page.opacity(0.2) } }
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
        .dynamicTypeSize(.large).allowsHitTesting(false).accessibilityHidden(true)
    }

    private var bar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(["house.fill", "text.book.closed.fill", "figure.run", "heart.fill"], id: \.self) { Image(systemName: $0).frame(maxWidth: .infinity) }
            }
            .font(.system(size: 13)).padding(.horizontal, 6).frame(height: 36).glassSurface(in: .capsule)
            Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).frame(width: 36, height: 36).glassSurface(in: .circle)
        }
        .foregroundStyle(Theme.text).environment(\.glassSample, true)
    }
}

// MARK: Neigung

private struct NeigungAbschnitt: View {
    @Environment(AppModel.self) private var model
    @ActiveGlass private var glass

    var body: some View {
        Section {
            // Gesperrt steht er auf „aus“, die eigene Wahl bleibt gespeichert.
            Toggle(isOn: Binding(get: { glass.movesLight }, set: { isOn in model.update(\.settings, recompute: false) { $0.lightFollowsTilt = isOn } })) {
                FarbLabel("Licht folgt der Neigung", "iphone.radiowaves.left.and.right", Theme.load, detail: needsGlass ? "Nur mit Glas" : nil)
            }
            .disabled(glass.tiltBlock != nil)
            if glass.movesLight {
                VStack(spacing: Theme.Space.s) {
                    StaerkeRegler(title: "Stärke der Neigung", level: Binding(get: { model.data.settings.tiltLevel }, set: { level in model.update(\.settings, recompute: false) { $0.tiltLevel = level } }))
                    NeigungBeispiel()
                }
                .padding(.vertical, Theme.Space.xs)
            }
        } footer: {
            if glass.tiltBlock == .motion {
                Sperrgrund(text: "In den iOS-Einstellungen ist „Bewegung reduzieren“ an. Deshalb bleibt das Licht ruhig.")
            } else {
                Text.ganz("Der Glanz auf dem Glas wandert, wenn du das iPhone kippst.")
            }
        }
        .listRowBackground(Theme.card)
    }

    private var needsGlass: Bool { glass.tiltBlock == .withoutGlass || glass.tiltBlock == .transparency }
}

/// Warum eine Wahl gerade gesperrt ist.
private struct Sperrgrund: View {
    let text: String
    var body: some View {
        ZeichenReihe(spacing: 9) {
            Image(systemName: "info.circle").foregroundStyle(Theme.textSoft).accessibilityHidden(true)
        } content: {
            Text.ganz(text).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
