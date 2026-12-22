import Foundation
import Testing
@testable import IslandCore

@Suite("Catalog") struct CatalogTests {
    func chat(_ title: String, _ folder: String? = nil, ago: Double = 0, id: String? = nil) -> CatalogChat {
        CatalogChat(id: id ?? title + "\(ago)", title: title, folder: folder, chatId: nil, modified: Date(timeIntervalSince1970: 1_000_000 - ago))
    }
    func group(_ groups: [CatalogGroup], _ name: String) -> CatalogGroup? { groups.first { $0.name == name } }

    @Test func numberedFoldersGiveTheClient() {
        let g = Catalog.build([chat("Posts", "/d/02. Clientes/53. Clínica Vida/posts"), chat("Site novo", "/d/02. Clientes/53. Clínica Vida", ago: 9)], memory: .init())
        #expect(g.count == 1 && g[0].name == "Clínica Vida" && g[0].section == .clients && g[0].isCertain && g[0].chats.count == 2)
    }

    @Test func aNameInTheTitleJoinsItsGroup() {
        let g = Catalog.build([chat("Novi: posts de janeiro"), chat("Organizar arquivos PSD Novi", ago: 5), chat("Novidades do mês", ago: 6)], memory: .init())
        #expect(group(g, "Novi")?.chats.count == 2)
        #expect(g.count == 2) // "Novidades" is another word
    }

    @Test func aFolderNameIsFoundInATitleElsewhere() {
        let g = Catalog.build([chat("Peças", "/d/Clientes/64. BrandX"), chat("Ajuste BrandX do banner", "/d", ago: 3)], memory: .init())
        #expect(g.count == 1 && g[0].section == .clients)
    }

    @Test func spellingAndSuffixesDoNotSplitAProject() {
        let g = Catalog.build([chat("ConexãoBIM"), chat("Zap", "/d/02. Clientes/03. Conexão BIM/12. Whatsapp"),
                               chat("Projeto site Estúdio Utopia", ago: 1), chat("Site", "/d/02. Clientes/61. Estúdio Utopia - Site Institucional", ago: 2),
                               chat("Projeto Jonas Castro", ago: 3), chat("Análise do projeto Jonas Castro", ago: 4), chat("btw: uma dúvida", ago: 5)], memory: .init())
        #expect(Set(g.map(\.name)) == ["Conexão BIM", "Estúdio Utopia", "Projeto Jonas Castro"])
        #expect(g.allSatisfy { $0.chats.count == 2 })
    }

    @Test func shortTitlesDropTheName() {
        #expect(Catalog.shortTitle("Novi: posts de janeiro", in: "Novi") == "posts de janeiro")
        #expect(Catalog.shortTitle("Novidades", in: "Novi") == "Novidades")
        #expect(Catalog.shortTitle("Novi", in: "Novi") == "")
    }

    @Test func repeatedScheduledChatsCountOnce() {
        let g = Catalog.build((0..<5).map { chat("Dra. Ana · conferir posts", ago: Double($0)) }, memory: .init())
        #expect(g.count == 1 && g[0].chats.count == 1 && g[0].name == "Dra. Ana")
    }

    @Test func ownProjectsGoByTheirWordsAndYourChoiceWins() {
        let chats = [chat("Vídeo 1", "/d/05. Projetos/38. Canal Youtube"), chat("Plano", "/d/05. Projetos/48. Arquitetura", ago: 2), chat("Galapagos", ago: 3)]
        var memory = CatalogMemory()
        var g = Catalog.build(chats, memory: memory)
        #expect(group(g, "Canal Youtube")?.section == .video && group(g, "Arquitetura")?.section == .projects)
        #expect(Catalog.needsGuess(g, memory: memory).map(\.name) == ["Galapagos"])
        memory.guessed["galapagos"] = .clients
        memory.chosen["arquitetura"] = .study
        g = Catalog.build(chats, memory: memory)
        #expect(group(g, "Galapagos")?.section == .clients && group(g, "Arquitetura")?.section == .study)
        #expect(Catalog.needsGuess(g, memory: memory).isEmpty)
    }

    @Test func correctionsBecomeExamples() throws {
        var memory = CatalogMemory()
        let groups = Catalog.build((0..<12).map { chat("Marca\($0)", ago: Double($0)) }, memory: memory)
        for g in groups { memory.choose(.clients, for: g) }
        memory.choose(.design, for: groups[11])
        #expect(memory.examples?.count == CatalogMemory.maxExamples && memory.examples?.last == .init(name: groups[11].name, section: .design))
        // a file from before examples existed still loads
        let old = try JSONDecoder().decode(CatalogMemory.self, from: Data(#"{"chosen":{"a":"web"},"guessed":{}}"#.utf8))
        #expect(old.chosen["a"] == .web && old.examples == nil)
    }

    @Test func memorySurvivesAndIsOwnerOnly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("island-cat-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var memory = CatalogMemory(); memory.chosen["x"] = .web
        let url = folder.appendingPathComponent("catalog.json")
        memory.save(to: url); memory.save(to: url)
        #expect(CatalogMemory.load(from: url) == memory)
        #expect((try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }
}
