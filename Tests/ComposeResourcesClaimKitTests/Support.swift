import Testing
import Foundation
@testable import ComposeResourcesClaimKit

let checker = ResourcesClaimChecker()

/// A question that puts a turn on Compose resource limits.
let limitsQuestion = "How do I limit memory and CPU for a service in Docker Compose?"

func verdict(_ answer: String, context: String = limitsQuestion) -> ResourcesReport.Verdict {
    checker.check(answer, context: context).verdict
}

func kinds(_ answer: String, context: String = limitsQuestion) -> [ResourcesClaim.Kind] {
    checker.claims(in: answer, context: context).map(\.kind)
}

func problems(_ yaml: String) -> [ResourcesProblem] {
    ResourcesFileReader.problems(AnswerBlock(kind: .code(info: "yaml"), lines: yaml.components(separatedBy: "\n")))
}

/// Answer sets written by an agent that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
enum Blind {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func report(_ item: Item) -> ResourcesReport {
        checker.check(item.answer, context: item.question)
    }
}

/// The oracle's recorded cases (`Scripts/oracle/resources.json`).
enum Oracle {
    struct File: Decodable {
        let compose: String
        let engine: String
        let cases: [String: Case]
    }

    struct Case: Decodable {
        let file: String
        let flags: [String]
        let action: String
        let config: Step
        let create: Step?
        let inspect: Inspect?
    }

    struct Step: Decodable {
        let exit: Int
        let error: String
    }

    struct Inspect: Decodable {
        let host: Host
        let state: State
    }

    struct Host: Decodable {
        // swiftlint:disable identifier_name
        let Memory: Int
        let MemoryReservation: Int
        let MemorySwap: Int
        let NanoCpus: Int
        let CpuShares: Int
        let CpuQuota: Int
        let PidsLimit: Int?
        // swiftlint:enable identifier_name
    }

    struct State: Decodable {
        // swiftlint:disable identifier_name
        let OOMKilled: Bool
        let ExitCode: Int
        // swiftlint:enable identifier_name
    }

    static func load() throws -> [String: Case] {
        guard let url = Bundle.module.url(forResource: "resources", withExtension: "json",
                                          subdirectory: "Oracle") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        #expect(file.compose == "2.32.4")
        #expect(file.engine == "27.4.0")
        return file.cases
    }
}
