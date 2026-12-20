import Foundation

/// Reads what an answer says about a Compose service's resource limits.
public struct ResourcesClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: ResourcesScene, context: String = "") -> [ResourcesClaim] {
        guard scene.aboutResources, !scene.pinned else { return [] }
        var claims: [ResourcesClaim] = []
        var lastProse = ""
        var before = Sentences.split(context.components(separatedBy: "\n")).last
        // The answer's first clause can lean on the whole question ("Yes, it is accepted there.").
        var question: String? = context.trimmed.isEmpty ? nil : context
        for block in AnswerBlocks.split(text) {
            if case .code = block.kind {
                if scene.ownMarker, !Words.containsAny(Sentences.plain(lastProse), Self.warnings) {
                    claims += ResourcesFileReader.problems(block).map {
                        ResourcesClaim(kind: .fileProblem($0), sentence: Wording.line($0))
                    }
                }
                continue
            }
            lastProse = block.lines.last { !$0.trimmed.isEmpty } ?? ""
            for sentence in Sentences.split(Self.readable(block.lines)) {
                // "It is ignored": a sentence that opens on a pronoun points back at the sentence before it, or at
                // the question for the answer's first sentence.
                defer { if sentence.split(separator: " ").count > 3 { before = sentence } }
                guard !sentence.hasSuffix("?") else { continue }
                if scene.foreign, !Words.containsAny(Sentences.plain(sentence), ["compose", "docker"]) { continue }
                claims += self.claims(sentence: sentence, before: before, question: question)
                question = nil
            }
        }
        var unique: [ResourcesClaim] = []
        for claim in claims where !unique.contains(where: { $0.kind == claim.kind }) { unique.append(claim) }
        return unique
    }

    static let warnings = ["don't", "do not", "wrong", "broken", "instead of", "avoid", "won't work", "will not work",
                           "fails", "incorrect", "not like this", "breaks", "mistake", "never", "typo", "invalid",
                           "rejected", "refuses", "refused", "error", "errors", "won't start", "bad", "looks like this",
                           "probably looks like", "your current", "currently", "you probably have", "you have this",
                           "as you have it", "the broken", "the failing", "before:"]

    func claims(sentence: String, before: String? = nil, question: String? = nil) -> [ResourcesClaim] {
        let text = Self.normalized(Self.unquoted(Self.swarmCode(sentence)))
        var kinds: [ResourcesClaim.Kind] = []
        var previous = before.map { Self.normalized(Self.unquoted($0)) }
        var question = question
        for (raw, stated) in Self.clauses(text) {
            defer {
                previous = raw
                question = nil
            }
            // "..., and it is ignored": the clause before says what "it" is.
            let pronoun = ["it ", "its ", "they ", "their ", "this ", "that ", "these ", "those "]
                .contains { raw.folded.hasPrefix($0) }
            // A short reply, or one that opens on "Yes," "No," or a pronoun, answers the question itself.
            let reply = pronoun || ["yes", "no", "nope", "yep", "correct", "right"].contains {
                raw.folded.hasPrefix($0 + ",") || raw.folded.hasPrefix($0 + " ")
            } || raw.split(separator: " ").count <= 8
            let condition = stated ?? (reply && Self.asksAboutLimits(question) ? question : nil)
                ?? (pronoun ? previous : nil)
            let scan = Scan(Clause(raw, condition: condition))
            // A goal ("To cap memory, set `mem_limit`") or an instruction states nothing, and neither does history
            // ("Before Compose V2, `deploy` was ignored").
            guard !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to "),
                  !Words.containsAny(Sentences.plain(raw + " " + (stated ?? "")), Self.history) else { continue }
            kinds += FactReader.statements(scan, condition: condition, stated: stated)
                .map { .statement($0.fact, says: $0.says) }
        }
        return kinds.map { ResourcesClaim(kind: $0, sentence: sentence) }
    }

    /// Words that put a clause in the past or in Compose v1.
    static let history = ["used to", "older", "before compose v2", "before v2", "pre-v2", "v1 days", "v1", "back then",
                          "previously", "originally", "historically", "in the past", "earlier versions",
                          "old versions", "older versions", "compose v1", "docker-compose v1", "back in"]

    /// Whether a short reply can lean on the question: its last sentence names no code outside resource limits
    /// ("Is `restart: always` ignored after a manual stop?" asks about `restart`, whatever else the question set).
    static func asksAboutLimits(_ question: String?) -> Bool {
        guard let question else { return false }
        let ask = Sentences.split(question.components(separatedBy: "\n")).last ?? question
        return Sentences.codeSpans(ask).allSatisfy(resourceCode)
    }

    static let resourceMarks = ["mem", "cpu", "swap", "limit", "reserv", "deploy.resources", "pids", "oom", "gpu",
                                "devices", "capabilities", "memory"]

    static func resourceCode(_ span: String) -> Bool {
        let code = span.lowercased()
        return resourceMarks.contains { code.contains($0) }
            || code.range(of: #"^['"]?[0-9][0-9.]*\s?[a-z]*['"]?$"#, options: .regularExpression) != nil
    }

    /// `docker stack deploy` in backticks reads as the words, so "only under `docker stack deploy`" is Swarm wording.
    static func swarmCode(_ sentence: String) -> String {
        ["docker stack deploy", "docker stack", "stack deploy", "docker swarm"].reduce(sentence) {
            $0.replacingOccurrences(of: "`" + $1 + "`", with: $1, options: .caseInsensitive)
        }
    }

    /// Negations that describe the setup, not the claim.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"), (", not ", "; not "),
                           (" rather than ", "; not "), (" instead of ", "; not "), ("no matter", "regardless of"),
                           (" while ", ", while "), ("no longer", "now not"), ("no-op", "noop")]

    /// "Only in Swarm mode", "requires Swarm", "Swarm-only": one word, `swarmonly`, so that the verb inside the phrase
    /// ("only apply in Swarm") does not read as the claim. A negated form says the opposite plainly.
    static let swarmWord = #"(?:a |the )?(?:docker )?swarm"#
    static let swarmRewrites: [(String, String)] = [
        (#"\b(?:is|are) ?n[o']t (?:just|only) (?:for|in|with|about) "# + swarmWord + #"\b(?: mode)?"#,
         "works without swarm"),
        (#"\b(?:does ?n[o']t|do ?n[o']t|did ?n[o']t|never) (?:require|need|depend on)s? "# + swarmWord
            + #"(?: mode)?\b"#, "works without swarm"),
        (#"\bswarm(?: mode)? (?:is ?n[o']t|is not|isn't) (?:required|needed|necessary)\b"#, "works without swarm"),
        (#"\bswarm(?: mode)? (?:is )?(?:required|needed|necessary)\b"#, "swarmonly"),
        (#"(?<!not )(?<!beyond )\bonly\b(?: [\w'-]+){0,6}? "#
            + #"(?:in|with|under|for|by|on|via|to|when using|when you use|when deploying to|inside) "#
            + #"(?:a |the )?(?:docker )?(?:swarm|stack deploy|docker stack deploy)\b"#
            + #"(?: mode| cluster| service| services| stack)?"#, "swarmonly"),
        (#"\b(?:require|requires|required|need|needs|needed|depend on|depends on)(?: [\w'-]+)? "# + swarmWord
            + #"(?: mode| cluster)?\b"#, "swarmonly"),
        (#"\bswarm[- ]only\b"#, "swarmonly")
    ]

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            let swarm = swarmRewrites.reduce(piece.text) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: [.regularExpression, .caseInsensitive])
            }
            return rewrites.reduce(swarm) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    static func clauses(_ text: String) -> [(String, String?)] {
        Sentences.clauses(text).map(splitCondition)
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ",
                                  "with ", "without ", "for ", "after ", "since ", "on ", "under ", "in "]

    /// "If both are set, Compose stops": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }
}
