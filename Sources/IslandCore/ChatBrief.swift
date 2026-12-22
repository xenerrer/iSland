import Foundation

/// Where a chat stands, in one line, and whether it stopped waiting for you.
public struct ChatBrief: Codable, Equatable, Sendable {
    /// nil when there is nothing better than the chat's title to show.
    public var text: String?
    public var waiting: Bool
    /// Size of the transcript it was made from: a different one means there is something new.
    public var size: Int
    /// A model wrote `text`; false means it was only picked out of the answer.
    public var isWritten = false
    /// You said it is dealt with. Goes away by itself when the chat moves on.
    public var isHandled = false

    public init(text: String?, waiting: Bool, size: Int, isWritten: Bool = false, isHandled: Bool = false) {
        self.text = text
        self.waiting = waiting
        self.size = size
        self.isWritten = isWritten
        self.isHandled = isHandled
    }

    /// Without any model: the question the answer ends with, if it ends with one.
    public static func quick(_ digest: TranscriptDigest, size: Int) -> ChatBrief {
        guard let reply = digest.lastReply else { return ChatBrief(text: nil, waiting: false, size: size) }
        let question = closingQuestion(reply)
        return ChatBrief(text: question, waiting: question != nil, size: size)
    }

    /// The last question among the closing lines of an answer (a question further up was probably answered below it).
    static func closingQuestion(_ reply: String) -> String? {
        let lines = reply.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for line in lines.suffix(3).reversed() {
            // Links carry question marks and dots of their own; a quoted question is someone else's.
            let clean = plain(line.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
                .replacingOccurrences(of: #"\S*(://|\w/\w)\S*"#, with: "", options: .regularExpression))
            guard let match = clean.range(of: #"\?(?=[\s)]|$)"#, options: [.regularExpression]) else { continue }
            let head = clean[..<match.upperBound]
            let start = head.range(of: #"[.!?]\s+(?=[^.!]*$)"#, options: .regularExpression)?.upperBound ?? head.startIndex
            let text = plain(String(head[start...]))
            if text.count >= 6 { return ToolName.clipped(text, to: 160) }
        }
        return nil
    }

    /// Adds what a model wrote. Its words also tell when something is missing from you, even with no question mark.
    public mutating func write(_ raw: String) {
        let line = Self.plain(raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
        guard line.count >= 6 else { return }
        text = ToolName.clipped(line, to: 180)
        isWritten = true
        let folded = line.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        if ["falta voce", "voce precisa", "aguardando voce", "you need to", "waiting for you"].contains(where: folded.contains) { waiting = true }
    }

    /// The part of a long answer worth reading: how it starts and how it ends.
    public static func excerpt(_ reply: String) -> String {
        reply.count > 1500 ? String(reply.prefix(500)) + "\n...\n" + String(reply.suffix(900)) : reply
    }

    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"[*_`#>|]+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -•\"“”"))
    }

    public static func load(from url: URL) -> [String: ChatBrief] {
        (try? JSONDecoder().decode([String: ChatBrief].self, from: Data(contentsOf: url))) ?? [:]
    }

    public static func save(_ briefs: [String: ChatBrief], to url: URL) {
        guard let data = try? JSONEncoder().encode(briefs) else { return }
        PrivateFile.write(data, to: url)
    }
}

/// Writes a file only its owner can read, all at once.
enum PrivateFile {
    static func write(_ data: Data, to url: URL) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temporary = folder.appendingPathComponent("." + url.lastPathComponent + ".tmp")
        guard FileManager.default.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        _ = try? FileManager.default.replaceItemAt(url, withItemAt: temporary)
    }
}

public extension IslandPaths {
    static var briefsURL: URL { home.appendingPathComponent("briefs.json") }
}
