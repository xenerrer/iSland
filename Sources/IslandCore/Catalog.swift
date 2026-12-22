import Foundation

/// The sections the window files projects into.
public enum CatalogSection: String, Codable, CaseIterable, Sendable {
    case clients, projects, video, design, web, code, study, admin, personal, other
}

/// One chat (live or not) as the catalog sees it.
public struct CatalogChat: Equatable, Identifiable, Sendable {
    /// Claude Code's session id when known, otherwise the recent project's key.
    public var id: String
    public var title: String
    public var folder: String?
    public var chatId: String?
    public var modified: Date

    public init(id: String, title: String, folder: String?, chatId: String?, modified: Date) {
        self.id = id
        self.title = title
        self.folder = folder
        self.chatId = chatId
        self.modified = modified
    }
}

/// Chats about the same thing: one card in the grid.
public struct CatalogGroup: Equatable, Identifiable, Sendable {
    /// Stable name used to remember the section you chose.
    public var id: String
    public var name: String
    public var section: CatalogSection
    /// Newest first, one per title (a scheduled chat repeats the same one daily).
    public var chats: [CatalogChat]
    /// The section came from the folder or from you, not from a guess.
    public var isCertain: Bool
}

/// What is remembered between runs (`~/.island/catalog.json`, owner-only): your corrections, and the local model's answers.
public struct CatalogMemory: Codable, Equatable, Sendable {
    public var chosen: [String: CatalogSection] = [:]
    public var guessed: [String: CatalogSection] = [:]
    /// Your latest corrections, newest last: they are shown to the model as examples of how you file things.
    public var examples: [Example]?

    public struct Example: Codable, Equatable, Sendable {
        public var name: String
        public var section: CatalogSection
    }

    public static let maxExamples = 10

    /// Files the group where you said, and keeps it as an example.
    public mutating func choose(_ section: CatalogSection, for group: CatalogGroup) {
        chosen[group.id] = section
        var list = (examples ?? []).filter { $0.name != group.name }
        list.append(Example(name: group.name, section: section))
        examples = list.suffix(Self.maxExamples)
    }

    public init() {}

    public static func load(from url: URL) -> CatalogMemory {
        (try? JSONDecoder().decode(CatalogMemory.self, from: Data(contentsOf: url))) ?? CatalogMemory()
    }

    public func save(to url: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        PrivateFile.write(data, to: url)
    }
}

/// Files chats into groups and groups into sections: first by how the folders are organised, then by the names in the titles,
/// then by words. What is still a guess can be handed to a model (`needsGuess`) and is overruled by what you choose.
public enum Catalog {
    public static func build(_ all: [CatalogChat], memory: CatalogMemory) -> [CatalogGroup] {
        let chats = all.filter { !$0.title.lowercased().hasPrefix("btw:") } // side questions of another chat
        // 1. Names given by the folders and by "Name: what" titles.
        var names: [String: String] = [:] // key -> as written
        var placed: [String: (key: String, section: CatalogSection?)] = [:]
        for chat in chats {
            if let place = folderPlace(chat.folder) {
                let key = normal(place.name)
                names[key] = names[key] ?? place.name
                placed[chat.id] = (key, place.section)
            }
        }
        var prefixes: [String: [String]] = [:]
        for chat in chats where placed[chat.id] == nil {
            if let prefix = titlePrefix(chat.title) { prefixes[normal(prefix), default: []].append(prefix) }
        }
        for (key, written) in prefixes where names[key] == nil { names[key] = written[0] }
        // A short title that another one repeats ("Projeto Jonas" in "Análise do projeto Jonas") is a name too.
        let titles = chats.filter { placed[$0.id] == nil }.map { ($0.title, normal($0.title)) }
        for (written, key) in titles where names[key] == nil && (2...4).contains(key.split(separator: " ").count) {
            if titles.contains(where: { $0.1 != key && (" " + $0.1 + " ").contains(" " + key + " ") }) { names[key] = written }
        }
        // 2. A title that mentions a known name belongs with it (the longest name wins), however it is spaced.
        let known = names.keys.filter { $0.count >= 4 }.sorted { ($0.count, $1) > ($1.count, $0) }
        var sectionOfKey: [String: CatalogSection] = [:]
        for case let (key, section?) in placed.values { sectionOfKey[key] = section }
        var members: [String: [CatalogChat]] = [:]
        for chat in chats {
            let title = " " + normal(chat.title) + " "
            let key = placed[chat.id]?.key ?? known.first { title.contains(" " + $0 + " ") || joined(title).elementsEqual(joined($0)) } ?? normal(chat.title)
            if names[key] == nil { names[key] = chat.title }
            members[key, default: []].append(chat)
        }
        // 3. The section of each group.
        return members.map { key, list in
            var seen = Set<String>()
            let sorted = list.sorted { ($0.modified, $1.id) > ($1.modified, $0.id) }.filter { seen.insert(normal($0.title)).inserted }
            let text = names[key]! + " " + sorted.map(\.title).joined(separator: " ")
            let fromFolder = sectionOfKey[key].map { $0 == .projects ? words(text) ?? .projects : $0 }
            let section = memory.chosen[key] ?? fromFolder ?? memory.guessed[key] ?? words(text) ?? .other
            return CatalogGroup(id: key, name: names[key]!, section: section, chats: sorted,
                                isCertain: memory.chosen[key] != nil || fromFolder != nil)
        }
        .sorted { ($0.chats[0].modified, $1.id) > ($1.chats[0].modified, $0.id) }
    }

