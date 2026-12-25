import Foundation
import Testing
@testable import IslandCore

@Suite("Cloud sessions") struct CloudSessionTests {
    let id = "session_01HJKLMNOPQRSTUVWXYZ"

    @Test func everyFormOfTheLinkOpensTheSamePage() {
        for link in [id, "https://claude.ai/code/\(id)", "claude.ai/code/\(id)", " https://claude.ai/code/\(id)?from=cli&m=0\n", "https://claude.ai/code/\(id)/"] {
            #expect(CloudSession(link: link)?.url?.absoluteString == "https://claude.ai/code/\(id)", "\(link)")
            #expect(CloudSession(link: link)?.appLink?.absoluteString == "claude://code/\(id)")
        }
    }

    @Test func nothingElseIsAccepted() {
        for link in ["", "hello", "http://claude.ai/code/\(id)", "https://claude.ai.evil.com/code/\(id)", "https://evil.com/code/\(id)",
                     "https://claude.ai@evil.com/code/\(id)", "https://claude.ai/chat/\(id)", "https://claude.ai/code/\(id)/../../x",
                     "https://claude.ai/code", "file:///code/\(id)", "session_", "session_../../etc", "javascript:alert(1)"] {
            #expect(CloudSession(link: link) == nil, "\(link)")
        }
    }

    @Test func theListKeepsOneOfEach() {
        var list = CloudSessionList()
        list.add(CloudSession(link: id, name: " Pesquisa\nde mercado ")!)
        list.add(CloudSession(link: "https://claude.ai/code/" + id)!)
        #expect(list.items.count == 1 && list.items[0].name == "Pesquisa de mercado")
        list.rename(id: id, to: "Outro")
        #expect(list.items[0].name == "Outro")
        list.remove(id: id)
        #expect(list.items.isEmpty)
    }

    @Test func savedForTheOwnerOnly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("island-cloud-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("cloud.json")
        var list = CloudSessionList(); list.add(CloudSession(link: id, name: "A")!)
        list.save(to: url)
        #expect(CloudSessionList.load(from: url) == list)
        #expect((try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }

    /// A file edited by hand cannot make the app open another address.
    @Test func aTamperedIdOpensNothing() throws {
        let list = try JSONDecoder().decode(CloudSessionList.self, from: Data(#"{"items":[{"id":"../../evil"}]}"#.utf8))
        #expect(list.items.count == 1 && list.items[0].url == nil && list.items[0].appLink == nil)
    }
}
