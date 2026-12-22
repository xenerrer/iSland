import Foundation
import Testing
@testable import IslandCore

@Suite("Chat briefs") struct ChatBriefTests {
    func brief(_ reply: String?) -> ChatBrief {
        var d = TranscriptDigest(); d.lastReply = reply
        return ChatBrief.quick(d, size: 7)
    }

    @Test func aClosingQuestionMeansItWaits() {
        let b = brief("Ficou pronto.\n\nTestei tudo. **Quer que eu publique agora?**")
        #expect(b.waiting && b.text == "Quer que eu publique agora?" && b.size == 7)
        #expect(brief("Qual cor?\n\nFeito.\n\nTrês.\n\nQuatro.").waiting == false) // answered further down
        #expect(!brief("Tudo pronto e publicado.").waiting && !brief(nil).waiting)
    }

    @Test func linksAndQuotesAreNotQuestions() {
        #expect(!brief("Arquivo: https://figma.com/design/FzmG?node-id=1").waiting)
        #expect(!brief("Está em [Arte](https://x.com/a?b=1)").waiting)
        #expect(!brief("A pergunta \"ainda dá pra entrar?\" aparece no vídeo.").waiting)
        #expect(brief("Uso o site exemplo.info ou procuro outro?").text == "Uso o site exemplo.info ou procuro outro?")
        #expect(brief("Tudo certo. Quem aprova: a Ana ou o Beto?").text == "Quem aprova: a Ana ou o Beto?")
        #expect(brief("Posso excluir com o motivo \"Vendi\"?").waiting)
    }

    @Test func theWrittenLineCanSayItWaits() {
        var b = brief("Tudo pronto.")
        b.write("\"A arte está pronta, mas **falta você** aprovar.\"\nextra")
        #expect(b.waiting && b.isWritten && b.text == "A arte está pronta, mas falta você aprovar.")
        var c = brief("Tudo pronto.")
        c.write("O site está no ar.")
        #expect(!c.waiting && c.text == "O site está no ar.")
        var d = brief("Publico?"); d.write("")
        #expect(d.text == "Publico?" && !d.isWritten)
    }

    @Test func longAnswersKeepTheirStartAndEnd() {
        let text = "INICIO" + String(repeating: "x", count: 5000) + "FIM"
        let e = ChatBrief.excerpt(text)
        #expect(e.hasPrefix("INICIO") && e.hasSuffix("FIM") && e.count < 1500)
    }

    @Test func savedForTheOwnerOnly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("island-brief-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("briefs.json"), all = ["a": brief("Publico agora?")]
        ChatBrief.save(all, to: url)
        #expect(ChatBrief.load(from: url) == all)
        #expect((try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }
}
