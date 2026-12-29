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
            TextField("Recipient email", text: $recipient)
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
    @State private var recipient: String
    @State private var project: String
    @State private var prompt: String
    @State private var error: String?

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
            TextField("To", text: $recipient)
            TextField("Project", text: $project)
            Text("Message").font(.caption)
            TextEditor(text: $prompt).font(.body).frame(height: 125)
                .border(.quaternary)
            Text("Use {project} to insert the project above.").font(.caption).foregroundStyle(.secondary)
            Label(pdf.lastPathComponent, systemImage: "doc.text").font(.callout)
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Text("Review and send the draft from Mail.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Open Email Draft", action: compose).keyboardShortcut(.defaultAction)
                    .disabled(address.isEmpty || projectName.isEmpty || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 510)
    }

    private var address: String { recipient.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var projectName: String { project.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func compose() {
        guard FileManager.default.isReadableFile(atPath: pdf.path) else {
            error = "The PDF is no longer available. Reopen this review and try again."
            return
        }
        let body = AgentMessageDefaults.body(template: prompt, project: projectName)
        let items: [Any] = [body, pdf]
        guard let mail = NSSharingService(named: .composeEmail), mail.canPerform(withItems: items) else {
            error = "Mail could not prepare a draft with this PDF. Check that Mail is set up."
            return
        }
        mail.recipients = [address]
        mail.subject = "\(projectName): \(reviewName)"
        mail.perform(withItems: items)
        close()
    }
}
