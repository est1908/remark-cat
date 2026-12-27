import SwiftUI
import AppKit

enum InkTool: String, CaseIterable { case rectangle = "Rectangle", pen = "Pencil" }

struct InkStroke {
    let tool: InkTool
    var points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        func scaled(_ p: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height)
        }
        guard let first = points.first, let last = points.last else { return Path() }
        if tool == .rectangle {
            let a = scaled(first), b = scaled(last)
            return Path(CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)))
        }
        var path = Path()
        path.move(to: scaled(first))
        for point in points.dropFirst() { path.addLine(to: scaled(point)) }
        return path
    }
}

struct ScreenshotAnnotation: View {
    let frame: CGImage
    let finished: (CGImage?) -> Void
    @State private var tool: InkTool = .rectangle
    @State private var strokes: [InkStroke] = []
    @State private var current: InkStroke?
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { space in
                let ratio = min(space.size.width / CGFloat(frame.width), space.size.height / CGFloat(frame.height))
                let size = CGSize(width: CGFloat(frame.width) * ratio, height: CGFloat(frame.height) * ratio)
                ZStack {
                    Image(decorative: frame, scale: 1).resizable()
                    Canvas { graphics, size in
                        let rect = CGRect(origin: .zero, size: size)
                        for mark in strokes + (current.map { [$0] } ?? []) {
                            graphics.stroke(mark.path(in: rect), with: .color(.black.opacity(0.7)),
                                            style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                            graphics.stroke(mark.path(in: rect), with: .color(.yellow),
                                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let point = CGPoint(x: min(1, max(0, value.location.x / max(1, size.width))),
                                                y: min(1, max(0, value.location.y / max(1, size.height))))
                            if current == nil { current = InkStroke(tool: tool, points: [point]) }
                            else { current?.points.append(point) }
                        }
                        .onEnded { _ in
                            if let current, current.points.count > 1 { strokes.append(current) }
                            current = nil
                        })
                }
                .frame(width: size.width, height: size.height)
                .position(x: space.size.width / 2, y: space.size.height / 2)
            }
            VStack(spacing: 8) {
                if failed { Text("Could not render the annotated screenshot.").foregroundStyle(.red) }
            HStack(spacing: 12) {
                Picker("Tool", selection: $tool) {
                    ForEach(InkTool.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).frame(width: 240)
                Button("Undo") { _ = strokes.popLast() }.disabled(strokes.isEmpty)
                Button("Cancel") { finished(nil) }.keyboardShortcut(.cancelAction)
                Button("Add to remark") {
                    guard let result = renderAnnotation(frame: frame, strokes: strokes) else { failed = true; return }
                    finished(result)
                }.buttonStyle(.borderedProminent).disabled(strokes.isEmpty)
            }
                .padding(10)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
                .shadow(radius: 8, y: 3)
            }
            .padding(.bottom, 22)
        }
        .background(.black)

    }

}

func renderAnnotation(frame: CGImage, strokes: [InkStroke]) -> CGImage? {
    let w = frame.width, h = frame.height
    guard let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    let rect = CGRect(x: 0, y: 0, width: w, height: h)
    cg.draw(frame, in: rect)
    cg.translateBy(x: 0, y: CGFloat(h))
    cg.scaleBy(x: 1, y: -1)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    let lineWidth = CGFloat(w) / 235
    for mark in strokes {
        let path = mark.path(in: rect).cgPath
        cg.addPath(path)
        cg.setLineWidth(lineWidth * 1.65)
        cg.setStrokeColor(CGColor(gray: 0, alpha: 0.75))
        cg.strokePath()
        cg.addPath(path)
        cg.setLineWidth(lineWidth)
        cg.setStrokeColor(CGColor(red: 1, green: 0.83, blue: 0.1, alpha: 1))
        cg.strokePath()
    }
    return cg.makeImage()
}
