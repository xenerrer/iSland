import Foundation
import IslandCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Asks Apple's on-device model which section a project belongs to, from its name and chat titles only. It runs on this Mac,
/// offline and free; where it is missing (older macOS, Apple Intelligence off) the catalog keeps to folders and words.
enum SectionGuesser {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    private static let rules = """
    You file a person's work chats into sections. Titles are in Portuguese or English. Sections:
    clients = work for a named client, company, brand or professional
    projects = the person's own business or product idea
    video = YouTube, reels, scripts, thumbnails, editing, audio
    design = logos, posts, creatives, Figma, images, with no named client
    web = websites and landing pages, with no named client
    code = apps, tools, skills, automations, computer setup, debugging
    study = courses, research, learning
    admin = contracts, billing, money, documents, job search
    personal = health, home, family, self
    other = none fits
    If the title names a company, brand or person the work is for, choose clients even when it is design, web or video work.
    Examples: "Clínica Vida: posts de março" = clients. "Miniatura do vídeo 3" = video. "MacBook lento" = code.
    Answer with the section word only.
    """

    /// One line saying where a piece of work stands, from the last answer of its chat; nil when it could not be asked.
    static func brief(_ reply: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let language = L10n.isPortuguese ? "Brazilian Portuguese" : "English"
            let start = L10n.isPortuguese ? "Falta você" : "You need to"
            let session = LanguageModelSession(instructions: """
            You write status notes. You get the last message an assistant sent to its user about a piece of work.
            Write ONE sentence in \(language), at most 14 words, saying where the work stands: what is ready and what is missing.
            If the message asks the user for something, say what it needs, starting with "\(start)". No greeting, no quotes, no markdown.
            """)
            return try? await session.respond(to: ChatBrief.excerpt(reply),
                                              options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 60)).content
        }
        #endif
        return nil
    }

    /// nil when it could not be asked; `.other` when the answer is not one of the sections.
    static func guess(_ group: CatalogGroup, examples: [CatalogMemory.Example] = []) async -> CatalogSection? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let titles = ([group.name] + group.chats.prefix(3).map(\.title)).map { String($0.prefix(90)) }
            var unique: [String] = []
            for title in titles where !unique.contains(title) { unique.append(title) }
            let learned = examples.isEmpty ? "" : "\nThis person already filed these, follow the same logic: "
                + examples.map { "\"\($0.name.prefix(60))\" = \($0.section.rawValue)" }.joined(separator: ". ") + "."
            let session = LanguageModelSession(instructions: rules + learned)
            guard let answer = try? await session.respond(to: "Title: " + unique.joined(separator: " / "),
                                                          options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 6)).content else { return nil }
            let word = answer.lowercased().split { !$0.isLetter }.first.map(String.init) ?? ""
            return CatalogSection(rawValue: word) ?? .other
        }
        #endif
        return nil
    }
}
