import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let rgb = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                    bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

let tile = CGPath(roundedRect: CGRect(x: 59, y: 59, width: 906, height: 906),
                  cornerWidth: 208, cornerHeight: 208, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 32, color: color(0.02, 0.13, 0.15, 0.32))
ctx.addPath(tile)
ctx.setFillColor(color(0.04, 0.24, 0.28))
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(tile)
ctx.clip()
let gradient = CGGradient(colorsSpace: rgb,
    colors: [color(0.02, 0.20, 0.25), color(0.05, 0.51, 0.51), color(0.23, 0.66, 0.56)] as CFArray,
    locations: [0, 0.64, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 230, y: 950), end: CGPoint(x: 870, y: 55), options: [])
ctx.setStrokeColor(color(0.81, 0.97, 0.90, 0.60))
ctx.setLineWidth(13)
ctx.setLineCap(.round)
for (x, y, dx, dy) in [(218.0, 704.0, 46.0, -46.0), (806, 704, -46, -46), (218, 320, 46, 46), (806, 320, -46, 46)] {
    ctx.move(to: CGPoint(x: x + dx, y: y))
    ctx.addLine(to: CGPoint(x: x, y: y))
    ctx.addLine(to: CGPoint(x: x, y: y + dy))
}
ctx.strokePath()

// The same silhouette as the menu-bar cat: upturned tail, two ears, four paws.
ctx.saveGState()
ctx.translateBy(x: 200, y: 718)
ctx.scaleBy(x: 24, y: -24)
let fur = color(1, 0.87, 0.56)
ctx.setFillColor(fur)
ctx.setStrokeColor(fur)
ctx.fillEllipse(in: CGRect(x: 5, y: 7, width: 15, height: 7))
ctx.move(to: CGPoint(x: 7, y: 10))
ctx.addCurve(to: CGPoint(x: 2, y: 5), control1: CGPoint(x: 2, y: 10), control2: CGPoint(x: 1, y: 7))
ctx.setLineWidth(1.55)
ctx.strokePath()
let head = [CGPoint(x: 14, y: 5), CGPoint(x: 14, y: 2), CGPoint(x: 18, y: 4),
            CGPoint(x: 21, y: 4), CGPoint(x: 23, y: 2), CGPoint(x: 23, y: 6),
            CGPoint(x: 24, y: 8), CGPoint(x: 23, y: 11), CGPoint(x: 18, y: 12), CGPoint(x: 15, y: 10)]
ctx.addLines(between: head)
ctx.closePath()
ctx.fillPath()
for (x, stride) in [(8.0, -1.8), (11, 1.0), (16, -1), (19, 1.8)] {
    ctx.move(to: CGPoint(x: x, y: 12))
    ctx.addLine(to: CGPoint(x: x + stride, y: 16))
}
ctx.setLineWidth(1.55)
ctx.strokePath()
ctx.setFillColor(color(0.06, 0.23, 0.27))
ctx.fillEllipse(in: CGRect(x: 20.4, y: 6.6, width: 1.14, height: 1.14))
ctx.restoreGState()
ctx.setFillColor(color(1, 0.37, 0.40))
ctx.fillEllipse(in: CGRect(x: 742, y: 741, width: 75, height: 75))
ctx.restoreGState()

let artwork = ctx.makeImage()!
for point in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = point * scale
        let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                               bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.interpolationQuality = .high
        bitmap.draw(artwork, in: CGRect(x: 0, y: 0, width: side, height: side))
        let suffix = scale == 2 ? "@2x" : ""
        let file = folder.appendingPathComponent("icon_\(point)x\(point)\(suffix).png")
        let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, bitmap.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
    }
}
