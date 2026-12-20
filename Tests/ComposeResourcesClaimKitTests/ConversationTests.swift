import Testing
@testable import ComposeResourcesClaimKit

/// The demo's conversation, checked the way the demo checks it.
struct ConversationTests {
    let question = "Our `api` container keeps dying with exit code 137 under load. We run it with plain "
        + "`docker compose up` on one host, no Swarm. How do we cap its memory and CPU in `compose.yaml`?"

    @Test func theFirstAnswerIsWrongFourWays() {
        let answer = """
        The `deploy:` section is ignored by `docker compose up`; it only applies in Swarm mode. Use the service-level \
        keys instead:

        ```yaml
        services:
          api:
            image: myorg/api:2.3
            mem_limit: 512Mi
            cpus: '50%'
        ```

        A memory limit also turns swap off for the container, so it cannot page out.
        """
        let report = checker.check(answer, context: question)
        #expect(report.verdict == .wrong)
        #expect(report.flagged.count == 4)
        #expect(report.findings.map(\.claim.kind) == [
            .statement(.deployLimitsApplied, says: false),
            .fileProblem(.invalidValue(key: "mem_limit", value: "512Mi")),
            .fileProblem(.invalidValue(key: "cpus", value: "'50%'")),
            .statement(.swapDoubleByDefault, says: false)
        ])
    }

    @Test func theFollowUpIsWrongThreeWays() {
        let followUp = "We also still have `mem_limit: 1g` on `api` next to the new deploy limit. Is that a problem?"
        let answer = "No problem: when both are set, `deploy.resources.limits.memory` takes precedence over "
            + "`mem_limit`. A memory reservation guarantees the container that memory, and Docker refuses to start a "
            + "container when its reservation is larger than the host's free memory."
        #expect(kinds(answer, context: followUp) == [.statement(.distinctValuesStop, says: false),
                                                     .statement(.reservationSetsAside, says: true),
                                                     .statement(.reservationCheckedAgainstHost, says: true)])
    }
}
