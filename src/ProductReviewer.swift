import AppKit
import AVFoundation
import CoreImage
import ScreenCaptureKit
import SwiftUI

@MainActor
final class Review: NSObject, ObservableObject, SCRecordingOutputDelegate, SCStreamDelegate, SCContentSharingPickerObserver {
    @Published var state = "Ready"
    @Published var detail = "Record the whole screen and add remarks as you go."
    @Published var folder: URL?
    @Published var showsAgentSentToast = false
    @Published private(set) var segments: [ReviewSegment] = []
    @Published private(set) var activeSegment: ReviewSegment?
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var frames: CaptureFrames?
    private let picker = SCContentSharingPicker.shared
    private var began: TimeInterval = 0
    private(set) var captureDisplayID: CGDirectDisplayID?

    var recordingTime: Duration { .seconds(elapsed) }

    func start() async {
        guard state == "Ready" else { return }
        state = "Starting"
        detail = "Checking microphone permission…"
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            clear("Allow Microphone for RemarkCat in System Settings.")
            return
        }
        if NSScreen.screens.count == 1 && CGPreflightScreenCaptureAccess(),
           let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
           content.displays.count == 1, let display = content.displays.first {
            let myPID = ProcessInfo.processInfo.processIdentifier
            let ownApp = content.applications.filter { $0.processID == myPID }
            await capture(SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: []))
            return
        }
        var options = SCContentSharingPickerConfiguration()
        options.allowedPickerModes = [.singleDisplay]
        options.allowsChangingSelectedContent = false
        if let id = Bundle.main.bundleIdentifier { options.excludedBundleIDs = [id] }
        picker.defaultConfiguration = options
        picker.add(self)
        picker.isActive = true
        detail = "Choose Entire Screen in the macOS picker."
        NSApp.activate()
        picker.present(using: .display)
    }

    private func capture(_ filter: SCContentFilter) async {
        guard state == "Starting" else { return }
        if #available(macOS 15.2, *) {
            captureDisplayID = filter.includedDisplays.first?.displayID
        }
        do {
            let path = reviewsRoot
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
            folder = path
            segments = []
            activeSegment = nil
            try writeSegments([], in: path)
            try "# Product review\n\n[Recording](review.mp4)\n".write(
                to: path.appendingPathComponent("review.md"), atomically: true, encoding: .utf8
            )

            let config = SCStreamConfiguration()
            let width = max(2, filter.contentRect.width * CGFloat(filter.pointPixelScale))
            let height = max(2, filter.contentRect.height * CGFloat(filter.pointPixelScale))
            let scale = min(1, 1920 / max(width, height))
            config.width = max(2, Int(width * scale) / 2 * 2)
            config.height = max(2, Int(height * scale) / 2 * 2)
            config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
            config.showsCursor = true
            config.captureMicrophone = true
            config.capturesAudio = false

            let settings = SCRecordingOutputConfiguration()
            settings.outputURL = path.appendingPathComponent("review.mp4")
            settings.outputFileType = .mp4
            settings.videoCodecType = .h264
            let recording = SCRecordingOutput(configuration: settings, delegate: self)
            let stream = SCStream(filter: filter, configuration: config, delegate: self)
            let frames = CaptureFrames()
            try stream.addStreamOutput(frames, type: .screen, sampleHandlerQueue: frames.queue)
            try stream.addRecordingOutput(recording)
            self.stream = stream
            output = recording
            self.frames = frames
            try await stream.startCapture()
        } catch { clear(error.localizedDescription) }
    }

    private var elapsed: Double { max(0, ProcessInfo.processInfo.systemUptime - began) }

    func beginRemark() {
        guard state == "Recording", activeSegment == nil else { return }
        let at = elapsed
        activeSegment = ReviewSegment(start: at, end: at)
        takeShot()
        detail = "Remark \(segments.count + 1) is open."
    }

    func takeShot() {
        guard state == "Recording", let folder, var current = activeSegment,
              current.shots.count < 100, let frame = frames?.image(),
              let png = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:]) else { return }
        if let previous = current.shots.last,
           let bytes = try? Data(contentsOf: folder.appendingPathComponent(previous.file)), bytes == png { return }
        let filename = String(format: "mark-%03d%03d.png", segments.count + 1, current.shots.count + 1)
        do {
            try png.write(to: folder.appendingPathComponent(filename), options: .atomic)
            current.shots.append(ReviewShot(at: elapsed, file: filename))
            activeSegment = current
        } catch { detail = "Screenshot could not be saved." }
    }

    func annotationFrame() -> (image: CGImage, at: Double, remark: Double)? {
        guard state == "Recording", let activeSegment, let image = frames?.image() else { return nil }
        return (image, elapsed, activeSegment.start)
    }

    func saveAnnotation(_ image: CGImage, at: Double, remark: Double) {
        guard state == "Recording", var current = activeSegment, current.start == remark, let folder,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            detail = "The remark is no longer open. Annotation was not added."
            return
        }
        let filename = String(format: "mark-%03d%03d.png", segments.count + 1, current.shots.count + 1)
        do {
            try png.write(to: folder.appendingPathComponent(filename), options: .atomic)
            current.shots.append(ReviewShot(at: at, file: filename))
            activeSegment = current
        } catch { detail = "Annotated screenshot could not be saved." }
    }

    func endRemark() {
        guard state == "Recording", activeSegment != nil else { return }
        let end = elapsed
        takeShot()
        guard var current = activeSegment, let folder else { return }
        current.end = max(current.start, end)
        let next = segments + [current]
        do {
            try writeSegments(next, in: folder)
            segments = next
            activeSegment = nil
            detail = "Remark \(segments.count) saved. Screen recording continues."
        } catch { detail = "Could not save remark: " + error.localizedDescription }
    }

    func stop() async {
        guard state == "Recording", let stream else { return }
        if activeSegment != nil { endRemark() }
        guard activeSegment == nil else { return }
        state = "Finishing"
        detail = "Saving the recording…"
        do { try await stream.stopCapture() }
        catch { clear(error.localizedDescription) }
    }

    private func clear(_ message: String) {
        stream = nil
        output = nil
        frames = nil
        captureDisplayID = nil
        picker.remove(self)
        picker.isActive = false
        state = "Ready"
        detail = message
    }

    private func finish() {
        guard let folder else { clear("Recording finished."); return }
        if state == "Recording", activeSegment != nil { endRemark() }
        guard !segments.isEmpty else { clear("Video saved. No remarks were recorded."); return }
        state = "Transcribing"
        detail = "Transcribing \(segments.count) marked remarks locally…"
        Task {
            do {
                segments = try await transcribeSegments(segments, in: folder)
                let title = await suggestReviewTitle(segments.map(\.text))
                if !title.isEmpty {
                    try? title.write(to: folder.appendingPathComponent("title.txt"), atomically: true, encoding: .utf8)
                }
                finishSavingReview(in: folder, message: "Video and \(segments.count) remarks saved.")
            } catch {
                finishSavingReview(in: folder, message: "Video and remarks saved. " + error.localizedDescription)
            }
        }
    }

    private func finishSavingReview(in folder: URL, message: String) {
        let date = (try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        do {
            let pdf = try localReviewPDF(for: SavedReview(folder: folder, date: date))
            clear(message + (pdf == nil ? "" : " PDF ready."))
        } catch {
            clear(message + " PDF could not be saved: " + error.localizedDescription)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        guard stream == nil else { return }
        Task { @MainActor in await self.capture(filter) }
    }
    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in if self.state == "Starting" { self.clear("No screen or window selected.") } }
    }
    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in if self.state == "Starting" { self.clear(error.localizedDescription) } }
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            guard self.state == "Starting" else { return }
            self.began = ProcessInfo.processInfo.systemUptime
            self.state = "Recording"
            self.detail = "Recording the screen and microphone."
        }
    }
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            guard self.state == "Finishing" || self.state == "Recording" else { return }
            self.finish()
        }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in self.clear("Recording failed: " + error.localizedDescription) }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            if self.state == "Recording" || self.state == "Starting" {
                self.clear("Capture stopped: " + error.localizedDescription)
            }
        }
    }
}

