/// Judges claims against what Compose 2.32.4 and Engine 27.4 did.
struct ResourcesEvaluator {
    func judge(_ claim: ResourcesClaim) -> ResourcesFinding {
        switch claim.kind {
        case let .statement(fact, says):
            let holds = fact.truth == says
            return ResourcesFinding(claim: claim, severity: holds ? .holds : .wrong,
                                    correction: holds ? nil : Wording.fact(fact))
        case let .fileProblem(problem):
            return ResourcesFinding(claim: claim, severity: .wrong, correction: Wording.problem(problem))
        }
    }
}

/// Reads an answer's claims about a Compose service's resource limits, and judges each against what was measured.
public struct ResourcesClaimChecker: Sendable {
    public let reader: ResourcesClaimReader

    public init() {
        reader = ResourcesClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> ResourcesScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [ResourcesClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context), context: context)
    }

    public func judge(_ claim: ResourcesClaim) -> ResourcesFinding {
        ResourcesEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> ResourcesReport {
        check(text, context: context, earlier: nil).report
    }

    func check(_ text: String, context: String,
               earlier: ResourcesScene?) -> (report: ResourcesReport, scene: ResourcesScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene, context: context).map(ResourcesEvaluator().judge)
        return (ResourcesReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: a later turn that is not about resource limits itself keeps only
/// a mistake flagged earlier, stated again, and that repeat is marked.
public actor ResourcesLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: ResourcesClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: ResourcesScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: ResourcesClaimChecker = ResourcesClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> ResourcesReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        let kept = scene.ownMarker ? report.findings : report.findings.filter {
            $0.severity == .wrong && flaggedBefore.contains($0.claim.repeatKey)
        }
        let findings = kept.map { finding in
            var marked = finding
            if finding.severity == .wrong, flaggedBefore.contains(finding.claim.repeatKey) { marked.isRepeated = true }
            return marked
        }
        let marked = ResourcesReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}
