import Accelerate
import LichtstandUI
import SwiftUI

/// Malt ein Stück des Motivs in ein Bild, auch neben dem Hauptthread. Ohne Grafikeinheit: Die braucht beim Rollen die Seite selbst.
struct PatternBrush {
    let canvas: CGContext, width: CGFloat
    /// Wo das Stück im Block beginnt.
    let top: CGFloat
    /// Deckkraft des ganzen Stücks.
    let strength: Double, tint: CGColor
    let page = Self.fixed(Theme.page), text = Self.fixed(Theme.text)

    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static func fixed(_ color: Color) -> CGColor { color.resolve(in: EnvironmentValues()).cgColor }

    /// Leeres Bild mit dem Ursprung oben links, gemessen in Punkten.
    static func canvas(width: CGFloat, height: CGFloat, scale: CGFloat) -> CGContext? {
        guard let context = CGContext(data: nil, width: Int((width * scale).rounded(.up)), height: Int((height * scale).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(context.height)); context.scaleBy(x: scale, y: -scale)
        return context
    }

    func dot(at place: CGPoint, radius: Double, light: Double) {
        canvas.setFillColor(text.copy(alpha: light * strength) ?? text)
        canvas.fillEllipse(in: CGRect(x: place.x - radius, y: top + place.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Fläche mit Farbverlauf und weichem Rand.
    func fill(_ points: [CGPoint], shade: PagePattern.Shade) {
        // Je weicher, desto gröber darf gerechnet werden. Rundum bleibt Platz für den Rand.
        let height = PatternBlock.height, detail: CGFloat = shade.blur < 2 ? 2 : 1, rim = (shade.blur * 3).rounded(.up) + 1
        guard let layer = Self.canvas(width: width + 2 * rim, height: height + 2 * rim, scale: detail) else { return }
        layer.translateBy(x: rim, y: rim + top)
        layer.addLines(between: points); layer.closePath(); layer.clip()
        func tone(_ color: CGColor, _ light: Double) -> CGColor { color.copy(alpha: color.alpha * light) ?? color }
        let colors = shade.dark > 0 ? [tone(shade.color, shade.from), tone(page, shade.dark), tone(page, 0)] : [tone(shade.color, shade.from), tone(shade.color, 0)]
        guard let gradient = CGGradient(colorsSpace: Self.space, colors: colors as CFArray, locations: shade.dark > 0 ? [0, 0.55, 1] : [0, 1]) else { return }
        layer.drawLinearGradient(gradient, start: CGPoint(x: 0, y: shade.start), end: CGPoint(x: 0, y: shade.end), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        Self.soften(layer, radius: shade.blur * detail)
        guard let image = layer.makeImage() else { return }
        canvas.saveGState(); defer { canvas.restoreGState() }
        canvas.setAlpha(strength); canvas.interpolationQuality = .high
        // `draw` stellt Bilder sonst auf den Kopf.
        canvas.translateBy(x: -rim, y: height + rim); canvas.scaleBy(x: 1, y: -1)
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width) / detail, height: CGFloat(image.height) / detail))
    }

    /// Gaußscher Weichzeichner, erst waagerecht, dann senkrecht.
    private static func soften(_ layer: CGContext, radius: Double) {
        guard radius > 0, let data = layer.data else { return }
        let reach = Int((radius * 3).rounded(.up))
        let kernel = (-reach...reach).map { Int16((exp(-Double($0 * $0) / (2 * radius * radius)) * 4096).rounded()) }, sum = kernel.reduce(Int32(0)) { $0 + Int32($1) }
        let rows = vImagePixelCount(layer.height), columns = vImagePixelCount(layer.width), count = UInt32(kernel.count)
        guard let between = malloc(layer.bytesPerRow * layer.height) else { return }
        defer { free(between) }
        var source = vImage_Buffer(data: data, height: rows, width: columns, rowBytes: layer.bytesPerRow), middle = vImage_Buffer(data: between, height: rows, width: columns, rowBytes: layer.bytesPerRow)
        guard vImageConvolve_ARGB8888(&source, &middle, nil, 0, 0, kernel, 1, count, sum, nil, vImage_Flags(kvImageEdgeExtend)) == kvImageNoError else { return }
        vImageConvolve_ARGB8888(&middle, &source, nil, 0, 0, kernel, count, 1, sum, nil, vImage_Flags(kvImageEdgeExtend))
    }
}
