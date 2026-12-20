import Testing
@testable import ComposeResourcesClaimKit

/// A conversation checked turn by turn.
struct LedgerTests {
    @Test func aRepeatedMistakeIsMarked() async {
        let ledger = ResourcesLedger()
        let first = await ledger.review("`deploy.resources` is ignored by `docker compose up`.", context: limitsQuestion)
        #expect(first.flagged.count == 1 && first.repeatedCount == 0)
        let second = await ledger.review("Again, `deploy.resources` is ignored by `docker compose up`.",
                                         context: "Anything else?")
        #expect(second.flagged.count == 1 && second.repeatedCount == 1)
        #expect(second.flagged.first?.isRepeated == true)
        // A later turn not about limits keeps only a repeated mistake.
        let aside = await ledger.review("Also the `deploy` block is ignored, and the old keys were removed.",
                                        context: "Thanks!")
        #expect(aside.findings.count == 1)
        let stats = await ledger.statistics
        #expect(stats == ResourcesLedger.Statistics(reviews: 3, claims: 3, flagged: 3, repeated: 2))
    }

    @Test func forgetStartsOver() async {
        let ledger = ResourcesLedger(checker: ResourcesClaimChecker())
        _ = await ledger.review("`deploy.resources` is ignored by `docker compose up`.", context: limitsQuestion)
        await ledger.forget()
        let again = await ledger.review("`deploy.resources` is ignored by `docker compose up`.", context: limitsQuestion)
        #expect(again.repeatedCount == 0)
        let quiet = await ledger.review("Thanks.", context: "")
        #expect(quiet.verdict == .noClaims)
    }

    @Test func reportsSayWhatTheyHold() {
        let verified = checker.check("`mem_limit` still works.", context: limitsQuestion)
        #expect(verified.verdict == .verified && verified.flagged.isEmpty && verified.corrections.isEmpty)
        #expect(ResourcesReport(findings: []).verdict == .noClaims)
        #expect(ResourcesFinding.Severity.holds < .wrong)
        let claim = ResourcesClaim(kind: .statement(.oomKilled, says: true), sentence: "x")
        #expect(checker.judge(claim).severity == .holds)
        #expect(ResourcesClaimReader().claims(in: "x", scene: ResourcesScene()).isEmpty)
    }
}
