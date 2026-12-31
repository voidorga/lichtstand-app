import ActivityKit
import LichtstandKit
import LichtstandUI
import SwiftUI
import WidgetKit

/// Laufendes Krafttraining auf Sperrbildschirm und Dynamic Island. Tippen öffnet die Trainingsseite, die Knöpfe wirken ohne die App.
struct KraftAktivitaetWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KraftAktivitaetAttribute.self) { context in
            let picture = KraftBild(context)
            KraftAktivitaetAnsicht(picture: picture)
                .activityBackgroundTint(Theme.Fitness.lockGround)
                .activitySystemActionForegroundColor(Theme.text)
                .widgetURL(picture.target)
        } dynamicIsland: { context in
            let picture = KraftBild(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { KraftInselTitel(picture: picture) }
                DynamicIslandExpandedRegion(.trailing) { KraftInselWerte(picture: picture) }
                DynamicIslandExpandedRegion(.bottom) { KraftInselInhalt(picture: picture) }
            } compactLeading: {
                KraftInselLinks(picture: picture)
            } compactTrailing: {
                KraftInselRechts(picture: picture)
            } minimal: {
                KraftInselMinimal(picture: picture)
            }
            .contentMargins([.leading, .trailing], 20, for: .expanded).contentMargins(.bottom, KraftInselInhalt.bottom, for: .expanded)
            .keylineTint(Theme.Fitness.workSign)
            .widgetURL(picture.target)
        }
    }
}

private extension KraftBild {
    init(_ context: ActivityViewContext<KraftAktivitaetAttribute>) {
        self.init(id: context.attributes.sessionID, title: context.attributes.title, stand: context.state, isStale: context.isStale)
    }
}
