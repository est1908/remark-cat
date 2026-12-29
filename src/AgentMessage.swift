import AppKit
import SwiftUI

enum RecentReviewAction: String {
    static let key = "recentReviews.primaryAction"
    case sendAgentMessage, openPDF

    var title: String {
        switch self {
        case .sendAgentMessage: "Send Agent Message"
        case .openPDF: "Open PDF"
        }
    }
}

enum AgentMessageDefaults {
    static let senderKey = "agentMessage.sender"
    static let recipientKey = "agentMessage.recipient"
    static let projectKey = "agentMessage.project"
    static let promptKey = "agentMessage.prompt"
    static let project = "Broccoli"
    static let prompt = """
    Please address the attached product feedback in {project}. Create an issue in English, attach the review PDF with screenshots, and verify the attachment. Leave the issue in the backlog unless I explicitly ask you to start it in Herdr. Please reply in our ChatGPT chat.
    """

    static func body(template: String, project: String) -> String {
        template.replacingOccurrences(of: "{project}", with: project)
    }
}

struct AgentMessageSettings: View {
    @AppStorage(RecentReviewAction.key) private var primaryAction = RecentReviewAction.sendAgentMessage
    @AppStorage(AgentMessageDefaults.senderKey) private var sender = ""
    @AppStorage(AgentMessageDefaults.recipientKey) private var recipient = ""
    @AppStorage(AgentMessageDefaults.projectKey) private var project = AgentMessageDefaults.project
    @AppStorage(AgentMessageDefaults.promptKey) private var prompt = AgentMessageDefaults.prompt

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Recent Reviews default action", selection: $primaryAction) {
                Text(RecentReviewAction.sendAgentMessage.title).tag(RecentReviewAction.sendAgentMessage)
                Text(RecentReviewAction.openPDF.title).tag(RecentReviewAction.openPDF)
            }
            Divider()
            Text("Agent message defaults").font(.headline)
            TextField("From email (Apple Mail)", text: $sender)
            TextField("To email", text: $recipient)
            TextField("Project", text: $project)
            Text("Message template").font(.caption)
            TextEditor(text: $prompt).font(.body).frame(height: 110)
                .border(.quaternary)
            Text("Use {project} to insert the project name. Changes are saved on this Mac.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 470)
    }
}

struct AgentMessageComposer: View {
    let reviewName: String
    let pdf: URL
    let close: () -> Void
    @AppStorage(AgentMessageDefaults.senderKey) private var sender = ""
    @State private var recipient: String
    @State private var project: String
    @State private var prompt: String
    @State private var error: String?
    @State private var isSending = false
    @State private var queued = false

    init(reviewName: String, pdf: URL, defaults: UserDefaults = .standard, close: @escaping () -> Void) {
        self.reviewName = reviewName
        self.pdf = pdf
        self.close = close
        _recipient = State(initialValue: defaults.string(forKey: AgentMessageDefaults.recipientKey) ?? "")
        _project = State(initialValue: defaults.string(forKey: AgentMessageDefaults.projectKey) ?? AgentMessageDefaults.project)
        _prompt = State(initialValue: defaults.string(forKey: AgentMessageDefaults.promptKey) ?? AgentMessageDefaults.prompt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("From", value: fromAddress.isEmpty ? "Set a From address in RemarkCat Settings." : fromAddress)
            TextField("To", text: $recipient)
            TextField("Project", text: $project)
            Text("Message").font(.caption)
            TextEditor(text: $prompt).font(.body).frame(height: 125)
                .border(.quaternary)
            Text("Use {project} to insert the project above.").font(.caption).foregroundStyle(.secondary)
            Label(pdf.lastPathComponent, systemImage: "doc.text").font(.callout)
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Text(queued ? "Submitted to Mail for delivery." : "Sends this PDF from the address above.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if queued {
                    Button("Done", action: close).keyboardShortcut(.defaultAction)
                } else {
                    Button("Cancel", action: close).keyboardShortcut(.cancelAction).disabled(isSending)
                    Button(isSending ? "Sending…" : "Send", action: send).keyboardShortcut(.defaultAction)
                        .disabled(isSending || !validAddress(address) || !validAddress(fromAddress) || projectName.isEmpty || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(20)
        .frame(width: 510)
    }

    private var address: String { recipient.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var projectName: String { project.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var fromAddress: String { sender.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func validAddress(_ value: String) -> Bool {
        value.range(of: #"^[^@\s<>,;]+@[^@\s<>,;]+$"#, options: .regularExpression) != nil
    }

    private func send() {
        guard !isSending, !queued else { return }
        guard FileManager.default.isReadableFile(atPath: pdf.path) else {
            error = "The PDF is no longer available. Reopen this review and try again."
            return
        }
        error = nil
        isSending = true
        let args = [fromAddress, address, "\(projectName): \(reviewName)",
                    AgentMessageDefaults.body(template: prompt, project: projectName), pdf.path]
        Task { @MainActor in
            await Task.yield()
            defer { isSending = false }
            guard let url = Bundle.main.url(forResource: "SendAgentMail", withExtension: "scpt"),
                  let script = NSAppleScript(contentsOf: url, error: nil) else {
                error = "The Mail integration is missing from this build."
                return
            }
            // Pass text and paths as Apple event data rather than as executable source.
            let event = NSAppleEventDescriptor(eventClass: 0x61736372, eventID: 0x70736272,
                                               targetDescriptor: nil, returnID: -1, transactionID: 0)
            event.setParam(NSAppleEventDescriptor(string: "sendagentmail"), forKeyword: 0x736e616d)
            let parameters = NSAppleEventDescriptor.list()
            for (index, value) in args.enumerated() {
                parameters.insert(NSAppleEventDescriptor(string: value), at: index + 1)
            }
            event.setParam(parameters, forKeyword: 0x2d2d2d2d)
            var failure: NSDictionary?
            let result = script.executeAppleEvent(event, error: &failure)
            switch failure?[NSAppleScript.errorNumber] as? Int {
            case -1743:
                error = "Allow Remark Cat to control Mail in System Settings → Privacy & Security → Automation."
            case 2401:
                error = "Add the From address to Apple Mail or choose an enabled account in RemarkCat Settings."
            default:
                if failure == nil && result.booleanValue { queued = true }
                else { error = "Mail did not confirm sending. Check Outbox or Sent before trying again." }
            }
        }
    }
}
