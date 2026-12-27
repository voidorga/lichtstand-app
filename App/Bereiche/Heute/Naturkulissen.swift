import LichtstandUI
import SwiftUI

// Landschaften hinter den Tagesseiten, alle aus `Scripts/naturkulissen.py`. Erholung und Schlaf zeigen denselben Bergsee, einmal morgens, einmal nachts.

/// Bergsee am Morgen hinter der Erholung.
struct LandscapeBackdrop: View {
    var body: some View { Backdrop(image: .landschaft, height: 460, shade: 0.05) }
}

/// Derselbe Bergsee bei Nacht hinter dem Schlaf.
struct NightLakeBackdrop: View {
    var body: some View { Backdrop(image: .landschaftNacht, height: 460, shade: 0.05, ground: Theme.nightPage) }
}

/// Stilles Wasser hinter dem Stress.
struct LakeBackdrop: View {
    var body: some View { Backdrop(image: .landschaftWasser, height: 460, shade: 0.05) }
}

/// Abendliche Felsen hinter der Belastung.
struct RockBackdrop: View {
    var body: some View { Backdrop(image: .landschaftFels, height: 460, shade: 0.08) }
}
