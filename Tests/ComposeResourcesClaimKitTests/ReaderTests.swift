import Testing
@testable import ComposeResourcesClaimKit

/// How sentences are read: Swarm wording, pronouns, conditions, quotes, instructions, lists and headings.
struct ReaderTests {
    @Test func swarmWordingBothWays() {
        for wrong in ["`deploy.resources` only applies in Swarm mode.",
                      "The deploy limits require Swarm.",
                      "Deploy limits are Swarm-only, so `docker compose up` skips them.",
                      "The `deploy` section is only honoured when you deploy to a swarm cluster.",
                      "Swarm mode is required for `deploy.resources.limits`."] {
            #expect(kinds(wrong) == [.statement(.deployLimitsApplied, says: false)], "\(wrong)")
        }
        for right in ["`deploy.resources.limits` is applied without Swarm.",
                      "The deploy limits don't require Swarm.",
                      "Swarm isn't required for `deploy.resources.limits`; plain `docker compose up` applies them.",
                      "`deploy.resources.limits` is not only for Swarm: `docker compose up` applies it."] {
            #expect(kinds(right).contains(.statement(.deployLimitsApplied, says: true)), "\(right)")
            #expect(verdict(right) == .verified, "\(right)")
        }
    }

    @Test func swarmItselfIsLeftAlone() {
        #expect(kinds("With `docker stack deploy`, the deploy limits are applied as well.").isEmpty)
        #expect(ResourcesClaimReader.swarmCode("only under `docker stack deploy`") == "only under docker stack deploy")
    }

    @Test func aShortReplyAnswersTheQuestion() {
        let question = "Can I copy `512Mi` from my k8s manifest into `deploy.resources.limits.memory`?"
        #expect(kinds("Yes, it is accepted there.", context: question)
            == [.statement(.kubernetesSuffixesAccepted, says: true)])
        #expect(kinds("The deploy value wins.",
                      context: "Both `mem_limit: 1g` and `deploy.resources.limits.memory: 512m` are set. Which applies?")
            == [.statement(.distinctValuesStop, says: false)])
    }

    @Test func pronounsPointBack() {
        #expect(kinds("The `deploy:` block sets the caps. It is ignored by `docker compose up`.")
            == [.statement(.deployLimitsApplied, says: false)])
        #expect(kinds("`mem_reservation` is a hint, and it does not guarantee anything.")
            .contains(.statement(.reservationSetsAside, says: false)))
        #expect(kinds("It is ignored.", context: "Does `docker compose up` apply `deploy.resources.limits`?")
            == [.statement(.deployLimitsApplied, says: false)])
    }

    @Test func conditionsTellWhatAClauseIsAbout() {
        #expect(kinds("If both `cpus` and `deploy.resources.limits.cpus` are set to different values, Compose stops.")
            == [.statement(.distinctValuesStop, says: true)])
        #expect(ResourcesClaimReader.splitCondition("When set, it works").1 == "When set")
        #expect(ResourcesClaimReader.splitCondition("When `a,b` is set").1 == nil)
        #expect(ResourcesClaimReader.splitCondition("If it is set,").1 == nil)
    }

    @Test func quotedInstructedAndQuestionedTextStatesNothing() {
        #expect(kinds("People say \"`deploy.resources` is ignored by Compose\", but that is old news.").isEmpty)
        #expect(kinds("Set `mem_limit: 512m` and restart the service.").isEmpty)
        #expect(kinds("To cap memory, `mem_limit` works.").isEmpty)
        #expect(kinds("Is `deploy.resources` ignored by Compose?").isEmpty)
        #expect(kinds("Many people think `deploy.resources` is ignored by Compose.").isEmpty)
        #expect(ResourcesClaimReader.unquoted("an 'odd quote") == "an 'odd quote")
        #expect(ResourcesClaimReader.unquoted("it's `x` and \u{201C}y\u{201D}") == "it's `x` and ")
    }

    @Test func listsHeadingsAndTablesAreReadAsTheyShouldBe() {
        let answer = """
        # `deploy.resources` is ignored
        > `deploy.resources` is ignored
        | `deploy.resources` | ignored |
        - `deploy.resources.limits` is applied by `docker compose up`.
        1. `mem_limit` still works.
        """
        #expect(kinds(answer) == [.statement(.deployLimitsApplied, says: true),
                                  .statement(.serviceKeysApplied, says: true)])
        #expect(ResourcesClaimReader.withoutMarker("12. item") == "item")
        #expect(ResourcesClaimReader.withoutMarker("1.5 is fine") == "1.5 is fine")
    }

    @Test func aClaimMadeTwiceIsReadOnce() {
        let answer = "`deploy.resources` is ignored by Compose. Again, `deploy.resources` is ignored by Compose."
        #expect(checker.claims(in: answer, context: limitsQuestion).count == 1)
    }

    @Test func agreeingPhrasesReadAsOneAndDisagreeingOnesAsNone() {
        #expect(kinds("`deploy.resources.limits` is applied, it is not ignored.")
            == [.statement(.deployLimitsApplied, says: true)])
        #expect(kinds("`deploy.resources.limits` is applied and ignored.").isEmpty)
        #expect(kinds("`memswap_limit` only works with a memory limit; without one it is refused.")
            .contains(.statement(.memswapNeedsMemoryLimit, says: true)))
    }
}
