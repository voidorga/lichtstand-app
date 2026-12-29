#if DEBUG
import CoreImage
import LichtstandUI
import UIKit

/// Erfundene Befunde für die Bedientests, erst beim Test gezeichnet. Namen, Anschrift und Werte gibt es nicht.
enum Probebefund: String {
    /// Zwei Seiten als PDF, Tabelle mit Linien.
    case linien
    /// Eine Seite wie `linien`, aber nur mit Eingang und Ausdruck.
    case eingang
    /// Foto ohne Linien, das Blatt liegt schief.
    case schief
    /// Foto eines Ausdrucks: Perspektive, Schatten, Falten, Unschärfe, Rauschen.
    case papier
    /// Körperscan mit verlorenem Komma und Blutdruck.
    case scan
    /// Brief ohne Werte, aber mit Anschrift, Telefon und Aktenzeichen.
    case leer

    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)

    func document() throws -> NeuesDokument {
        guard self == .linien || self == .eingang else {
            guard let data = photo().jpegData(compressionQuality: 0.6) else { throw DokumentFehler.unreadable }
            return try Dokumentleser.photos([data], title: "Probebefund")
        }
        let pages = self == .linien ? 2 : 1
        let pdf = UIGraphicsPDFRenderer(bounds: Self.page).pdfData { context in
            for number in 0..<pages { context.beginPage(); draw(number, in: context.cgContext) }
        }
        return NeuesDokument(pdf: pdf, pages: pages, title: "Probebefund", checksum: "probebefund")
    }

    // MARK: Text

    private static let head = ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich"]
    private static let blood = [head, ["Leukozyten", "6,2", "Tsd/µl", "4,0 - 10,0"], ["Hämoglobin", "15,1", "g/dl", "13,5 - 17,5"], ["Ferritin", "88", "µg/l", "30 - 400"],
                                ["CRP", "<0,6", "mg/l", "< 5,0"], ["LDL-Cholesterin", "128 +", "mg/dl", "< 116"], ["TSH", "1,84", "mU/l", "0,40 - 4,00"]]

    private var lines: [String] {
        switch self {
        case .linien, .schief, .papier: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Befundnummer 4711-0815", "Entnahme: 14.11.2025 08:15   Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .eingang: ["Musterlabor, Musterweg 12, 01234 Musterstadt", "Eingang: 14.11.2025   Ausdruck: 17.11.2025"]
        case .scan: ["Musterstudio, Musterweg 12, 01234 Musterstadt", "Messung: 14.11.2025 09:41"]
        case .leer: ["Musterpraxis, Musterweg 12, 01234 Musterstadt", "Telefon 01234 567890   Aktenzeichen 4711", "17.11.2025"]
        }
    }

    private func rows(_ number: Int) -> [[String]] {
        switch self {
        case .linien where number == 1: [Self.head, ["Vitamin D", "24", "ng/ml", "30 - 60"], ["Mustermarker", "34", "U/l", "13 - 60"]]
        case .linien, .eingang, .schief, .papier: Self.blood
        case .scan: [["Messung", "Ergebnis", "Einheit", "Normbereich"], ["Gewicht", "82,4", "kg", "62 - 84"], ["Körperfettanteil", "185", "%", "10 - 20"], ["Muskelmasse", "38,9", "kg", "31 - 40"], ["Blutdruck", "128/82", "mmHg", ""]]
        case .leer: [["Guten Tag,"], ["Ihre Kontrolle war ohne Auffälligkeiten."], ["Kommen Sie in 6 Monaten wieder."]]
        }
    }

    private func draw(_ number: Int, in context: CGContext) {
        UIColor(Theme.text).setFill(); context.fill(Self.page)
        func write(_ text: String, x: CGFloat, y: CGFloat, isBold: Bool = false) {
            (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 12, weight: isBold ? .semibold : .regular), .foregroundColor: UIColor(Theme.onAccent)])
        }
        for (index, line) in lines.enumerated() { write(line, x: 50, y: 50 + CGFloat(index) * 22) }
        for (index, row) in rows(number).enumerated() {
            let y: CGFloat = 170 + CGFloat(index) * 30
            for (column, cell) in row.enumerated() { write(cell, x: [56, 230, 330, 420][min(column, 3)], y: y + 7, isBold: index == 0 && row.count > 1) }
            if self == .linien || self == .eingang || self == .scan, row.count > 1 {
                UIColor(Theme.onAccent).setStroke()
                for (left, right) in [(50, 224), (224, 324), (324, 414), (414, 545)] { context.stroke(CGRect(x: left, y: Int(y), width: right - left, height: 30)) }
            }
        }
    }

    // MARK: Foto

    private func photo() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let size = CGSize(width: 1785, height: 2526), dark = UIColor(Theme.onAccent)
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.scaleBy(x: 3, y: 3)
            draw(0, in: context.cgContext)
            if self == .papier { crease(context.cgContext, dark) }
        }
        let turned = UIGraphicsImageRenderer(size: size, format: format).image { context in
            dark.withAlphaComponent(0.6).setFill(); context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            context.cgContext.rotate(by: self == .leer ? 0 : self == .scan ? -0.015 : 0.04)
            context.cgContext.scaleBy(x: 0.94, y: 0.94)
            sheet.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        }
        return self == .papier ? worn(turned) ?? turned : turned
    }

    /// Schatten über der rechten Hälfte und zwei Falten quer durch das Blatt.
    private func crease(_ context: CGContext, _ dark: UIColor) {
        func shade(_ alphas: [CGFloat], from start: CGPoint, to end: CGPoint) {
            let colors = alphas.map { dark.withAlphaComponent($0).cgColor } as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
            context.drawLinearGradient(gradient, start: start, end: end, options: [])
        }
        shade([0, 0.05, 0.4], from: CGPoint(x: 0, y: 0), to: CGPoint(x: Self.page.width, y: Self.page.height * 0.6))
        for y in [CGFloat(281), 561] {
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: y - 7, width: Self.page.width, height: 14))
            shade([0, 0.35, 0], from: CGPoint(x: 0, y: y - 7), to: CGPoint(x: 0, y: y + 7))
            context.restoreGState()
        }
    }

    private func worn(_ picture: UIImage) -> UIImage? {
        guard let input = CIImage(image: picture) else { return nil }
        let width = input.extent.width, height = input.extent.height
        let grain = CIFilter(name: "CIRandomGenerator")?.outputImage?.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0), "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0.08),
        ])
        var output = input.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": CIVector(x: width * 0.04, y: height * 0.98), "inputTopRight": CIVector(x: width * 0.97, y: height),
            "inputBottomLeft": CIVector(x: 0, y: height * 0.02), "inputBottomRight": CIVector(x: width, y: 0),
        ])
        output = output.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.2])
        if let grain { output = grain.cropped(to: input.extent).composited(over: output) }
        return CIContext().createCGImage(output, from: input.extent).map { UIImage(cgImage: $0) }
    }
}
#endif
