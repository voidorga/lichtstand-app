import LichtstandUI
import SwiftUI
import UserNotifications

@main
struct LichtstandApp: App {
    @State private var model: AppModel
    @State private var router = AppRouter()

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        // Hier und nicht erst auf einer Seite: Für einen Tipp auf dem Sperrbildschirm startet iOS die App ohne Fenster.
        KraftFern.connect(model)
        KraftUhr.shared.connect(model)
        BackgroundRefresh.register()
        UNUserNotificationCenter.current().delegate = ForegroundNotices.shared
        #if DEBUG
        if let section = Pruefansicht.current?.section { _router = State(initialValue: AppRouter(section: section)) }
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView().schriftgradMelden().eintragMeldung().environment(model).environment(router) }
            .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) { await BackgroundRefresh.run(model) }
    }
}
