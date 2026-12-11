import AVFoundation
import CoreMedia
import Foundation
import Speech

struct Cue: Sendable {
    let start: Double
    let end: Double
    let text: String
}

func stderrPrint(_ message: String) {
    if let data = (message + "\n").data(using: .utf8) {
        FileHandle.standardError.write(data)
    }
}

func statusLabel(_ status: AssetInventory.Status) -> String {
    switch status {
    case .unsupported: return "unsupported"
    case .downloading: return "downloading"
    case .supported: return "supported"
    case .installed: return "installed"
    @unknown default: return "unknown"
    }
}

func normalizeWhitespace(_ text: String) -> String {
    text.components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}

func formatTimestamp(_ seconds: Double) -> String {
    let totalMs = max(0, Int((seconds * 1000.0).rounded()))
    let hours = totalMs / 3_600_000
    let minutes = (totalMs / 60_000) % 60
    let secs = (totalMs / 1_000) % 60
    let ms = totalMs % 1_000
    return String(format: "%02d:%02d:%02d,%03d", hours, minutes, secs, ms)
}

func validSeconds(_ time: CMTime) -> Double? {
    guard time.isValid, !time.isIndefinite else { return nil }
    let value = time.seconds
    guard value.isFinite else { return nil }
    return max(0.0, value)
}

func appendPiece(_ existing: String, _ piece: String) -> String {
    guard !existing.isEmpty else { return piece }
    if let first = piece.first, ",.!?;:)]}'\"".contains(first) {
        return existing + piece
    }
    return existing + " " + piece
}

func extractFragments(from result: SpeechTranscriber.Result) -> [Cue] {
    let fullText = normalizeWhitespace(String(result.text.characters))
    guard !fullText.isEmpty else { return [] }

    let fallbackStart = validSeconds(result.range.start) ?? 0.0
    let fallbackEnd = max(validSeconds(CMTimeRangeGetEnd(result.range)) ?? fallbackStart, fallbackStart + 0.05)

    var timedParts: [Cue] = []
    var allRunsTimed = true
    for run in result.text.runs {
        let piece = normalizeWhitespace(String(result.text[run.range].characters))
        guard !piece.isEmpty else { continue }
        if let tr = run.audioTimeRange,
           let s = validSeconds(tr.start),
           let e = validSeconds(CMTimeRangeGetEnd(tr)) {
            timedParts.append(Cue(start: s, end: max(e, s + 0.05), text: piece))
        } else {
            allRunsTimed = false
            break
        }
    }

    if allRunsTimed && !timedParts.isEmpty {
        return timedParts
    }
    return [Cue(start: fallbackStart, end: fallbackEnd, text: fullText)]
}

/// Coalesce fine-grained word/phrase fragments into readable SRT subtitle cues.
func coalesceCues(_ fragments: [Cue]) -> [Cue] {
    let sorted = fragments.sorted { lhs, rhs in
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        return lhs.end < rhs.end
    }
    guard !sorted.isEmpty else { return [] }

    let maxChars = 84
    let maxDuration = 6.2
    let pauseGap = 0.85

    var cues: [Cue] = []
    var curStart = sorted[0].start
    var curEnd = sorted[0].end
    var curText = ""

    func flush() {
        let cleaned = normalizeWhitespace(curText)
        if !cleaned.isEmpty {
            cues.append(Cue(start: curStart, end: max(curEnd, curStart + 0.05), text: cleaned))
        }
        curText = ""
    }

    for frag in sorted {
        let piece = normalizeWhitespace(frag.text)
        guard !piece.isEmpty else { continue }

        if curText.isEmpty {
            curStart = frag.start
            curEnd = frag.end
            curText = piece
        } else {
            let candidate = appendPiece(curText, piece)
            let gap = frag.start - curEnd
            let span = max(curEnd, frag.end) - curStart
            let shouldSplit = gap > pauseGap
                || candidate.count > maxChars
                || (span > maxDuration && curText.count >= 24)
            if shouldSplit {
                flush()
                curStart = frag.start
                curEnd = frag.end
                curText = piece
            } else {
                curText = candidate
                curEnd = max(curEnd, frag.end)
            }
        }

        if let last = curText.last, ".!?".contains(last),
           (curText.count >= 28 || (curEnd - curStart) >= 2.0) {
            flush()
        }
    }
    flush()
    return cues
}

