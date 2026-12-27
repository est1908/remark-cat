import AVFoundation
import Foundation

struct ReviewShot: Codable, Equatable {
    let at: Double
    let file: String
}

struct ReviewSegment: Codable {
    let start: Double
    var end: Double
    var shots: [ReviewShot] = []
    var text = ""
}

func writeSegments(_ segments: [ReviewSegment], in folder: URL) throws {
    try JSONEncoder().encode(segments).write(to: folder.appendingPathComponent("segments.json"), options: .atomic)
}

@MainActor
func transcribeSegments(_ segments: [ReviewSegment], in folder: URL) async throws -> [ReviewSegment] {
    guard !segments.isEmpty else { return segments }
    let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Product Reviewer", isDirectory: true)
    let model = support.appendingPathComponent("Models/ggml-large-v3-turbo-q5_0.bin")
    let configured = (try? String(contentsOf: support.appendingPathComponent("whisper-cli.path"), encoding: .utf8))?
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let paths = [configured, "/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"].compactMap { $0 }
    guard let executable = paths.first(where: {
        $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0)
    }), FileManager.default.isReadableFile(atPath: model.path) else {
        throw ReviewIssue.message("Local transcription is not installed. Run bash scripts/setup-transcription.sh from the project folder.")
    }
    let asset = AVURLAsset(url: folder.appendingPathComponent("review.mp4"))
    let duration = try await asset.load(.duration).seconds
    guard duration.isFinite, duration > 0 else { throw ReviewIssue.message("Video duration is not available.") }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    var clips: [(Int, URL)] = []
    for (i, segment) in segments.enumerated() {
        let start = min(max(0, segment.start), duration)
        let end = min(segment.end, duration)
        guard end - start >= 0.12 else { continue }
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ReviewIssue.message("Could not extract microphone audio.")
        }
        exporter.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        end: CMTime(seconds: end, preferredTimescale: 600))
        let audio = root.appendingPathComponent("note-\(i + 1).m4a")
        try await exporter.export(to: audio, as: .m4a)
        let wav = audio.deletingPathExtension().appendingPathExtension("wav")
        let converted = try await runTranscriptionTool("/usr/bin/afconvert", [
            "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", audio.path, wav.path
        ])
        guard converted == 0 else { throw ReviewIssue.message("Could not prepare the audio for local transcription.") }
        clips.append((i, wav))
    }
    guard !clips.isEmpty else { return segments }
    let status = try await runTranscriptionTool(executable, [
        "--model", model.path, "--language", "auto", "--output-txt", "--no-prints"
    ] + clips.map { $0.1.path })
    var result = segments
    var missingOutput = false
    for (index, input) in clips {
        let output = input.appendingPathExtension("txt")
        if let text = try? String(contentsOf: output, encoding: .utf8) {
            result[index].text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            missingOutput = true
        }
    }
    try writeSegments(result, in: folder)
    if status != 0 || missingOutput { throw ReviewIssue.message("One or more remarks could not be transcribed.") }
    return result
}


private func runTranscriptionTool(_ executable: String, _ arguments: [String]) async throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    return try await withCheckedThrowingContinuation { continuation in
        process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
        do { try process.run() }
        catch { continuation.resume(throwing: error) }
    }
}


func stamp(_ seconds: Double) -> String {
    let s = Int(max(0, seconds))
    return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
}

enum ReviewIssue: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}
