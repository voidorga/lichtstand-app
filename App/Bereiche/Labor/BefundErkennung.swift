import LichtstandKit
import PDFKit
import Vision

/// Liest den Text eines Dokuments mit der Texterkennung von iOS, Seite für Seite und nur auf dem iPhone.
/// Der Text bleibt im Speicher, bis die Prüfseite zu ist. Er wird nirgends gesichert, gesendet oder protokolliert.
enum BefundErkennung {
    /// Längere Kante der Seite in Pixeln, wie beim Ablegen.
    private static let side: CGFloat = 2400

    /// `progress`: welche Seite gerade an der Reihe ist und wie viele es sind. Wirft beim Abbrechen und wenn sich keine Seite lesen lässt.
    /// `unread`: Seiten, bei denen es nicht ging, ab 1. Eine leere Rückseite zählt nicht.
    static func pages(_ data: Data, progress: @MainActor @Sendable (Int, Int) -> Void) async throws -> (pages: [ReportPage], unread: [Int]) {
        guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.pageCount > 0 else { throw DokumentFehler.unreadable }
        let count = pdf.pageCount
        var pages: [ReportPage] = [], unread: [Int] = [], problem: (any Error)?
        for index in 0..<count {
            try Task.checkCancellation()
            await progress(index + 1, count)
            guard let picture = autoreleasepool(invoking: { drawn(pdf, index) }) else { pages.append(ReportPage()); unread.append(index + 1); continue }
            do { pages.append(try await read(picture)) } catch is CancellationError { throw CancellationError() } catch { problem = error; pages.append(ReportPage()); unread.append(index + 1) }
        }
        try Task.checkCancellation()
        if unread.count == count { throw problem ?? DokumentFehler.unreadable }
        return (pages: pages, unread: unread)
    }

    private static func drawn(_ pdf: PDFDocument, _ index: Int) -> CGImage? {
        guard let page = pdf.page(at: index) else { return nil }
        let bounds = page.bounds(for: .cropBox).size
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let isTurned = page.rotation % 180 != 0
        let size = isTurned ? CGSize(width: bounds.height, height: bounds.width) : bounds
        let scale = side / max(size.width, size.height)
        return page.thumbnail(of: CGSize(width: size.width * scale, height: size.height * scale), for: .cropBox).cgImage
    }

    private static func read(_ picture: CGImage) async throws -> ReportPage {
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        // Sie „verbessert“ Kürzel und Zahlen zu Wörtern.
        request.textRecognitionOptions.useLanguageCorrection = false
        let found = try await request.perform(on: picture)
        let ratio = Double(picture.height) / Double(max(picture.width, 1))
        var page = ReportPage()
        for item in found {
            for line in item.document.text.lines { page.pieces.append(piece(line, ratio: ratio)) }
            for table in item.document.tables {
                page.tables.append(table.rows.map { row in row.map { cell in cell.content.text.transcript } })
            }
        }
        return page
    }

    /// Vision zählt von unten links und in Seitenlängen, `ReportPiece` von oben und in Seitenbreiten.
    private static func piece(_ line: RecognizedTextObservation, ratio: Double) -> ReportPiece {
        func place(_ point: NormalizedPoint) -> (x: Double, y: Double) { (x: Double(point.x), y: (1 - Double(point.y)) * ratio) }
        let topLeft = place(line.topLeft), bottomLeft = place(line.bottomLeft), topRight = place(line.topRight), bottomRight = place(line.bottomRight)
        // Apple nennt nur 0 bis 1. Beobachtet sind drei Stufen: 1, 0,5 und selten 0,3.
        let confidence: Float = line.topCandidates(1).first?.confidence ?? 1
        return ReportPiece(line.transcript, left: (topLeft.x + bottomLeft.x) / 2, leftY: (topLeft.y + bottomLeft.y) / 2,
                           right: (topRight.x + bottomRight.x) / 2, rightY: (topRight.y + bottomRight.y) / 2,
                           height: hypot(bottomLeft.x - topLeft.x, bottomLeft.y - topLeft.y), isFaint: confidence < 0.5)
    }
}
