import LichtstandUI
import SwiftUI
import UIKit

/// Eine zweite Rückfrage gleich nach der ersten verschluckt SwiftUI, solange deren Fenster noch schließt. Jeder Ablauf, der aus einer Rückfrage heraus
/// beginnt und mit einer weiteren enden kann, wartet deshalb zuerst hier.
@MainActor
enum Rueckfragen {
    /// Kehrt zurück, sobald keine mehr zu sehen ist, spätestens nach zwei Sekunden.
    static func closed() async {
        for _ in 0..<40 {
            // Auch beim ersten Mal: Erst danach hat SwiftUI vermerkt, dass die Rückfrage zu ist.
            try? await Task.sleep(for: .milliseconds(50))
            if !isShown { return }
        }
    }
    private static var isShown: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).contains { window in
            var top = window.rootViewController
            while let next = top?.presentedViewController { if next is UIAlertController { return true }; top = next }
            return false
        }
    }
}

extension View {
    /// Der einzige Weg zu einer Rückfrage. Ein `alert` nimmt die Farbe der Stelle an, an der er hängt: In einem Formular war „Abbrechen“ grün, daneben weiß.
    /// Hier hängt er an einem leeren Hintergrund mit eigener Farbe, und was sichtbar ist, behält seine.
    func rueckfrage<Actions: View, Message: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> Actions, @ViewBuilder message: @escaping () -> Message) -> some View {
        background { Color.clear.alert(Text(verbatim: title), isPresented: isPresented, actions: actions, message: message).tint(Theme.text) }
    }

    func rueckfrage<Item, Actions: View, Message: View>(_ title: String, isPresented: Binding<Bool>, presenting item: Item?, @ViewBuilder actions: @escaping (Item) -> Actions,
                                                        @ViewBuilder message: @escaping (Item) -> Message) -> some View {
        background { Color.clear.alert(Text(verbatim: title), isPresented: isPresented, presenting: item, actions: actions, message: message).tint(Theme.text) }
    }
}
