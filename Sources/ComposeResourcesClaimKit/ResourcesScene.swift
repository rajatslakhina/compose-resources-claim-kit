import Foundation

/// What the conversation shows that a resource-limit claim is read against.
public struct ResourcesScene: Sendable, Hashable {
    /// The conversation is about a Compose service's resource limits.
    public internal(set) var aboutResources = false
    /// This turn is about them itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// The turn speaks of a setup the measurements do not cover (Compose v1, podman): nothing in it is judged.
    public internal(set) var pinned = false
    /// The turn also speaks of another tool with resource limits (Kubernetes, ECS, Nomad, the JVM, systemd...): only
    /// sentences that name Docker or Compose are read.
    public internal(set) var foreign = false

    public init() {}
}

enum SceneReader {
    static let dockerWords = ["docker", "compose", "container", "containers", "compose.yaml", "docker-compose.yml",
                              "docker-compose.yaml", "compose.yml", "services:", "docker compose", "docker-compose",
                              "compose file", "stack file"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable", "compose ui",
                             "kotlin compose", "compose a message", "compose an email", "no docker", "without docker"]
    /// Words that put a turn on resource limits (with Docker or Compose words around them).
    static let resourceWords = ["mem_limit", "memswap_limit", "mem_reservation", "pids_limit", "cpu_shares",
                                "cpu_quota", "cpus", "cpus:", "deploy.resources", "resources:", "limits:",
                                "reservations:", "memory limit", "memory limits", "cpu limit", "cpu limits",
                                "resource limit", "resource limits", "resource constraints", "memory cap",
                                "oom", "oomkilled", "oom-killed", "oom killer", "out of memory", "--compatibility",
                                "swap", "memory reservation", "memory reservations", "reservations.memory",
                                "reservations.cpus", "limits.memory", "limits.cpus", "deploy.resources.limits",
                                "capabilities: [gpu]", "reservations.devices", "nanocpus", "memoryswap",
                                "memory-swap", "--memory", "--cpus", "exit code 137", "137", "limit memory",
                                "limit the memory", "limit cpu", "limit the cpu", "cap memory", "cap the memory",
                                "cap cpu", "memory and cpu", "cpu and memory", "reservation", "reservations",
                                "device reservation", "gpu reservation", "resources", "resource", "memory usage",
                                "cpu usage", "memory cap", "cpu cap", "oom kill", "oom-kill"]
    /// Kubernetes has `resources.limits.memory` too, so only the `deploy.` paths count.
    static let composeKeys = ["mem_limit", "memswap_limit", "mem_reservation", "pids_limit", "deploy.resources",
                              "deploy.resources.limits", "deploy.resources.reservations",
                              "deploy.resources.limits.memory", "deploy.resources.limits.cpus",
                              "deploy.resources.reservations.memory"]
    static let pins = ["podman-compose", "podman compose", "podman", "compose v1", "docker-compose v1",
                       "docker-compose 1.", "compose 1.", "python docker-compose", "legacy docker-compose",
                       "docker-compose (v1)", "compose (v1)", "v1 docker-compose"]
    static let foreignWords = ["kubernetes", "k8s", "kubectl", "pod", "pods", "helm", "ecs", "task definition",
                               "fargate", "nomad", "jvm", "-xmx", "xmx", "java heap", "--max-old-space-size",
                               "max-old-space-size", "node heap", "v8 heap", "systemd", "memorymax", "cpuquota",
                               "limitrange", "resourcequota", "openshift", "cloud run", "lambda", "heroku",
                               "fly.io", "qos class", "burstable", "besteffort", "guaranteed qos", "limitnofile",
                               "memoryhigh", "slice", "kubelet", "deployment.yaml", "apiversion"]

    static func read(answer: String, context: String, earlier: ResourcesScene?) -> ResourcesScene {
        var scene = ResourcesScene()
        let all = answer + "\n" + context
        let folded = Sentences.plain(all)
        let composeFile = AnswerBlocks.split(all).contains { block in
            guard case .code = block.kind else { return false }
            return block.lines.contains { $0.hasPrefix("services:") }
        }
        let marker = Words.containsAny(folded, resourceWords)
        // `mem_limit`, `deploy.resources`: keys only a compose file has.
        let composeKey = Words.containsAny(folded, composeKeys)
        let docker = (Words.containsAny(folded, dockerWords) || composeFile || composeKey)
            && !(Words.containsAny(folded, notCompose) && !Words.containsAny(folded, ["docker"]))
        scene.ownMarker = docker && marker
        scene.aboutResources = earlier?.aboutResources == true || scene.ownMarker
        scene.pinned = Words.containsAny(folded, pins)
        // A question that names another tool and nothing of Compose puts the turn there; one that only says where a
        // value came from ("from my k8s manifest into `deploy.resources`") does not.
        let question = Sentences.plain(context)
        let foreignQuestion = Words.containsAny(question, foreignWords)
            && !Words.containsAny(question, dockerWords.filter { !$0.hasPrefix("container") } + composeKeys)
        scene.foreign = Words.containsAny(Sentences.plain(answer), foreignWords) || foreignQuestion
        return scene
    }
}
