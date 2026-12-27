import Foundation

/// Beleg, dass geladen ist und alles bis dahin Eingetragene eingerechnet. Nur `Recalculation` stellt ihn aus. Wer für den Assistenten
/// oder eine eigene KI liest, braucht ihn, sonst bekäme sie Werte von vor dem Eintrag. Jedes Mal neu holen, nicht aufheben.
public struct Settled: Sendable { init() {} }

/// Rechnet nach Änderungen neu. Wer ändert, meldet das nur (`request`) und wartet nie. Wer frische Werte braucht, wartet (`settled`).
/// Es läuft immer höchstens eine Rechnung, deshalb kann keine ältere eine neuere überschreiben. Was währenddessen dazukommt,
/// rechnet der nächste Durchgang gesammelt mit.
@MainActor
public final class Recalculation<Input: Sendable, Output: Sendable> {
    private let read: @MainActor () -> Input?
    private let calculate: @Sendable (Input) async -> Output
    private let take: @MainActor (Output) -> Void
    /// Nummern der Änderungen: gemeldet, zum Rechnen fällig (nach der Pause) und eingerechnet.
    private var requested = 0, due = 0, finished = 0
    /// Zählt andere Herkünfte der Daten. Eine Rechnung von davor gilt nicht mehr.
    private var source = 0
    private var running: Task<Void, Never>?, pause: Task<Void, Never>?
    /// `goal`: so weit muss gerechnet sein, `nil`: Es geht nur um das Ende des ersten Lesens.
    private struct Waiter { let id: UUID, goal: Int?, resume: CheckedContinuation<Void, any Error> }
    /// Eine Liste, denn wer zuerst wartet, kommt zuerst dran.
    private var waiting: [Waiter] = []
    /// Vor dem Ende des ersten Ladens fehlen Messwerte: Änderungen werden nur vorgemerkt, und es gibt keinen Beleg.
    /// Gilt am Anfang und nach `discard`, bis `finishLoading` das Ende meldet, auch das eines gescheiterten Ladens.
    public private(set) var isLoading = true
    /// Das erste Lesen ist gescheitert, und gerade läuft ein neuer Versuch. Belege gibt es trotzdem, sie zählen dann nur die eigenen Einträge.
    private var readsAgain = false
    /// Gerade wird gelesen, und Messwerte gibt es noch keine: beim ersten Laden und bei jedem Versuch nach einem gescheiterten.
    public var isReadingFirst: Bool { isLoading || readsAgain }

    /// `read` holt den Stand (`nil`: Den Besitzer gibt es nicht mehr, dann ist Schluss), `calculate` rechnet abseits der Oberfläche, `take` übernimmt das Ergebnis.
    public init(read: @escaping @MainActor () -> Input?, calculate: @escaping @Sendable (Input) async -> Output, take: @escaping @MainActor (Output) -> Void) {
        self.read = read; self.calculate = calculate; self.take = take
    }

    /// Es hat sich etwas geändert. Kehrt sofort zurück. Mit `delay` werden schnelle Änderungen hintereinander zusammengefasst.
    public func request(after delay: Duration? = nil) {
        requested += 1
        pause?.cancel(); pause = nil
        guard !isLoading else { return }
        guard let delay else { return start() }
        pause = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.start() }
        }
    }

    /// Nur fürs Laden: rechnet sofort und wartet darauf, auch vor dem Ende des ersten Ladens. Darum ohne Beleg.
    public func calculateNow() async {
        requested += 1
        let goal = requested
        while finished < goal { start(); await running?.value }
    }

    /// Das erste Laden ist zu Ende, gelungen oder nicht. Was währenddessen dazukam, wird jetzt gerechnet.
    public func finishLoading() {
        isLoading = false; readsAgain = false
        if finished < requested { start() }
        release()
    }

    /// Nichts mehr einzurechnen. Anders als `settledNow` auch während des Ladens wahr.
    public var isUpToDate: Bool { finished == requested }

    /// Beleg ohne zu warten, `nil`, solange geladen wird oder noch etwas einzurechnen ist.
    public var settledNow: Settled? { !isLoading && isUpToDate ? Settled() : nil }

    /// Wartet, bis geladen und alles eingerechnet ist, was bis zu diesem Aufruf gemeldet wurde. Wirft nur, wenn der Aufrufer abbricht.
    public func settled() async throws -> Settled {
        let goal = requested
        if !isLoading, finished < goal { start() }
        while isLoading || finished < goal {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (resume: CheckedContinuation<Void, any Error>) in
                    if Task.isCancelled { resume.resume(throwing: CancellationError()) } else { waiting.append(Waiter(id: id, goal: goal, resume: resume)) }
                }
            } onCancel: {
                Task { @MainActor in
                    guard let place = self.waiting.firstIndex(where: { $0.id == id }) else { return }
                    self.waiting.remove(at: place).resume.resume(throwing: CancellationError())
                }
            }
        }
        try Task.checkCancellation()
        return Settled()
    }

    /// Vor einem Lesen, solange es noch keine Messwerte gibt. Beim ersten Laden ändert es nichts.
    public func beginReading() { if !isLoading { readsAgain = true } }

    /// Es liest niemand mehr, auch wenn kein Ergebnis kam. Ohne diesen Ruf bliebe nach einem abgebrochenen Versuch alles gesperrt.
    public func endReading() { readsAgain = false; release() }

    /// Wartet nur auf das Ende dieses Lesens (`isReadingFirst`), auch eines gescheiterten, nicht auf die Berichte. Danach kann schon wieder gelesen werden,
    /// deshalb `isReadingFirst` noch einmal fragen. Bricht nicht ab, wenn der Aufrufer es tut: Er wartet, um etwas zu Ende zu bringen.
    public func firstLoad() async {
        guard isReadingFirst else { return }
        try? await withCheckedThrowingContinuation { (resume: CheckedContinuation<Void, any Error>) in waiting.append(Waiter(id: UUID(), goal: nil, resume: resume)) }
    }

    /// Andere Herkunft der Daten: Alles Gemeldete und die laufende Rechnung gelten nicht mehr, und es wird neu geladen.
    public func discard() {
        source += 1; finished = requested; due = requested; isLoading = true; readsAgain = false
        pause?.cancel(); pause = nil; running = nil
    }

    private func release() {
        func isDue(_ waiter: Waiter) -> Bool { if let goal = waiter.goal { !isLoading && goal <= finished } else { !isReadingFirst } }
        let done = waiting.filter(isDue)
        waiting.removeAll(where: isDue)
        for waiter in done { waiter.resume.resume() }
    }

    /// Den Besitzer der Daten gibt es nicht mehr: Niemand meldet noch ein Ende.
    private func abandon() {
        for waiter in waiting { waiter.resume.resume(throwing: CancellationError()) }
        waiting = []
    }

    private func start() {
        pause?.cancel(); pause = nil
        due = requested
        guard running == nil, finished < due else { return }
        let source = source
        running = Task {
            while source == self.source, finished < due {
                let number = requested
                guard let input = read() else { discard(); return abandon() }
                let output = await calculate(input)
                guard source == self.source else { return }
                finished = number
                take(output)
                release()
            }
            if source == self.source { running = nil }
        }
    }
}
