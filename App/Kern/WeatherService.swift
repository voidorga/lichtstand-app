import CoreLocation
import Foundation
import LichtstandKit
import MapKit
import Observation
import WeatherKit

/// Aktuelles Wetter und Ortsname von Apple. Dorthin gehen nur auf zwei Nachkommastellen gerundete Koordinaten (rund 1 km).
/// Heißt wie der Dienst aus WeatherKit, der deshalb immer `WeatherKit.WeatherService` geschrieben wird.
@MainActor @Observable
final class WeatherService {
    static let shared = WeatherService()

    /// Was für das Wetter das iPhone verlässt. Steht überall, wo man es einschalten kann.
    static let privacy = "Dafür " + sent
    /// Unter dem Schalter in Appearance, dort stehen noch andere Einstellungen.
    static let switchPrivacy = "Für „Wetter anzeigen“ " + sent
    private static let sent = "schickt Lichtstand deinen auf etwa einen Kilometer gerundeten Standort an Apple, für das Wetter und den Ortsnamen. Gesundheitswerte sind nicht dabei."

    /// Apple verlangt sein Zeichen und den Verweis auf die Rechtsseite überall, wo Wetter steht, siehe `WetterQuelle`.
    static let mark = "\u{F8FF} Weather"
    /// Bis Apple geantwortet hat, gelten die feste Adresse und das Zeichen als Text.
    struct Source { var legalPage = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!, lightMark: URL?, darkMark: URL? }
    private(set) var source = Source()

    struct Current { var temperature: Double, symbol: String, text: String, place: String?, sun: SunTimes }
    private(set) var current: Current?
    private(set) var problem: String?
    /// Der Grund für `problem` ist die fehlende Erlaubnis für den Standort.
    private(set) var lacksLocation = false

    @ObservationIgnored private var loaded: Date?
    @ObservationIgnored private var isLoading = false
    /// Falsch, sobald das Wetter ausgeschaltet ist. Eine laufende Abfrage hört dann auf, bevor der Standort das iPhone verlässt.
    @ObservationIgnored private var isWanted = false
    @ObservationIgnored private let locator = Locator()
    private static let lifetime: TimeInterval = 30 * 60

    private init() {}

    #if DEBUG
    @ObservationIgnored private var hasRetried = false
    /// Festes Wetter statt Standort und Netz, siehe `Pruefansicht.WeatherSample`.
    private func show(_ sample: Pruefansicht.WeatherSample) {
        lacksLocation = sample == .denied
        switch sample {
        case .denied: current = nil; problem = Locator.Problem.denied.localizedDescription
        case .failed where !hasRetried: current = nil; problem = NetworkText.german(URLError(.notConnectedToInternet))
        case .evening: finish(Current(temperature: 21, symbol: "sun.max.fill", text: "Klar", place: "Hamburg", sun: SunTimes(sunrises: [Date().addingTimeInterval(-9 * 3600)], sunsets: [Date().addingTimeInterval(1200)], isDay: true)))
        default: finish(Current(temperature: 4, symbol: "cloud.fill", text: "Bedeckt", place: "Hamburg", sun: SunTimes(sunrises: [], sunsets: [], isDay: true)))
        }
    }
    #endif

    private func finish(_ new: Current) { current = new; problem = nil; lacksLocation = false; loaded = Date() }

    /// Nach dem Ausschalten: laufende Abfrage verwerfen, Werte vergessen.
    func stop() { isWanted = false; current = nil; problem = nil; lacksLocation = false; loaded = nil }

    /// „Erneut versuchen“: Bis zur Antwort steht wieder da, dass geladen wird.
    func retry() async {
        problem = nil; lacksLocation = false; loaded = nil
        #if DEBUG
        hasRetried = true
        #endif
        await refresh()
    }

    func refresh() async {
        isWanted = true
        if let loaded, Date().timeIntervalSince(loaded) < Self.lifetime { return }
        guard !isLoading else { return }
        isLoading = true; defer { isLoading = false }
        #if DEBUG
        if let sample = Pruefansicht.weatherSample { show(sample); return }
        #endif
        // Eigener Task: Verlässt jemand die Seite, die das Wetter angefragt hat, ist das kein Fehler beim Laden.
        await Task { await load() }.value
    }

    private func load() async {
        do {
            let exact = try await locator.locate()
            guard isWanted else { return }
            let latitude = Self.rounded(exact.coordinate.latitude), longitude = Self.rounded(exact.coordinate.longitude)
            async let place = Self.placeName(latitude: latitude, longitude: longitude)
            let new = try await Self.fetch(latitude: latitude, longitude: longitude)
            let name = await place
            guard isWanted else { return }
            finish(Current(temperature: new.temperature, symbol: new.symbol, text: new.text, place: name, sun: new.sun))
            Task { await loadSource() }
        } catch is CancellationError {
        } catch {
            guard isWanted else { return }
            // Ein paar Stunden altes Wetter hilft nicht mehr weiter.
            if loaded.map({ Date().timeIntervalSince($0) > 2 * 3600 }) ?? true { current = nil }
            problem = NetworkText.german(error); lacksLocation = (error as? Locator.Problem) == .denied
        }
    }

    private static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    private struct Unavailable: LocalizedError { var errorDescription: String? { "Das Wetter ist gerade nicht verfügbar. Versuche es später noch einmal." } }

