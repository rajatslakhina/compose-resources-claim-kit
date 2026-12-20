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

    /// Found after 1.0.0 was tagged: a deploy job or step, history ("Before Compose V2, ... was ignored"), and a
    /// short reply to a question that mentions a limit key but asks about another one. 1.0.0 flagged 7 of these 13.
    static let afterRelease: [(question: String, answer: String)] = [
        ("Why did my deploy fail?", "The deploy didn't work because the container ran out of memory."),
        ("How does our CI deploy step work?", "The deploy job is skipped on pull requests; check the runner's resources."),
        ("Our docker compose deploy keeps failing, the host has little memory.", "The deploy didn't work because the container ran out of memory."),
        ("CI pipeline for docker compose", "The deploy step is ignored on forks, so the containers keep their old memory limits."),
        ("Does docker compose apply deploy limits?", "Older docker-compose ignored the `deploy` section; Compose V2 applies it."),
        ("Does docker compose apply deploy limits?", "`deploy.resources` used to be ignored."),
        ("Does docker compose apply deploy limits?", "In the v1 days `deploy.resources` was ignored without Swarm, but current Compose applies it."),
        ("Does docker compose apply deploy limits?", "Before Compose V2, `deploy.resources` was ignored by `docker-compose up`."),
        ("I set `mem_limit: 512m`. Is `restart: always` ignored after a manual stop?", "Yes, it is ignored after a manual stop."),
        ("I set `mem_limit: 512m` in compose. Does `depends_on` wait for the db to be ready?", "No, it only waits for the container to start."),
        ("My compose service has `deploy.resources.limits`. Is the `build:` key ignored by `docker stack deploy`?", "Yes, it's ignored there."),
        ("With `cpus: 0.5` set in docker compose, does `docker compose logs` follow by default?", "No, pass `-f` to follow."),
        ("I have `mem_limit` in my compose file. Does `restart: unless-stopped` survive a reboot?", "Yes, it works after a reboot.")
    ]

    @Test func deployJobsHistoryAndOtherQuestionsReadNothing() {
        for (question, answer) in Self.afterRelease {
            #expect(checker.check(answer, context: question).findings.isEmpty, "\(answer)")
        }
        #expect(ResourcesClaimReader.asksAboutLimits("Is `512Mi` valid for `mem_limit`?"))
        #expect(ResourcesClaimReader.asksAboutLimits("Which applies?"))
        #expect(!ResourcesClaimReader.asksAboutLimits("Is `restart: always` ignored?"))
        #expect(!ResourcesClaimReader.asksAboutLimits(nil))
        #expect(ResourcesClaimReader.asksAboutLimits(""))
        #expect(ResourcesClaimReader.resourceCode("'1 GB'"))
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
