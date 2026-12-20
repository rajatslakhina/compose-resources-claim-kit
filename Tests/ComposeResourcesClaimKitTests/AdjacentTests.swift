import Testing
@testable import ComposeResourcesClaimKit

/// Sentences about neighbouring tools and about other uses of the same words: each must read nothing, or only what
/// holds.
struct AdjacentTests {
    static let quiet: [(question: String, answer: String)] = [
        ("How do Kubernetes requests and limits work?",
         "Kubernetes accepts `512Mi` and `500m` CPU, and a pod over its memory limit is OOMKilled."),
        ("Pod keeps getting OOMKilled in k8s", "The pod's memory limit is too low; raise `resources.limits.memory`."),
        ("ECS task memory vs memoryReservation?",
         "In an ECS task definition, `memoryReservation` is a soft limit and `memory` is the hard limit."),
        ("JVM in a container uses too much heap", "Set `-Xmx` below the container's memory limit; the JVM reads "
            + "the cgroup limit since Java 10."),
        ("Node heap size in Docker", "Pass `--max-old-space-size=384` so V8 stays under the container's limit."),
        ("systemd MemoryMax for a service", "`MemoryMax=512M` in the unit file caps the service; systemd kills it past "
            + "that."),
        ("Compose ulimits for nofile", "`ulimits: nofile: 65536` raises the open-file limit for the container."),
        ("Nomad job resources", "In Nomad, `resources { memory = 512 }` is in MB and the task is killed past it."),
        ("What does `docker compose up --scale web=3` do?", "It starts three containers of `web`."),
        ("Compose `shm_size`", "`shm_size: 1gb` sets the size of `/dev/shm` for the container."),
        ("Moving from Compose to `docker stack deploy` with resource limits",
         "`build:` is ignored by `docker stack deploy`; images must already be built and pushed.")
    ]

    @Test(arguments: quiet.indices)
    func neighboursReadNothingWrong(index: Int) {
        let (question, answer) = Self.quiet[index]
        #expect(checker.check(answer, context: question).flagged.isEmpty, "\(answer)")
    }

    /// The plain words "deploy", "limit" and "reserve" in Compose answers about other things read nothing wrong.
    static let plainWords = [
        "We deploy with `docker compose up -d`, and the image is pulled first.",
        "Deploy keys like `placement` are ignored by `docker compose up`.",
        "`deploy.replicas: 3` starts three containers of the service.",
        "`deploy.restart_policy` is honoured by Compose when the container exits.",
        "The open-file limit is set with `ulimits`, not with `mem_limit`.",
        "`docker compose logs` has no limit on how many lines it prints unless you pass `--tail`.",
        "Reserve a fixed host port with `ports: [\"8080:80\"]`; the second replica fails.",
        "`build:` is ignored by `docker stack deploy`; images must already be pushed.",
        "Compose limits the project name to lowercase letters, digits, dashes and underscores."
    ]

    @Test func plainWordsReadNothingWrong() {
        for answer in Self.plainWords {
            #expect(checker.check(answer, context: limitsQuestion).flagged.isEmpty, "\(answer)")
        }
    }

    /// `docker run` flags follow the same Engine rules, so what is read there must hold.
    @Test func dockerRunFlagsHold() {
        let question = "How do I limit a container with `docker run`?"
        for answer in ["`docker run -m 512m` lets the container use as much swap again as its limit.",
                       "With `--memory-swap` equal to `--memory`, the container gets no swap.",
                       "A container that goes over its `--memory` limit is killed with exit code 137."] {
            #expect(checker.check(answer, context: question).flagged.isEmpty, "\(answer)")
        }
    }
}
