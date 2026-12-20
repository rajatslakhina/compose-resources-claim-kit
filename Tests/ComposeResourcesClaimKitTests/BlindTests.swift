import Testing
@testable import ComposeResourcesClaimKit

/// Correct answers flagged, wrong answers caught and neighbours read, per blind set (the README says when each was
/// measured; these are the counts on the released tree).
struct BlindTests {
    @Test(arguments: [("set1", 10), ("set2", 9), ("set3", 9), ("set4", 4)])
    func set(name: String, caught: Int) throws {
        let items = try Blind.load(name)
        #expect(items.count == 50)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.isEmpty, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
        let read = items.filter { $0.kind == "neighbour" && !Blind.report($0).findings.isEmpty }.map(\.id)
        #expect(read.isEmpty, "\(name) read \(read)")
    }
}
