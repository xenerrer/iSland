import Foundation

/// What a conversation has been doing lately, for the window's detail pane: what you last asked, what the agent last said, and
/// the steps in between. Read from the end of Claude Code's own transcript on this Mac, only for the chat on screen; kept in
/// memory, never saved or sent.
public struct TranscriptDigest: Equatable, Sendable {
    public struct Step: Equatable, Identifiable, Sendable {
        public enum Kind: Equatable, Sendable { case prompt, reply, tool }
        public var id: Int
        public var kind: Kind
        /// The tool's name; empty for a prompt or a reply.
        public var tool: String
        public var text: String
        public var at: Date?
        public var failed = false
    }

    public var lastPrompt: String?
    public var lastPromptAt: Date?
    public var lastReply: String?
    public var lastReplyAt: Date?
    public var model: String?
    /// Everything since the last prompt, oldest first (the newest `maxSteps`).
    public var steps: [Step] = []
    public var toolCalls = 0
    public var failures = 0
    /// Files written or edited since the last prompt, in order.
    public var filesChanged: [String] = []

    public var isEmpty: Bool { lastPrompt == nil && lastReply == nil && steps.isEmpty }

    public static let tailBytes = 4 * 1_048_576
    public static let maxSteps = 60
    static let maxText = 12_000

    public init() {}

    public static func read(atPath path: String, tail tailBytes: Int = tailBytes) -> TranscriptDigest? {
        guard path.hasPrefix("/"), path.hasSuffix(".jsonl"), let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return nil }
        let start = end > UInt64(tailBytes) ? end - UInt64(tailBytes) : 0
        guard (try? handle.seek(toOffset: start)) != nil, let tail = try? handle.readToEnd() else { return nil }
        return parse(tail)
    }

    static func parse(_ data: Data) -> TranscriptDigest {
        let dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let user = Data(#""type":"user""#.utf8), assistant = Data(#""type":"assistant""#.utf8)
        var digest = TranscriptDigest()
        var stepOfCall: [String: Int] = [:]
        var nextId = 0
        for line in data.split(separator: 0x0A) {
            // Most lines are bookkeeping: do not decode those.
            guard line.range(of: user) != nil || line.range(of: assistant) != nil,
                  let entry = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  entry["isSidechain"] as? Bool != true, entry["isMeta"] as? Bool != true,
                  let message = entry["message"] as? [String: Any] else { continue }
            let at = (entry["timestamp"] as? String).flatMap(dates.date(from:))
            let blocks = message["content"] as? [[String: Any]] ?? []
            func add(_ kind: Step.Kind, tool: String = "", _ text: String) {
                digest.steps.append(Step(id: nextId, kind: kind, tool: tool, text: text, at: at))
                nextId += 1
            }
            switch entry["type"] as? String {
            case "user":
                for block in blocks where block["type"] as? String == "tool_result" && block["is_error"] as? Bool == true {
                    digest.failures += 1
                    if let id = block["tool_use_id"] as? String, let step = stepOfCall[id],
                       let index = digest.steps.firstIndex(where: { $0.id == step }) { digest.steps[index].failed = true }
                }
                let raw = message["content"] as? String
                    ?? blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
                let origin = (entry["origin"] as? [String: Any])?["kind"] as? String
                guard origin == nil || origin == "human", let prompt = promptText(raw) else { continue }
                digest.lastPrompt = prompt
                digest.lastPromptAt = at
                digest.lastReply = nil
                digest.lastReplyAt = nil
                digest.steps = []
                digest.toolCalls = 0
                digest.failures = 0
                digest.filesChanged = []
                stepOfCall = [:]
                add(.prompt, prompt)
            case "assistant":
                if let model = message["model"] as? String, !model.hasPrefix("<") { digest.model = model }
                for block in blocks {
                    switch block["type"] as? String {
                    case "text":
                        guard let text = clean(block["text"] as? String ?? "") else { continue }
                        digest.lastReply = text
                        digest.lastReplyAt = at
                        add(.reply, text)
                    case "tool_use":
                        let name = block["name"] as? String ?? "?"
                        let input = block["input"] as? [String: Any] ?? [:]
                        digest.toolCalls += 1
                        if ["Edit", "MultiEdit", "Write", "NotebookEdit"].contains(name),
                           let path = (input["file_path"] ?? input["notebook_path"]) as? String, !digest.filesChanged.contains(path) {
                            digest.filesChanged.append(path)
                        }
                        if let id = block["id"] as? String { stepOfCall[id] = nextId }
                        add(.tool, tool: ToolName.display(name), summary(of: input))
                    default: break
                    }
                }
            default: break
            }
        }
        if digest.steps.count > maxSteps { digest.steps.removeFirst(digest.steps.count - maxSteps) }
        return digest
    }

    /// What a person typed, without the notes the app attaches; nil for commands, notifications and empty text.
    static func promptText(_ raw: String) -> String? {
        var text = raw
        while let open = text.range(of: "<system-reminder>") {
            let close = text.range(of: "</system-reminder>", range: open.upperBound..<text.endIndex)
            text.removeSubrange(open.lowerBound..<(close?.upperBound ?? text.endIndex))
        }
        guard let cleaned = clean(text) else { return nil }
        for tag in ["<command-", "<local-command-", "<task-notification", "<bash-"] where cleaned.hasPrefix(tag) { return nil }
        return cleaned
    }

    private static func clean(_ text: String) -> String? {
        let (safe, _) = DisplayText.sanitized(text.trimmingCharacters(in: .whitespacesAndNewlines))
        return safe.isEmpty ? nil : ToolName.clipped(safe, to: maxText)
    }

    /// One line that says what a tool call is about: its own description when it has one, else the thing it acts on.
    static func summary(of input: [String: Any]) -> String {
        for key in ["description", "file_path", "notebook_path", "pattern", "query", "url", "command", "prompt", "path", "skill"] {
            guard let value = input[key] as? String, !value.isEmpty else { continue }
            let text = key.hasSuffix("_path") ? (value as NSString).lastPathComponent : value
            let (safe, _) = DisplayText.sanitized(text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
            return ToolName.clipped(safe, to: 160)
        }
        return ""
    }
}
