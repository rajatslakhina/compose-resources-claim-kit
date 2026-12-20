import Testing
@testable import ComposeResourcesClaimKit

/// Correct answers flagged, wrong answers caught and neighbours read, per blind set (the README says when each was
/// measured; these are the counts on the released tree). Set 5 was measured once on 1.0.1 and not tuned on: its one
/// flagged correct answer ("Years ago the `deploy` section only meant something to Swarm, but today ...") is a known
/// miss of the history rule, kept here so a change to it shows.
struct BlindTests {
    @Test(arguments: [("set1", 0, 10), ("set2", 0, 9), ("set3", 0, 9), ("set4", 0, 4), ("set5", 1, 3)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Blind.load(name)
        #expect(items.count == 50)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
        let read = items.filter { $0.kind == "neighbour" && !Blind.report($0).findings.isEmpty }.map(\.id)
        #expect(read.isEmpty, "\(name) read \(read)")
    }
}
