import Testing
@testable import ComposeResourcesClaimKit

/// Small cases at the edges of the reader's helpers.
struct EdgeTests {
    @Test func aLongerPhraseOfTheOtherKindWins() {
        let cue = FactCue(fact: .oomKilled, subjects: ["thing"], does: ["works"], keeps: ["only works with"])
        #expect(FactReader.says(cue, Scan(Clause("the thing only works with a flag"))) == false)
        let other = FactCue(fact: .oomKilled, subjects: ["thing"], does: ["only works with"], keeps: ["works"])
        #expect(FactReader.says(other, Scan(Clause("the thing only works with a flag"))) == true)
    }

    @Test func quotesAndKeys() {
        #expect(Units.unquoted("\"0.5\"") == "0.5")
        #expect(Units.unquoted("'0.5\"") == "'0.5\"")
        #expect(ResourcesClaimReader.unquoted("it\u{2019}s fine") == "it\u{2019}s fine")
        #expect(ResourcesFileReader.pair("x-y.z: 1")?.0 == "x-y.z")
        #expect(ResourcesFileReader.pair(": 1") == nil)
    }

    @Test func aBlankProseBlockBetweenFilesIsNoWarning() {
        let file = "```yaml\nservices:\n  api:\n    mem_limit: 512Mi\n```"
        let answer = "Cap it:\n" + file + "\n\n" + file.replacingOccurrences(of: "512Mi", with: "4m")
        #expect(kinds(answer) == [.fileProblem(.invalidValue(key: "mem_limit", value: "512Mi")),
                                  .fileProblem(.memoryBelowMinimum)])
    }
}
