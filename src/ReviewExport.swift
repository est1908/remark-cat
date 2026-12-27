import AppKit
import AVFoundation
import CoreText
import ImageIO

let reviewsRoot: URL = {
    let movies = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies", isDirectory: true)
    let legacy = movies.appendingPathComponent("Product Reviewer", isDirectory: true)
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: legacy.path, isDirectory: &isDirectory), isDirectory.boolValue {
        return legacy
    }
    return movies.appendingPathComponent("RemarkCat", isDirectory: true)
}()

struct SavedReview: Identifiable {
    let folder: URL
    let date: Date
    var id: URL { folder }
    var video: URL { folder.appendingPathComponent("review.mp4") }
    var title: String { date.formatted(.dateTime.day().month(.abbreviated).hour().minute().second()) }
    var displayName: String {
        if let data = try? Data(contentsOf: folder.appendingPathComponent("draft.json")),
           let draft = try? JSONDecoder().decode(ReviewDraft.self, from: data),
           let name = draft.name.map(cleanReviewTitle), !name.isEmpty { return name }
        if let name = try? String(contentsOf: folder.appendingPathComponent("title.txt"), encoding: .utf8),
           !name.isEmpty { return name }
        return title
    }
    var bytes: Int64 {
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey]
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys))
        var total: Int64 = 0
        while let path = files?.nextObject() as? URL {
            if let info = try? path.resourceValues(forKeys: keys), info.isRegularFile == true, info.isSymbolicLink != true {
                total += Int64(info.fileSize ?? 0)
            }
        }
        return total
    }
    var label: String { "\(displayName) · \(reviewMB(bytes))" }


    static func recent(in root: URL = reviewsRoot, excluding pending: URL? = nil) -> [SavedReview] {
        let candidates = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: .skipsHiddenFiles
        )) ?? []
        return candidates.compactMap { url -> SavedReview? in
            guard url != pending,
                  let properties = try? url.resourceValues(forKeys: [.creationDateKey, .isDirectoryKey, .isSymbolicLinkKey]),
                  properties.isDirectory == true, properties.isSymbolicLink != true,
                  let date = properties.creationDate else { return nil }
            let review = SavedReview(folder: url, date: date)
            guard let file = try? review.video.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  file.isRegularFile == true, (file.fileSize ?? 0) > 0 else { return nil }
            return review
        }.sorted { $0.date > $1.date }
    }
}

func reviewMB(_ bytes: Int64) -> String {
    let megabytes = Double(bytes) / 1_000_000
    return megabytes.formatted(.number.precision(.fractionLength(1))) + " MB"
}

struct ReviewFrame {
    let time: String
    let kind: String
    let filename: String

    static func from(_ index: String, in folder: URL) -> [Self] {
        index.split(whereSeparator: \.isNewline).compactMap { line in
            guard line.hasPrefix("- "), line.hasSuffix(")") else { return nil }
            let parts = line.dropFirst(2).dropLast().components(separatedBy: " · ")
            guard parts.count == 3, parts[2].hasPrefix("[Screenshot]("),
                  timeSeconds(parts[0]) != nil, ["Fix", "Keep", "Question"].contains(parts[1]) else { return nil }
            let filename = String(parts[2].dropFirst("[Screenshot](".count))
            guard isMarkImage(filename) else { return nil }
            return Self(time: parts[0], kind: parts[1], filename: filename)
        }
    }
}