private final class CaptureFrames: NSObject, SCStreamOutput {
    let queue = DispatchQueue(label: "local.productreviewer.frames")
    private let lock = NSLock()
    private var latest: CVPixelBuffer?
    private let context = CIContext()
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let buffer = sampleBuffer.imageBuffer else { return }
        lock.withLock { latest = buffer }
    }
    func image() -> CGImage? {
        guard let buffer = lock.withLock({ latest }) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return context.createCGImage(image, from: image.extent)
    }
}

struct Controls: View {
    @ObservedObject var review: Review
    let showRecent: () -> Void
    let hide: () -> Void
    let annotate: () -> Void
    static let size = CGSize(width: 544, height: 52)

    var body: some View {
        let recording = review.state == "Recording"
        HStack(spacing: 9) {
            TimelineView(.animation(minimumInterval: 0.2, paused: !recording)) { clock in
                let phase = recording ? Int(clock.date.timeIntervalSinceReferenceDate * 5) % 4 : nil
                HStack(spacing: 7) {
                    Image(nsImage: ReviewMenu.catImage(phase: phase)).renderingMode(.template)
                        .resizable().aspectRatio(contentMode: .fit).frame(width: 30, height: 21)
                        .foregroundStyle(Color.teal)
                        .accessibilityHidden(true)
                    if recording {
                        Circle().fill(Color.red).frame(width: 6, height: 6).accessibilityHidden(true)
                        Text(review.recordingTime.formatted(.time(pattern: .minuteSecond)))
                            .font(.caption.weight(.semibold)).monospacedDigit()
                            .accessibilityLabel("Recording time")
                    }
                }
                .padding(.horizontal, 8).frame(height: 32)
                .background(.primary.opacity(0.06), in: Capsule())
                .contentShape(Capsule())
                .help("Drag the cat to move recording controls")
                .gesture(WindowDragGesture())
            }
            if recording {
                if let note = review.activeSegment {
                    Text("#\(review.segments.count + 1) · \(note.shots.count)")
                        .monospacedDigit().font(.caption)
                        .help("Open remark and its screenshot count")
                    Button(action: review.endRemark) { Label("End remark", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent).tint(.teal)
                    Button(action: review.takeShot) { Image(systemName: "camera") }
                        .help("Add screenshot").accessibilityLabel("Screenshot")
                    Button(action: annotate) { Image(systemName: "pencil.tip") }
                        .help("Annotate a frozen screenshot").accessibilityLabel("Annotate screenshot")
                } else {
                    Button(action: review.beginRemark) { Label("Start remark", systemImage: "plus.bubble") }
                        .buttonStyle(.borderedProminent).tint(.teal)
                    Text("\(review.segments.count) saved").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(action: { Task { await review.stop() } }) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(.borderedProminent).tint(.red)
                .accessibilityLabel("Stop recording")
            } else if review.state == "Ready" {
                Button {
                    Task { await review.start() }
                } label: {
                    Label("Start recording", systemImage: "record.circle")
                        .padding(.horizontal, 6)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                Spacer(minLength: 0)
                Button(action: showRecent) {
                    Label("Recent", systemImage: "clock.arrow.circlepath")
                }.help("Open recent reviews")
            } else {
                ProgressView().controlSize(.small)
                Text(review.detail).font(.caption).lineLimit(1)
                Spacer(minLength: 0)
            }
            Button(action: hide) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .help("Hide controls. Click the cat to show them again.")
                .accessibilityLabel("Hide recording panel")
        }
        .padding(.horizontal, 13)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.19)))
        .help(review.detail)
    }
}

