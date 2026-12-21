import Foundation
import Testing
@testable import IslandCore

@Suite("Transcript digest") struct TranscriptDigestTests {
    func digest(_ lines: [String]) -> TranscriptDigest { TranscriptDigest.parse(Data(lines.joined(separator: "\n").utf8)) }
    func ask(_ text: String, extra: String = "") -> String {
        #"{"type":"user","isSidechain":false,\#(extra)"timestamp":"2026-12-21T10:00:00.000Z","message":{"role":"user","content":"\#(text)"}}"#
    }
    func say(_ text: String) -> String {
        #"{"type":"assistant","isSidechain":false,"timestamp":"2026-12-21T10:01:00.000Z","message":{"role":"assistant","model":"claude-x","content":[{"type":"text","text":"\#(text)"}]}}"#
    }
    func use(_ name: String, _ input: String, id: String = "t1", side: Bool = false) -> String {
        #"{"type":"assistant","isSidechain":\#(side),"message":{"role":"assistant","model":"claude-x","content":[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":\#(input)}]}}"#
    }

    @Test func tellsTheCurrentTurn() {
        let d = digest([ask("old"), use("Bash", #"{"command":"ls"}"#), ask("fix the tests"),
                        use("Edit", #"{"file_path":"/w/a.swift"}"#), use("Edit", #"{"file_path":"/w/a.swift"}"#, id: "t2"),
                        use("Bash", #"{"command":"swift test","description":"Run the tests"}"#, id: "t3"), say("Done, **all** pass")])
        #expect(d.lastPrompt == "fix the tests" && d.lastReply == "Done, **all** pass")
        #expect(d.toolCalls == 3 && d.filesChanged == ["/w/a.swift"] && d.model == "claude-x")
        #expect(d.steps.map(\.text) == ["fix the tests", "a.swift", "a.swift", "Run the tests", "Done, **all** pass"])
        #expect(d.lastPromptAt != nil)
    }

    @Test func aNewPromptHasNoReplyYet() {
        #expect(digest([ask("a"), say("answer a"), ask("b")]).lastReply == nil)
    }

    @Test func aFailedToolIsMarked() {
        let result = #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":"boom"}]}}"#
        let d = digest([ask("go"), use("Bash", #"{"command":"false"}"#), result])
        #expect(d.failures == 1 && d.steps.last?.failed == true && d.lastPrompt == "go")
    }

    @Test func whatNobodyTypedIsNotAPrompt() {
        let d = digest([ask("real"), ask("meta", extra: #""isMeta":true,"#), ask("bot", extra: #""origin":{"kind":"task-notification"},"#),
                        ask("<command-name>/model</command-name>"), ask("<system-reminder>note</system-reminder>"),
                        use("Bash", #"{"command":"sub"}"#, side: true)])
        #expect(d.lastPrompt == "real" && d.toolCalls == 0)
        #expect(TranscriptDigest.promptText("<system-reminder>x</system-reminder>\nhello") == "hello")
    }

    @Test func garbageAndCutLinesAreSkipped() {
        #expect(digest([#"pe":"user","message":{"content":"cut"#, "not json", "", say("ok")]).lastReply == "ok")
        #expect(digest([]).isEmpty)
        #expect(TranscriptDigest.read(atPath: "/etc/hosts") == nil)
    }

    @Test func aLongTurnKeepsItsNewestSteps() {
        let d = digest([ask("go")] + (0..<100).map { use("Bash", #"{"command":"c\#($0)"}"#, id: "i\($0)") })
        #expect(d.steps.count == TranscriptDigest.maxSteps && d.steps.last?.text == "c99" && d.toolCalls == 100)
    }
}