func isMarkImage(_ name: String) -> Bool {
    name.range(of: #"^mark-[0-9]+\.png$"#, options: .regularExpression) != nil
}

func timeSeconds(_ timestamp: String) -> Double? {
    let values = timestamp.replacingOccurrences(of: ",", with: ".").split(separator: ":").compactMap { Double($0) }
    guard values.count == 3, values.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
    return values[0] * 3600 + values[1] * 60 + values[2]
}

func spokenContext(_ srt: String, near time: String) -> String? {
    guard let at = timeSeconds(time) else { return nil }
    let matches: [(Double, String)] = srt.replacingOccurrences(of: "\r\n", with: "\n")
        .components(separatedBy: "\n\n").compactMap { block in
            let lines = block.components(separatedBy: "\n")
            guard let row = lines.firstIndex(where: { $0.contains(" --> ") }) else { return nil }
            let span = lines[row].components(separatedBy: " --> ")
            guard span.count == 2, let from = timeSeconds(span[0]), let end = timeSeconds(span[1]) else { return nil }
            let distance = max(0, from - at, at - end)
            let text = lines.dropFirst(row + 1).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty || distance > 6 ? nil : (distance, text)
        }
    return matches.min { $0.0 < $1.0 }?.1
}

@MainActor
func writeReviewedPDF(_ pages: [ReviewedPage], date: Date, to destination: URL) throws {
    let bytes = NSMutableData()
    var sheet = CGRect(x: 0, y: 0, width: 792, height: 612)
    guard let sink = CGDataConsumer(data: bytes as CFMutableData),
          let pdf = CGContext(consumer: sink, mediaBox: &sheet,
              [kCGPDFContextTitle: "Product review"] as CFDictionary) else {
        throw ReviewIssue.message("Could not start the PDF export.")
    }
    let tint = CGColor(red: 0.08, green: 0.35, blue: 0.37, alpha: 1)
    let ink = CGColor(red: 0.09, green: 0.13, blue: 0.16, alpha: 1)
    func draw(_ string: String, in rect: CGRect, size: CGFloat, bold: Bool = false, color: CGColor) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let text = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ])
        let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(text), CFRangeMake(0, 0),
                                               CGPath(rect: rect, transform: nil), nil)
        pdf.textMatrix = .identity
        CTFrameDraw(frame, pdf)
    }
    let sheets = pages.enumerated().flatMap { actionIndex, page in
        let images = [page.image] + page.extras.map(Optional.some)
        return images.enumerated().map { imageIndex, image in
            (actionIndex, imageIndex, images.count, page.action, image)
        }
    }
    for (offset, sheetData) in sheets.enumerated() {
        let (actionIndex, imageIndex, totalImages, action, image) = sheetData
        pdf.beginPDFPage(nil)
        pdf.setFillColor(CGColor(gray: 1, alpha: 1))
        pdf.fill(sheet)
        draw("PRODUCT REVIEW  /  \(date.formatted(date: .abbreviated, time: .shortened))",
             in: CGRect(x: 40, y: 554, width: 712, height: 20), size: 11, bold: true, color: tint)
        draw("Remark \(actionIndex + 1)", in: CGRect(x: 40, y: 515, width: 712, height: 39),
             size: 24, bold: true, color: ink)
        let target = CGRect(x: 40, y: 116, width: 712, height: 383)
        pdf.setFillColor(CGColor(gray: 0.96, alpha: 1))
        pdf.fill(target)
        if let image {
            let fitted = AVMakeRect(aspectRatio: CGSize(width: image.width, height: image.height), insideRect: target)
            pdf.draw(image, in: fitted)
        } else {
            draw("No screenshot in this remark.", in: CGRect(x: 55, y: 452, width: 680, height: 25),
                 size: 13, color: ink)
        }
        let notes = action.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            let excerpt = notes.count > 380 ? String(notes.prefix(377)) + "…" : notes
            draw(excerpt, in: CGRect(x: 40, y: 46, width: 712, height: 58), size: 12, color: ink)
        }
        let footer = "\(offset + 1) / \(sheets.count)" + (image == nil ? "" : "  ·  screenshot \(imageIndex + 1)/\(totalImages)")
        draw(footer, in: CGRect(x: 40, y: 21, width: 712, height: 16),
             size: 10, color: tint)
        pdf.endPDFPage()
    }
    pdf.closePDF()
    try (bytes as Data).write(to: destination, options: .atomic)
}