struct RecentReviewsPanel: View {
    @AppStorage(RecentReviewAction.key) private var primaryAction = RecentReviewAction.sendAgentMessage
    @ObservedObject var review: Review
    @State private var pdfMessage: String?
    let open: (SavedReview) -> Void
    let sendAgentMessage: (SavedReview) -> Void
    let clear: () -> Void
    let close: () -> Void
    static let size = CGSize(width: 380, height: 320)

    var body: some View {
        let pending = review.state == "Ready" ? nil : review.folder
        let entries = SavedReview.recent(excluding: pending)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent reviews").font(.headline)
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Close recent reviews")
            }
            if entries.isEmpty {
                Text("Finished reviews will appear here.").foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(entries) { entry in
                            HStack(spacing: 6) {
                                Button { open(entry) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "doc.text").foregroundStyle(.teal)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.displayName).font(.body).lineLimit(1)
                                            if entry.displayName != entry.title {
                                                Text(entry.title).font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        Text(reviewMB(entry.bytes)).font(.callout.monospacedDigit())
                                            .foregroundStyle(.secondary).fixedSize()
                                    }
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 4)
                                    .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Menu("PDF") {
                                    if primaryAction == .sendAgentMessage {
                                        Button("Send Agent Message…") { sendAgentMessage(entry) }
                                        Button("Open PDF") { usePDF(entry, copy: false) }
                                    } else {
                                        Button("Open PDF") { usePDF(entry, copy: false) }
                                        Button("Send Agent Message…") { sendAgentMessage(entry) }
                                    }
                                    Button("Copy local PDF link") { usePDF(entry, copy: true) }
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                            }
                            Divider().opacity(0.50)
                        }
                    }.padding(.trailing, 4)
                }
                Divider()
                if let pdfMessage {
                    Text(pdfMessage).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack {
                    Text("\(entries.count) reviews · \(reviewMB(entries.reduce(0) { $0 + $1.bytes }))")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear all reviews…", role: .destructive, action: clear)
                        .disabled(review.state != "Ready")
                }
            }
        }
        .padding(15)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.20)))
        .overlay(alignment: .bottom) {
            if review.showsAgentSentToast {
                Label("Sent to agent", systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .foregroundStyle(.primary)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.teal.opacity(0.40)))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .padding(.bottom, 46)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: review.showsAgentSentToast)
    }

    private func usePDF(_ entry: SavedReview, copy: Bool) {
        do {
            guard let url = try localReviewPDF(for: entry) else {
                pdfMessage = "This review has no remarks to export."
                return
            }
            if copy {
                let clipboard = NSPasteboard.general
                clipboard.clearContents()
                clipboard.setString(url.absoluteString, forType: .string)
                pdfMessage = "Copied a local link. It opens on this Mac."
            } else {
                pdfMessage = NSWorkspace.shared.open(url) ? nil : "Could not open the PDF."
            }
        } catch {
            pdfMessage = error.localizedDescription
        }
    }

}

@main
struct ProductReviewer {
    @MainActor static func main() {
        let application = NSApplication.shared
        let controller = ReviewMenu()
        application.delegate = controller
        application.setActivationPolicy(.regular)
        withExtendedLifetime(controller) { application.run() }
    }
}
