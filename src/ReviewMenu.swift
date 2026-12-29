import AppKit
import Combine
import SwiftUI

private final class AnnotationOverlay: NSWindow {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class ReviewMenu: NSObject, NSApplicationDelegate {
    let review = Review()
    private var item: NSStatusItem?
    private var stateSubscription: AnyCancellable?
    private var timer: Timer?
    private var phase: Int?
    private var mainWindow: NSPanel?
    private var recentWindow: NSPanel?
    private var annotationWindow: NSWindow?
    private var agentMessageWindow: NSWindow?
    private var agentToastTask: Task<Void, Never>?
    private var settingsWindow: NSWindow?
    private var editorWindows: [URL: NSWindow] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let application = NSMenuItem()
        menu.addItem(application)
        let commands = NSMenu()
        commands.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        commands.addItem(withTitle: "Quit RemarkCat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        application.submenu = commands
        NSApp.mainMenu = menu
        install()
        showMainWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        review.state == "Ready" ? .terminateNow : .terminateCancel
    }

    private func showMainWindow() {
        if let mainWindow {
            mainWindow.orderFrontRegardless()
            return
        }
        let controller = NSHostingController(rootView: Controls(
            review: review,
            showRecent: { [weak self] in self?.toggleRecent() },
            hide: { [weak self] in self?.hideControls() },
            annotate: { [weak self] in self?.openAnnotation() }
        ))
        let window = NSPanel(contentViewController: controller)
        window.title = "RemarkCat"
        window.styleMask = [.borderless, .nonactivatingPanel]
        window.setContentSize(Controls.size)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let bounds = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(x: bounds.midX - Controls.size.width / 2, y: bounds.maxY - 14))
        }
        mainWindow = window
        window.orderFrontRegardless()
    }

    private func hideControls() {
        recentWindow?.orderOut(nil)
        mainWindow?.orderOut(nil)
    }

    private func toggleRecent() {
        if let window = recentWindow, window.isVisible {
            window.orderOut(nil)
            return
        }
        guard let mainWindow else { return }
        let window: NSPanel
        if let previous = recentWindow {
            window = previous
        } else {
            let view = RecentReviewsPanel(review: review, open: { [weak self] in self?.openReview($0) },
                                          sendAgentMessage: { [weak self] in self?.showAgentMessage($0) },
                                          clear: { [weak self] in self?.clearReviews() },
                                          close: { [weak self] in self?.recentWindow?.orderOut(nil) })
            window = NSPanel(contentViewController: NSHostingController(rootView: view))
            window.title = "Recent reviews"
            window.styleMask = [.borderless, .nonactivatingPanel]
            window.setContentSize(RecentReviewsPanel.size)
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            recentWindow = window
        }
        let toolbar = mainWindow.frame
        let bounds = mainWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? toolbar
        let x = max(bounds.minX + 8, min(bounds.maxX - window.frame.width - 8, toolbar.maxX - window.frame.width))
        let y = max(bounds.minY + 8, min(bounds.maxY - window.frame.height - 8, toolbar.minY - window.frame.height - 8))
        window.setFrameOrigin(NSPoint(x: x, y: y))
        window.orderFrontRegardless()
    }

    private func clearReviews() {
        guard review.state == "Ready" else { return }
        let entries = SavedReview.recent()
        guard !entries.isEmpty else { return }
        let amount = reviewMB(entries.reduce(Int64(0)) { $0 + $1.bytes })
        let alert = NSAlert()
        alert.messageText = "Move all \(entries.count) reviews to Trash?"
        alert.informativeText = "\(amount) of local reviews, including their recordings and edits. Copies you exported elsewhere are not affected. You can restore reviews from Trash."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Move to Trash")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn, review.state == "Ready" else { return }
        var moved = 0
        for entry in entries {
            do {
                try FileManager.default.trashItem(at: entry.folder, resultingItemURL: nil)
                editorWindows.removeValue(forKey: entry.id)?.orderOut(nil)
                moved += 1
            } catch { continue }
        }
        review.detail = moved == entries.count
            ? "Moved \(moved) reviews to Trash."
            : "Moved \(moved) of \(entries.count) reviews. The rest were not deleted."
    }

    private func openAnnotation() {
        if let annotationWindow, annotationWindow.isVisible {
            annotationWindow.makeKeyAndOrderFront(nil)
            return
        }
        guard let frame = review.annotationFrame() else { return }
        let screen = NSScreen.screens.first {
            guard let id = review.captureDisplayID else { return false }
            return ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        } ?? mainWindow?.screen ?? NSScreen.main
        guard let screen else { return }
        let view = ScreenshotAnnotation(frame: frame.image) { [weak self] result in
            guard let self else { return }
            if let result { self.review.saveAnnotation(result, at: frame.at, remark: frame.remark) }
            self.annotationWindow?.orderOut(nil)
            self.annotationWindow = nil
        }
        let window = AnnotationOverlay(contentRect: screen.frame, styleMask: [.borderless],
                                       backing: .buffered, defer: false, screen: screen)
        window.title = "Annotate screenshot"
        window.contentViewController = NSHostingController(rootView: view)
        window.setFrame(screen.frame, display: true)
        window.level = .screenSaver
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.backgroundColor = .black
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        annotationWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func openReview(_ entry: SavedReview) {
        recentWindow?.orderOut(nil)
        if let existing = editorWindows[entry.id] {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        do {
            let draft = try ReviewDraft.load(entry)
            let window = NSWindow(contentViewController: NSHostingController(rootView: ReviewEditor(review: entry, draft: draft)))
            window.title = "Product Review · " + entry.displayName
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.center()
            editorWindows[entry.id] = window
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            settingsWindow = messageWindow(title: "Remark Cat Settings", content: AgentMessageSettings())
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func showAgentMessage(_ entry: SavedReview) {
        do {
            guard let pdf = try localReviewPDF(for: entry) else {
                let alert = NSAlert()
                alert.messageText = "This review has no remarks to export."
                alert.runModal()
                return
            }
            agentMessageWindow?.close()
            let composer = AgentMessageComposer(reviewName: entry.displayName, pdf: pdf) { [weak self] in
                self?.agentMessageWindow?.close()
            } didSend: { [weak self] in
                self?.agentMessageDidSend()
            }
            let window = messageWindow(title: "Send Agent Message", content: composer)
            agentMessageWindow = window
            recentWindow?.orderOut(nil)
            window.level = .floating
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func agentMessageDidSend() {
        agentMessageWindow?.close()
        agentMessageWindow = nil
        if recentWindow?.isVisible != true { toggleRecent() }
        agentToastTask?.cancel()
        review.showsAgentSentToast = true
        agentToastTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.review.showsAgentSentToast = false
        }
    }

    private func messageWindow<Content: View>(title: String, content: Content) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "ProductReviewer.Cat"
        item.isVisible = true
        self.item = item
        if let button = item.button {
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(toggle)
        }
        stateSubscription = review.$state.removeDuplicates().sink { [weak self] state in
            self?.update(recording: state == "Recording")
            if state != "Recording" {
                self?.annotationWindow?.orderOut(nil)
                self?.annotationWindow = nil
            }
        }
        let folder = Bundle.main.bundleURL.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".inspect-menu").path) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let item = self?.item, let button = item.button else { return }
                let screens = NSScreen.screens.map { NSStringFromRect($0.frame) }.joined(separator: ", ")
                let window = button.window
                let frame = window.map { NSStringFromRect($0.frame) } ?? "none"
                let details = "itemVisible=\(item.isVisible) windowVisible=\(window?.isVisible ?? false) frame=\(frame) screens=\(screens) button=\(NSStringFromRect(button.bounds))"
                try? details.write(to: folder.appendingPathComponent("menu.txt"), atomically: true, encoding: .utf8)
                if let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds) {
                    button.cacheDisplay(in: button.bounds, to: bitmap)
                    try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("cat-button.png"))
                }
            }
        }

    }

    @objc private func toggle() {
        if let mainWindow, mainWindow.isVisible {
            hideControls()
        } else {
            showMainWindow()
        }
    }

    private func update(recording: Bool) {
        timer?.invalidate()
        timer = nil
        phase = recording ? 0 : nil
        draw()
        if recording {
            let animation = Timer(timeInterval: 0.20, target: self, selector: #selector(advance), userInfo: nil, repeats: true)
            RunLoop.main.add(animation, forMode: .common)
            timer = animation
        }
    }

    @objc private func advance() {
        guard let phase else { return }
        self.phase = (phase + 1) % 4
        draw()
    }

    private func draw() {
        guard let button = item?.button else { return }
        let recording = phase != nil
        button.imagePosition = recording ? .imageLeading : .imageOnly
        button.image = Self.catImage(phase: phase)
        button.attributedTitle = NSAttributedString(string: recording ? " REC" : "",
            attributes: [.font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
                         .foregroundColor: NSColor.systemRed])
        let label = recording ? "RemarkCat: recording" : "RemarkCat: not recording"
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    static func catImage(phase: Int?) -> NSImage {
        let icon = NSImage(size: NSSize(width: 26, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let lift: CGFloat = phase == 1 || phase == 3 ? 0.6 : 0
            let body = NSBezierPath(ovalIn: NSRect(x: 5, y: 7 - lift, width: 15, height: 7))
            body.fill()
            let tail = NSBezierPath()
            tail.move(to: NSPoint(x: 7, y: 10 - lift))
            tail.curve(to: NSPoint(x: 2, y: 5 - lift), controlPoint1: NSPoint(x: 2, y: 10 - lift),
                       controlPoint2: NSPoint(x: 1, y: 7 - lift))
            tail.lineWidth = 1.55
            tail.lineCapStyle = .round
            tail.stroke()
            let head = NSBezierPath()
            for (index, point) in [
                NSPoint(x: 14, y: 5), NSPoint(x: 14, y: 2), NSPoint(x: 18, y: 4),
                NSPoint(x: 21, y: 4), NSPoint(x: 23, y: 2), NSPoint(x: 23, y: 6),
                NSPoint(x: 24, y: 8), NSPoint(x: 23, y: 11), NSPoint(x: 18, y: 12),
                NSPoint(x: 15, y: 10)
            ].enumerated() {
                let p = NSPoint(x: point.x, y: point.y - lift)
                if index == 0 { head.move(to: p) } else { head.line(to: p) }
            }
            head.close()
            head.fill()
            let legs: [[CGFloat]] = [[-2, 1, -1, 2], [0, 0, 1, -1], [2, -1, 1, -2], [0, 1, -1, 0]]
            for (i, x) in [CGFloat(8), 11, 16, 19].enumerated() {
                let paw = NSBezierPath()
                paw.move(to: NSPoint(x: x, y: 12 - lift))
                paw.line(to: NSPoint(x: x + (phase.map { legs[$0][i] } ?? 0), y: 16 - (phase == i ? 1.7 : 0)))
                paw.lineWidth = 1.45
                paw.lineCapStyle = .round
                paw.stroke()
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            NSBezierPath(ovalIn: NSRect(x: 20.5, y: 6.5 - lift, width: 1.15, height: 1.15)).fill()
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        icon.isTemplate = true
        return icon
    }
}
