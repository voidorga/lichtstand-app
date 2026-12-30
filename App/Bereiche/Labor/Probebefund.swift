#if DEBUG
import CoreImage
import LichtstandKit
import LichtstandUI
import UIKit

/// Zeichnet die erfundenen Befunde für die Bedientests, erst beim Test. Was darin steht, kennt `ReportSample` und prüft auch der Rechenkern.
typealias Probebefund = ReportSample

extension ReportSample {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)

    func document() throws -> NeuesDokument {
        guard self == .linien || self == .eingang else {
            guard let data = (isScreen ? screenshot() : photo()).jpegData(compressionQuality: isScreen ? 0.9 : 0.6) else { throw DokumentFehler.unreadable }
            return try Dokumentleser.photos([data], title: "Probebefund")
        }
        let pdf = UIGraphicsPDFRenderer(bounds: Self.page).pdfData { context in
            for number in 0..<pages { context.beginPage(); draw(number, in: context.cgContext) }
        }
        return NeuesDokument(pdf: pdf, pages: pages, title: "Probebefund", checksum: "probebefund")
    }

    private func draw(_ number: Int, in context: CGContext) {
        UIColor(Theme.text).setFill(); context.fill(Self.page)
        func write(_ text: String, x: CGFloat, y: CGFloat, isBold: Bool = false) {
            (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 12, weight: isBold ? .semibold : .regular), .foregroundColor: UIColor(Theme.onAccent)])
        }
        for (index, line) in lines.enumerated() { write(line, x: 50, y: 50 + CGFloat(index) * 22) }
        for (index, row) in rows(number).enumerated() {
            let y: CGFloat = 170 + CGFloat(index) * 30
            for (column, cell) in row.enumerated() { write(cell, x: [56, 230, 330, self == .schief ? 440 : 420][min(column, 3)], y: y + 7, isBold: index == 0 && row.count > 1) }
            if self == .linien || self == .eingang || self == .scan || self == .widerspruch, row.count > 1 {
                UIColor(Theme.onAccent).setStroke()
                for (left, right) in [(50, 224), (224, 324), (324, 414), (414, 545)] { context.stroke(CGRect(x: left, y: Int(y), width: right - left, height: 30)) }
            }
        }
    }

    // MARK: Bildschirmfoto

    private func screenshot() -> UIImage {
        let format = UIGraphicsImageRendererFormat(), size = CGSize(width: 390, height: 844), isDark = self != .studioHell
        format.scale = 3; format.opaque = true
        let paper = UIColor(isDark ? Theme.onAccent : Theme.text), ink = UIColor(isDark ? Theme.text : Theme.onAccent)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            paper.setFill(); context.fill(CGRect(origin: .zero, size: size))
            for item in screen {
                let origin = CGPoint(x: item.x, y: item.y)
                if item.text == "▲" || item.text == "▼" {
                    let isUp = item.text == "▲", path = UIBezierPath()
                    path.move(to: CGPoint(x: origin.x, y: origin.y + (isUp ? 10 : 4))); path.addLine(to: CGPoint(x: origin.x + 11, y: origin.y + (isUp ? 10 : 4))); path.addLine(to: CGPoint(x: origin.x + 5.5, y: origin.y + (isUp ? 3 : 11)))
                    path.close(); ink.setFill(); path.fill()
                } else {
                    (item.text as NSString).draw(at: origin, withAttributes: [.font: UIFont.systemFont(ofSize: item.size, weight: item.isBold ? .bold : .regular), .foregroundColor: ink.withAlphaComponent(item.size < 9 ? 0.75 : 1)])
                }
            }
            // Rahmen der Kacheln und die Balken über den Skalen.
            for index in 0..<10 {
                let isRight = index % 2 == 1, x = isRight ? 198.0 : 15, y = 166 + Double(index / 2) * 107 + (self == .studioVersetzt && isRight ? 9 : 0)
                ink.withAlphaComponent(0.2).setStroke(); UIBezierPath(roundedRect: CGRect(x: x, y: y, width: 176, height: 100), cornerRadius: 12).stroke()
                if index != 5, index != 7, index != 9 { ink.withAlphaComponent(0.3).setFill(); UIBezierPath(roundedRect: CGRect(x: x + 12, y: y + 64, width: 152, height: 6), cornerRadius: 3).fill() }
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
