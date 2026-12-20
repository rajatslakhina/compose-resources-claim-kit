/// Something wrong with the resource keys of a compose file the answer shows, that Compose or the Engine refused.
public enum ResourcesProblem: Sendable, Hashable, CustomStringConvertible {
    /// A service-level key and its deploy twin hold different values (`can't set distinct values`).
    case distinctValues(key: String, deployKey: String)
    /// A value Compose cannot read: a Kubernetes suffix, a percentage, millicores, a bare number where a string is
    /// needed.
    case invalidValue(key: String, value: String)
    /// `memswap_limit` below the memory limit.
    case swapBelowLimit
    /// `memswap_limit` with no memory limit.
    case swapWithoutLimit
    /// A memory reservation above the memory limit.
    case reservationAboveLimit
    /// A memory limit below 6 MB.
    case memoryBelowMinimum
    /// A device reservation without `capabilities:`.
    case deviceWithoutCapabilities

    /// The code the problem rests on, in a few words.
    public var description: String {
        Wording.line(self)
    }
}

/// One thing an answer says about a Compose service's resource limits.
public struct ResourcesClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement: it happens (`says`) or it does not.
        case statement(ResourcesFact, says: Bool)
        /// The answer's own compose file has resource keys Compose or the Engine refuse.
        case fileProblem(ResourcesProblem)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the code line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake.
    var repeatKey: String {
        switch kind {
        case let .statement(fact, says): "fact:\(fact.rawValue):\(says)"
        case let .fileProblem(problem): "file:\(problem)"
        }
    }
}

/// What one claim came to.
public struct ResourcesFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: ResourcesClaim
    public let severity: Severity
    /// What is so instead, for a wrong claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: ResourcesClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's resource-limit claims came to.
public struct ResourcesReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about resource limits that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// At least one claim is wrong.
        case wrong
    }

    public let findings: [ResourcesFinding]
    public let verdict: Verdict

    public init(findings: [ResourcesFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .wrong?: .wrong
        }
    }

    /// The wrong findings.
    public var flagged: [ResourcesFinding] {
        findings.filter { $0.severity == .wrong }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding, each said once.
    public var corrections: [String] {
        var seen: Set<String> = []
        return flagged.compactMap(\.correction).filter { seen.insert($0).inserted }
    }

    public var summary: String {
        "\(verdict.rawValue): \(findings.count) claim(s), \(flagged.count) wrong"
    }
}