    private static func fetch(latitude: Double, longitude: Double) async throws -> Current {
        let now = Date(), place = CLLocation(latitude: latitude, longitude: longitude)
        do {
            // Gestern, heute und morgen am Ort: Im Norden wird es erst nach Mitternacht dunkel.
            let (current, days) = try await WeatherKit.WeatherService.shared.weather(
                for: place, including: .current, .daily(startDate: now.addingTimeInterval(-48 * 3600), endDate: now.addingTimeInterval(24 * 3600)))
            let (symbol, text) = describe(current)
            let sun = SunTimes(days: days.map { (start: $0.date, sunrise: $0.sun.sunrise, sunset: $0.sun.sunset) }, isDay: current.isDaylight, now: now)
            return Current(temperature: current.temperature.converted(to: .celsius).value, symbol: symbol, text: text, place: nil, sun: sun)
        } catch let error as URLError { throw error
        } catch let error as CancellationError { throw error
        } catch { throw Unavailable() }     // Die Texte von WeatherKit sind nicht für die Oberfläche gedacht.
    }

    /// Fehlt die Antwort, bleibt es beim festen Verweis. Das Wetter hängt nicht daran.
    private func loadSource() async {
        guard source.darkMark == nil, let answer = try? await WeatherKit.WeatherService.shared.attribution else { return }
        source = Source(legalPage: answer.legalPageURL, lightMark: answer.combinedMarkLightURL, darkMark: answer.combinedMarkDarkURL)
    }

    private static func placeName(latitude: Double, longitude: Double) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: latitude, longitude: longitude)) else { return nil }
        request.preferredLocale = Locale(identifier: "de_DE")
        let items = try? await request.mapItems
        return items?.first?.addressRepresentations?.cityName
    }

    /// Eigene Zeichen und Wörter, damit Himmel (`SkyBackdrop`) und Text in jeder Sprache des iPhones gleich bleiben.
    private static func describe(_ now: CurrentWeather) -> (String, String) {
        let isDay = now.isDaylight
        switch now.condition {
        case .clear: return (isDay ? "sun.max.fill" : "moon.stars.fill", "Klar")
        case .mostlyClear: return (isDay ? "sun.max.fill" : "moon.stars.fill", "Überwiegend klar")
        case .partlyCloudy: return (isDay ? "cloud.sun.fill" : "cloud.moon.fill", "Teils bewölkt")
        case .mostlyCloudy: return ("cloud.fill", "Stark bewölkt")
        case .cloudy: return ("cloud.fill", "Bedeckt")
        case .foggy: return ("cloud.fog.fill", "Nebel")
        case .haze: return (isDay ? "sun.haze.fill" : "moon.haze.fill", "Dunst")
        case .smoky: return ("smoke.fill", "Rauch")
        case .blowingDust: return (isDay ? "sun.dust.fill" : "moon.dust.fill", "Staub")
        case .breezy: return ("wind", "Leichter Wind")
        case .windy: return ("wind", "Windig")
        case .hot: return ("thermometer.high", "Heiß")
        case .frigid: return ("thermometer.low", "Eiskalt")
        case .drizzle: return ("cloud.drizzle.fill", "Nieselregen")
        case .rain: return ("cloud.rain.fill", "Regen")
        case .heavyRain: return ("cloud.heavyrain.fill", "Starker Regen")
        case .sunShowers: return ("cloud.sun.rain.fill", "Schauer mit Sonne")
        case .freezingDrizzle: return ("cloud.sleet.fill", "Gefrierender Niesel")
        case .freezingRain: return ("cloud.sleet.fill", "Gefrierender Regen")
        case .sleet, .wintryMix: return ("cloud.sleet.fill", "Schneeregen")
        case .flurries: return ("cloud.snow.fill", "Leichter Schnee")
        case .sunFlurries: return ("cloud.snow.fill", "Schnee mit Sonne")
        case .snow: return ("cloud.snow.fill", "Schnee")
        case .heavySnow: return ("cloud.snow.fill", "Starker Schnee")
        case .blowingSnow: return ("wind.snow", "Schneetreiben")
        case .blizzard: return ("wind.snow", "Schneesturm")
        case .hail: return ("cloud.hail.fill", "Hagel")
        case .isolatedThunderstorms: return ("cloud.bolt.rain.fill", "Einzelne Gewitter")
        case .scatteredThunderstorms: return ("cloud.bolt.rain.fill", "Örtlich Gewitter")
        case .thunderstorms: return ("cloud.bolt.rain.fill", "Gewitter")
        case .strongStorms: return ("cloud.bolt.rain.fill", "Schwere Gewitter")
        case .tropicalStorm: return ("tropicalstorm", "Tropensturm")
        case .hurricane: return ("hurricane", "Hurrikan")
        // Kommt mit einem neuen iOS etwas dazu, gilt die Angabe von Apple.
        @unknown default: return (now.symbolName, now.condition.description)
        }
    }
}

/// Fragt den ungefähren Standort genau einmal ab.
@MainActor
private final class Locator: NSObject, CLLocationManagerDelegate {
    enum Problem: LocalizedError {
        case denied, notFound
        var errorDescription: String? {
            switch self {
            case .denied: "Für das Wetter fehlt der Standort. Du kannst ihn in den iOS-Einstellungen unter Lichtstand erlauben."
            case .notFound: "Dein Standort ließ sich gerade nicht bestimmen."
            }
        }
    }

    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation, any Error>?

    override init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.delegate = self
    }

    func locate() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            finish(.failure(CancellationError()))       // höchstens eine Anfrage zur Zeit
            waiting = continuation
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { proceed() }
        }
    }

    private func proceed() {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: break
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: finish(.failure(Problem.denied))
        }
    }

    private func finish(_ result: Result<CLLocation, any Error>) {
        waiting?.resume(with: result); waiting = nil
    }

    // Core Location ruft auf dem Thread zurück, auf dem der Manager entstand: dem Hauptthread.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { proceed() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        MainActor.assumeIsolated { finish(.success(location)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let isDenied = (error as? CLError)?.code == .denied
        MainActor.assumeIsolated { finish(.failure(isDenied ? Problem.denied : Problem.notFound)) }
    }
}
