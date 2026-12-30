import LichtstandUI
import SwiftUI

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

@MainActor
enum Rueckfragen {
    /// Wartet, bis keine Rückfrage mehr zu sehen ist, höchstens drei Sekunden. Was ein Knopf darin als Nächstes öffnet, kommt erst danach.
    static func closed() async {
        for _ in 0..<60 where isShown { try? await Task.sleep(for: .milliseconds(50)) }
    }
    private static var isShown: Bool {
        let roots = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).compactMap(\.rootViewController)
        return roots.contains { root in sequence(first: root) { $0.presentedViewController }.contains { $0 is UIAlertController } }
    }
}
