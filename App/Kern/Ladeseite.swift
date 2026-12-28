import LichtstandKit
import LichtstandUI
import SwiftUI

/// Zeigt eine Hauptseite oder ein Blatt oder den Platzhalter dafür, solange `AppModel.awaitsFirstValues` gilt. Die Seite entsteht erst mit den Werten,
/// deshalb zeigt keine „–“ oder „Noch keine Werte“, während Apple Health noch liest.
struct Ladeseite<Content: View>: View {
    let kind: SkeletonPage.Kind
    @ViewBuilder let content: () -> Content
    @Environment(AppModel.self) private var model
    init(_ kind: SkeletonPage.Kind, @ViewBuilder content: @escaping () -> Content) { self.kind = kind; self.content = content }

    var body: some View {
        ZStack {
            if model.awaitsFirstValues { Platzhalterseite(kind: kind).transition(.opacity) } else { content().transition(.opacity) }
        }
        .animation(.smooth(duration: 0.35), value: model.awaitsFirstValues)
    }
}

/// Eigene Navigation, damit der Inhalt auf derselben Höhe beginnt wie später, und derselbe Hintergrund wie die Seite.
private struct Platzhalterseite: View {
    let kind: SkeletonPage.Kind
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            switch kind {
            case .overview: page.toolbar { knopf }.scrollingBackdrop { SkyBackdrop(weather: weather, daytime: .at(model.clock)) }
            case .fitness: page.toolbar { knopf }.trainingScreen()
            case .biology: page.toolbar { knopf }.background { BioHimmel().ignoresSafeArea() }
            case .entry:
                page.pageBackground().navigationTitle("Eintragen")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { Haptic.tap.play(); dismiss() } } }
            case .journal: page.toolbar { knopf }.pageBackground()
            case .detail: page.toolbar { schliessen }.trainingScreen()
            case .list: page.toolbar { schliessen }.pageBackground(Theme.load, trailing: Theme.sleep)
            }
        }
    }

    /// Steht für die Knöpfe der Seite. Ohne einen Eintrag hätte die Kopfleiste keine Höhe, und der Inhalt spränge beim Umblenden nach unten.
    private var knopf: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { Circle().fill(Theme.cardStrong).frame(width: 44, height: 44).accessibilityHidden(true) }
            .sharedBackgroundVisibility(.hidden)
    }

    /// Plan und Änderungen öffnen sich als Blatt.
    private var schliessen: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { Haptic.tap.play(); dismiss() } }
    }

    private var weather: String? { model.data.settings.weatherEnabled ? WeatherService.shared.current?.symbol : nil }

    /// Derselbe Abstand wie auf der Seite, `testLaden` vergleicht die Titel.
    private var top: Double { switch kind { case .journal: 26; case .entry: Theme.Space.l; case .biology: Theme.Space.xs; default: Theme.Space.s } }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if kind == .journal { JournalKopf() }
                VStack(spacing: 0) {
                    if kind == .fitness { PageTitle("Fitness", alignment: .center) }
                    SkeletonPage(kind)
                }
                .padding(.horizontal, Theme.Space.l).padding(.top, top)
            }
        }
        .scrollDisabled(true).navigationBarTitleDisplayMode(.inline)
    }
}

/// Kopf des Journals auf seiner abgesetzten Fläche, darunter die Woche.
private struct JournalKopf: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle("Journal").padding(.horizontal, Theme.Space.l)
            Skeleton {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    SkeletonBlock(width: 110)
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { _ in
                            VStack(spacing: Theme.Space.m) { SkeletonBlock(width: 20, height: 12, radius: 6); SkeletonRing(width: 2).frame(width: 25) }.frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
            }
            Theme.line.frame(height: 1)
        }
        .background { Theme.raised.padding(.top, -1200) }
    }
}
