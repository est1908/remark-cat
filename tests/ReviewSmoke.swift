import AppKit
import PDFKit
import AVFoundation

@main
struct ReviewSmoke {
    @MainActor static func main() async throws {
        let home = URL(fileURLWithPath: CommandLine.arguments[1])
        let folder = home.appendingPathComponent("fixture", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let review = SavedReview(folder: folder, date: Date())
        for name in ["mark-0001.png", "mark-0002.png", "mark-0003.png"] {
            let canvas = CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8,
                                   bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            canvas.setFillColor(CGColor(red: 0.7, green: 0.8, blue: 0.9, alpha: 1))
            canvas.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
            let original = canvas.makeImage()!
            let image: CGImage
            if name == "mark-0002.png" {
                let border = InkStroke(tool: .rectangle, points: [CGPoint(x: 0.25, y: 0.25), CGPoint(x: 0.75, y: 0.75)])
                let line = InkStroke(tool: .pen, points: [CGPoint(x: 0.3, y: 0.5), CGPoint(x: 0.7, y: 0.5)])
                image = renderAnnotation(frame: original, strokes: [border, line])!
                let painted = NSBitmapImageRep(cgImage: image).colorAt(x: 320, y: 180)!.usingColorSpace(.deviceRGB)!
                precondition(painted.redComponent > 0.9 && painted.blueComponent < 0.2)
            } else { image = original }
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                .write(to: folder.appendingPathComponent(name))
        }
        let recorded = AVMutableComposition()
        let track = recorded.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        var windows: [(Double, Double)] = []
        var at = CMTime.zero
        for name in ["inside-one", "outside", "inside-two"] {
            let asset = AVURLAsset(url: home.appendingPathComponent(name + ".aiff"))
            let duration = try await asset.load(.duration)
            let input = try await asset.loadTracks(withMediaType: .audio).first!
            try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: input, at: at)
            windows.append((at.seconds, (at + duration).seconds))
            at = at + duration
        }
        let staged = home.appendingPathComponent("mix.m4a")
        try await AVAssetExportSession(asset: recorded, presetName: AVAssetExportPresetAppleM4A)!.export(to: staged, as: .m4a)
        try FileManager.default.moveItem(at: staged, to: review.video)
        let segments = [
            ReviewSegment(start: windows[0].0, end: windows[0].1,
                          shots: [ReviewShot(at: windows[0].0, file: "mark-0001.png"),
                                  ReviewShot(at: windows[0].1, file: "mark-0002.png")]),
            ReviewSegment(start: windows[2].0, end: windows[2].1,
                          shots: [ReviewShot(at: windows[2].0, file: "mark-0003.png")]),
        ]
        try writeSegments(segments, in: folder)
        let result = try await transcribeSegments(segments, in: folder)
        precondition(result.count == 2)
        precondition(result[0].text.lowercased().contains("blue train"), result[0].text)
        precondition(result[1].text.lowercased().contains("green frog"), result[1].text)
        precondition(result.allSatisfy { !$0.text.lowercased().contains("banana") })
        var draft = try ReviewDraft.load(review)
        precondition(draft.actions.count == 2)
        draft.actions[0].notes = "Исправить меню."
        var legacy = draft
        legacy.actions[1].included = false
        try legacy.save(review)
        let migrated = try ReviewDraft.load(review)
        precondition(migrated.actions.map(\.id) == [draft.actions[0].id])
        draft.actions.remove(at: 1)
        try draft.save(review)
        let reloaded = try ReviewDraft.load(review)
        precondition(reloaded == draft)
        let pages = try reviewedPages(draft, for: review)
        precondition(pages.count == 1 && pages[0].extras.count == 1)
        try await exportPackage(draft, pages: pages, to: home.appendingPathComponent("test.zip"))
        try writeReviewedPDF(pages, date: review.date, to: home.appendingPathComponent("test.pdf"))

        let emptyFolder = home.appendingPathComponent("no-segments")
        try FileManager.default.createDirectory(at: emptyFolder, withIntermediateDirectories: true)
        try writeSegments([], in: emptyFolder)
        var empty = try ReviewDraft.load(SavedReview(folder: emptyFolder, date: Date()))
        precondition(empty.actions.isEmpty)
        empty.actions = draft.actions
        precondition(empty.actions.count == 1)
        var edited = draft
        edited.actions[0].removeScreenshot("mark-0001.png")
        precondition(edited.actions[0].screenshotFiles == ["mark-0002.png"])
        let oneShot = try reviewedPages(edited, for: review)
        precondition(oneShot[0].image != nil && oneShot[0].extras.isEmpty)
        edited.actions[0].removeScreenshot("mark-0002.png")
        try edited.save(review)
        let noShot = try reviewedPages(ReviewDraft.load(review), for: review)
        precondition(noShot.count == 1 && noShot[0].image == nil && noShot[0].extras.isEmpty)
        try await exportPackage(edited, pages: noShot, to: home.appendingPathComponent("text-only.zip"))
        precondition(FileManager.default.fileExists(atPath: folder.appendingPathComponent("mark-0002.png").path))
        precondition(FileManager.default.fileExists(atPath: review.video.path))
        let firstPDF = try localReviewPDF(for: review)
        precondition(firstPDF?.lastPathComponent == "review.pdf")
        guard let firstPDF else { fatalError("Missing local PDF") }
        let firstBytes = try Data(contentsOf: firstPDF)
        let reused = try localReviewPDF(for: review)
        let reusedBytes = try Data(contentsOf: firstPDF)
        precondition(reused == firstPDF && reusedBytes == firstBytes)
        edited.actions[0].notes = "Updated note after export."
        try edited.save(review)
        let refreshed = try localReviewPDF(for: review)
        precondition(refreshed == firstPDF)
        precondition(PDFDocument(url: firstPDF)?.string?.contains("Updated note after export.") == true)
        edited.actions.removeAll()
        try edited.save(review)
        let removed = try localReviewPDF(for: review)
        precondition(removed == nil && !FileManager.default.fileExists(atPath: firstPDF.path))
        print("Stable local PDF, refresh, and empty-review handling verified.")
        print("Marked intervals, editable remarks, legacy exclusions, and screenshot deletion verified.")
    }
}