func ensureInstalledAsset(for transcriber: SpeechTranscriber) async throws -> (before: AssetInventory.Status, after: AssetInventory.Status) {
    let before = await AssetInventory.status(forModules: [transcriber])
    if before == .installed {
        return (before, before)
    }
    if before == .unsupported {
        throw NSError(domain: "MCDMLocalSpeech", code: 10, userInfo: [
            NSLocalizedDescriptionKey: "English on-device speech model is unsupported on this Mac."
        ])
    }
    if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
        try await request.downloadAndInstall()
    }
    let after = await AssetInventory.status(forModules: [transcriber])
    guard after == .installed else {
        throw NSError(domain: "MCDMLocalSpeech", code: 11, userInfo: [
            NSLocalizedDescriptionKey: "English on-device speech model status after install: \(statusLabel(after))."
        ])
    }
    return (before, after)
}

func renderSRT(_ cues: [Cue]) -> String {
    var lines: [String] = []
    lines.reserveCapacity(cues.count * 4)
    for (index, cue) in cues.enumerated() {
        let start = max(0.0, cue.start)
        let end = max(cue.end, start + 0.05)
        lines.append("\(index + 1)")
        lines.append("\(formatTimestamp(start)) --> \(formatTimestamp(end))")
        lines.append(cue.text)
        lines.append("")
    }
    return lines.joined(separator: "\n")
}

let args = Array(CommandLine.arguments.dropFirst())
let prepareOnly = args == ["--prepare"]

if !prepareOnly && args.count != 2 {
    stderrPrint("Usage: mcdm-local-speech --prepare | mcdm-local-speech <input-audio> <output-srt>")
    exit(2)
}

guard SpeechTranscriber.isAvailable else {
    stderrPrint("Local speech failed: SpeechTranscriber is not available on this Mac.")
    exit(4)
}

guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else {
    stderrPrint("Local speech failed: en-US locale is not supported by SpeechTranscriber.")
    exit(4)
}

let transcriber = SpeechTranscriber(
    locale: locale,
    preset: .timeIndexedTranscriptionWithAlternatives
)

do {
    let status = try await ensureInstalledAsset(for: transcriber)
    if prepareOnly {
        print("English on-device asset before: \(statusLabel(status.before))")
        print("English on-device asset after: \(statusLabel(status.after))")
        exit(0)
    }

    let inputURL = URL(fileURLWithPath: args[0])
    let outputURL = URL(fileURLWithPath: args[1])
    let audioFile = try AVAudioFile(forReading: inputURL)
    let analyzer = SpeechAnalyzer(modules: [transcriber])

    let collector = Task<[Cue], Error> {
        var collected: [Cue] = []
        for try await result in transcriber.results {
            guard result.isFinal else { continue }
            collected.append(contentsOf: extractFragments(from: result))
        }
        return collected
    }

    do {
        if let lastTime = try await analyzer.analyzeSequence(from: audioFile) {
            try await analyzer.finalizeAndFinish(through: lastTime)
        } else {
            await analyzer.cancelAndFinishNow()
        }
    } catch {
        await analyzer.cancelAndFinishNow()
        collector.cancel()
        throw error
    }

    let fragments = try await collector.value
    let cues = coalesceCues(fragments)

    guard !cues.isEmpty else {
        stderrPrint("Local speech failed: no speech cues recognized.")
        exit(6)
    }

    let srt = renderSRT(cues)
    try Data(srt.utf8).write(to: outputURL, options: .atomic)
    print("Local speech cues: \(cues.count)")
    exit(0)
} catch {
    let nsError = error as NSError
    stderrPrint("Local speech failed: \(nsError.domain) \(nsError.code) (\(nsError.localizedDescription))")
    exit(5)
}
