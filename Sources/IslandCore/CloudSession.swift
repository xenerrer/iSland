import Foundation

/// A Claude Code session that runs in the cloud (claude.ai/code), pinned by its link. Claude Code has no supported way for
/// another app to list these sessions or read their state (`claude agents --json` covers this Mac only), so all that is known
/// is what you typed: the link and a name. Nothing here is fetched or guessed.
public struct CloudSession: Codable, Equatable, Identifiable, Sendable {
    /// `session_...`, as it appears in the link.
    public let id: String
    public var name: String?

    /// nil when `link` is not a cloud session: a `claude.ai/code/<id>` address (with or without `https://` and a query) or the bare id.
    public init?(link: String, name: String? = nil) {
        guard let id = Self.id(in: link) else { return nil }
        self.id = id
        self.name = name.flatMap(SessionTitle.clean)
    }

    /// Always rebuilt from the id, so what opens can only be a session page on claude.ai.
    public var url: URL? { Self.isId(id) ? URL(string: "https://claude.ai/code/" + id) : nil }

    /// The same conversation inside the Claude app, by the link the app itself uses for its cloud sessions.
    public var appLink: URL? { Self.isId(id) ? URL(string: "claude://code/" + id) : nil }

    static func id(in link: String) -> String? {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if isId(text) { return text }
        guard let parts = URLComponents(string: text.contains("://") ? text : "https://" + text),
              parts.scheme?.lowercased() == "https", ["claude.ai", "www.claude.ai"].contains(parts.host?.lowercased() ?? ""),
              parts.user == nil, parts.port == nil else { return nil }
        let path = parts.path.split(separator: "/")
        guard path.count == 2, path[0] == "code", isId(String(path[1])) else { return nil }
        return String(path[1])
    }

    static func isId(_ text: String) -> Bool {
        guard let prefix = ["session_", "cse_"].first(where: text.hasPrefix) else { return false }
        let rest = text.dropFirst(prefix.count)
        return (8...64).contains(rest.count) && rest.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

/// The pinned cloud sessions, in the order they were added, kept in `~/.island/cloud.json` (owner-only).
public struct CloudSessionList: Codable, Equatable, Sendable {
    public private(set) var items: [CloudSession] = []
    public static let maxItems = 20

    public init() {}

    /// Pinning the same session again only changes its name.
    public mutating func add(_ session: CloudSession) {
        if let index = items.firstIndex(where: { $0.id == session.id }) { items[index].name = session.name ?? items[index].name; return }
        guard items.count < Self.maxItems else { return }
        items.append(session)
    }

    public mutating func rename(id: String, to name: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = SessionTitle.clean(name)
    }

    public mutating func remove(id: String) { items.removeAll { $0.id == id } }

    public static func load(from url: URL) -> CloudSessionList {
        (try? JSONDecoder().decode(CloudSessionList.self, from: Data(contentsOf: url))) ?? CloudSessionList()
    }

    public func save(to url: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        PrivateFile.write(data, to: url)
    }
}

public extension IslandPaths {
    static var cloudURL: URL { home.appendingPathComponent("cloud.json") }
}
