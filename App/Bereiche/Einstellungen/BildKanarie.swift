#if DEBUG
import LichtstandKit
import SwiftUI

/// Probe für `Kanarienprobe`: das Profilbild. Der Vergleich beider Durchgänge zeigt auch, ob irgendwo „hat ein Bild“ steht.
extension Kanarienprobe {
    static let bild = Kanarienprobe(
        clear: { _ in try? Fotomappe.shared.removePortrait() },
        fill: { _ in
            guard let data = FotoBeispiel.berge.data, let small = Fotoleser.small(data, for: .profile), let crop = PhotoCrop(width: small.size.width, height: small.size.height),
                  let photo = Fotoleser.cut(small, crop, for: .profile) else { return false }
            return (try? Fotomappe.shared.put(photo)) != nil
        },
        arrived: { _ in Fotomappe.shared.portrait != nil && (try? Fotomappe.portraitFile()) != nil },
        words: [Fotomappe.person.uuidString, FotoBeispiel.mark])
}
#endif
