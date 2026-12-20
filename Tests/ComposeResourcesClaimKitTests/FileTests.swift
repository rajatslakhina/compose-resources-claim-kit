import Testing
@testable import ComposeResourcesClaimKit

/// The compose files an answer shows: what the reader finds in them, and when it reads them at all.
struct FileTests {
    @Test func findsEachProblem() {
        #expect(problems("""
        services:
          api:
            mem_limit: 1g
            deploy:
              resources:
                limits:
                  memory: 512M
        """) == [.distinctValues(key: "mem_limit", deployKey: "deploy.resources.limits.memory")])
        #expect(problems("services:\n  api:\n    mem_limit: 512Mi\n    cpus: 500m\n    pids_limit: lots\n")
            == [.invalidValue(key: "mem_limit", value: "512Mi"), .invalidValue(key: "cpus", value: "500m"),
                .invalidValue(key: "pids_limit", value: "lots")])
        #expect(problems("services:\n  api:\n    mem_limit: 512m\n    memswap_limit: 256m\n") == [.swapBelowLimit])
        #expect(problems("services:\n  api:\n    memswap_limit: 1g\n") == [.swapWithoutLimit])
        #expect(problems("services:\n  api:\n    mem_limit: 256m\n    mem_reservation: 512m\n")
            == [.reservationAboveLimit])
        #expect(problems("services:\n  api:\n    mem_limit: 4m\n") == [.memoryBelowMinimum])
        #expect(problems("""
        services:
          gpu:
            deploy:
              resources:
                reservations:
                  devices:
                    - driver: nvidia
                      count: 1
        """) == [.deviceWithoutCapabilities])
    }

    @Test func acceptsWhatComposeAccepts() {
        #expect(problems("""
        services:
          api:
            image: myorg/api:2.3  # the API
            mem_limit: 512m
            memswap_limit: -1
            cpus: 0.5
            deploy:
              resources:
                limits:
                  memory: 512M
                  cpus: '0.5'
                reservations:
                  devices:
                    - capabilities: [gpu]
            command: ["sleep", "1"]
          # a comment
          db:
            image: postgres:18
        """).isEmpty)
        // Not a compose file: no top-level `services:`.
        #expect(problems("api:\n  mem_limit: 512Mi\n").isEmpty)
        #expect(ResourcesFileReader.pair("- not a key") == nil)
        #expect(ResourcesFileReader.pair("url:http") == nil)
    }

    @Test func readsTheAnswersOwnFileUnlessItIsAWarning() {
        let file = "```yaml\nservices:\n  api:\n    mem_limit: 512Mi\n```"
        #expect(kinds("Cap it like this:\n" + file)
            == [.fileProblem(.invalidValue(key: "mem_limit", value: "512Mi"))])
        #expect(kinds("Don't write it like this, it is invalid:\n" + file).isEmpty)
        #expect(kinds("Your service probably looks like this:\n" + file).isEmpty)
        let report = checker.check("Cap it like this:\n" + file, context: limitsQuestion)
        #expect(report.corrections.first?.contains("invalid suffix") == true)
        #expect(report.findings.first?.claim.sentence == "mem_limit: 512Mi")
    }

    @Test func everyProblemHasWords() {
        let all: [ResourcesProblem] = [
            .distinctValues(key: "cpus", deployKey: "deploy.resources.limits.cpus"),
            .invalidValue(key: "cpus", value: "50%"), .invalidValue(key: "deploy.resources.limits.memory", value: "512"),
            .invalidValue(key: "mem_limit", value: "512Mi"), .invalidValue(key: "pids_limit", value: "x"),
            .swapBelowLimit, .swapWithoutLimit, .reservationAboveLimit, .memoryBelowMinimum,
            .deviceWithoutCapabilities
        ]
        for problem in all {
            #expect(!Wording.problem(problem).isEmpty)
            #expect(!Wording.line(problem).isEmpty)
            #expect(problem.description == Wording.line(problem))
        }
        #expect(Wording.problem(.invalidValue(key: "pids_limit", value: "x")).hasSuffix("whole number."))
        #expect(Wording.problem(.invalidValue(key: "deploy.resources.limits.memory", value: "512"))
            .contains("must be a string"))
    }
}