    /// Groups whose section is only a guess and that no model has looked at yet.
    public static func needsGuess(_ groups: [CatalogGroup], memory: CatalogMemory) -> [CatalogGroup] {
        groups.filter { !$0.isCertain && memory.guessed[$0.id] == nil }
    }

    /// ".../02. Clientes/53. Advogada Patrícia/posts" -> ("Advogada Patrícia", clients).
    static func folderPlace(_ folder: String?) -> (name: String, section: CatalogSection)? {
        guard let folder else { return nil }
        let parts = folder.split(separator: "/").map { unnumbered(String($0)) }
        for (index, part) in parts.enumerated().dropLast() {
            let section: CatalogSection
            switch normal(part) {
            case "clientes", "clients", "customers": section = .clients
            case "projetos", "projects": section = .projects
            default: continue
            }
            // "Estúdio Utopia - Site Institucional": the name is what comes before the dash.
            return (parts[index + 1].components(separatedBy: " - ")[0], section)
        }
        return nil
    }

    /// "Novi: posts de janeiro" and "Dra. Ana · conferir posts" name who it is about before the mark.
    static func titlePrefix(_ title: String) -> String? {
        for mark in [": ", " · ", " — "] {
            guard let range = title.range(of: mark) else { continue }
            let prefix = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if (3...28).contains(prefix.count), prefix.split(separator: " ").count <= 4 { return prefix }
        }
        return nil
    }

    static func unnumbered(_ name: String) -> String {
        name.replacingOccurrences(of: #"^\d+\s*[.\-_)]\s*"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    private static func joined(_ text: String) -> String { text.filter { $0 != " " } }

    /// The title without the name it starts with: "Novi: posts" under "Novi" is "posts".
    public static func shortTitle(_ title: String, in name: String) -> String {
        guard title.count > name.count, title.lowercased().hasPrefix(name.lowercased()) else { return title == name ? "" : title }
        let rest = title.dropFirst(name.count)
        guard let mark = rest.first(where: { $0 != " " }), ":·—-".contains(mark) else { return title }
        return rest.drop { " :·—-".contains($0) }.description
    }

    /// Lowercase, no accents, words separated by single spaces.
    static func normal(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static let vocabulary: [(CatalogSection, Set<String>)] = [
        (.video, ["youtube", "video", "videos", "reel", "reels", "roteiro", "roteiros", "miniatura", "thumbnail", "tiktok", "podcast"]),
        (.web, ["site", "sites", "website", "landing", "lp", "lps", "portfolio", "wordpress", "frontend"]),
        (.code, ["app", "apps", "bug", "script", "skill", "skills", "macbook", "mac", "storage", "automacao", "api", "servidor", "plugin", "codigo", "github", "whatsapp", "notch"]),
        (.admin, ["contrato", "contratos", "cobranca", "fatura", "invoice", "curriculo", "orcamento", "imposto", "multas", "vaga", "vagas"]),
        (.study, ["curso", "cursos", "aula", "aulas", "pesquisa", "estudo", "estudos", "research", "course"]),
        (.design, ["design", "logo", "logos", "figma", "arte", "artes", "criativo", "criativos", "carrossel", "post", "posts", "psd", "identidade", "banner"]),
        (.personal, ["saude", "viagem", "familia", "treino", "receita", "dieta"]),
    ]

    static func words(_ text: String) -> CatalogSection? {
        let found = Set(normal(text).split(separator: " ").map(String.init))
        return vocabulary.first { !$0.1.isDisjoint(with: found) }?.0
    }
}

public extension IslandPaths {
    static var catalogURL: URL { home.appendingPathComponent("catalog.json") }
}
