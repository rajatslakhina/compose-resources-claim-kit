import Testing
@testable import ComposeResourcesClaimKit

/// The reader's verdict on each compose file the oracle ran, against what Compose and the Engine did with it.
struct ParityTests {
    /// Refused only because the VM had 2 CPUs: the kit does not know the host, so it stays silent.
    static let hostDependent: Set<String> = ["cpusAboveHost"]

    @Test func everyRefusalIsFoundAndNothingElse() throws {
        let cases = try Oracle.load()
        #expect(cases.count == 53)
        var refused = 0
        for (name, entry) in cases where !Self.hostDependent.contains(name) {
            let failed = entry.config.exit != 0 || (entry.create?.exit ?? 0) != 0
            if failed { refused += 1 }
            #expect(problems(entry.file).isEmpty != failed, "\(name): \(problems(entry.file))")
        }
        #expect(refused == 15)
    }

    @Test func measuredValuesMatchTheFacts() throws {
        let cases = try Oracle.load()
        func host(_ name: String) throws -> Oracle.Host { try #require(cases[name]?.inspect).host }
        // Facts 1-3: the deploy keys, `--compatibility`, `run`, `up` and the service-level keys all reach the container.
        for name in ["deployLimits", "deployLimitsUp", "deployLimitsRun", "compatibility", "serviceKeys",
                     "versionLineDeploy", "versionLineServiceKeys"] {
            #expect(try host(name).Memory == 536_870_912, "\(name)")
            #expect(try host(name).NanoCpus == 500_000_000, "\(name)")
        }
        #expect(try host("deployLimits").PidsLimit == 100)
        // Facts 7-9: reservations.
        #expect(try host("reservationsMemory").MemoryReservation == 268_435_456)
        #expect(try host("reservationAboveHost").MemoryReservation == 68_719_476_736)
        let cpuReservation = try host("reservationsCpus")
        #expect(cpuReservation.NanoCpus == 0 && cpuReservation.CpuShares == 0 && cpuReservation.CpuQuota == 0)
        // Facts 11-14: swap.
        #expect(try host("swapDefault").MemorySwap == 2 * 536_870_912)
        #expect(try host("swapEqual").MemorySwap == 536_870_912)
        #expect(try host("swapUnlimited").MemorySwap == -1)
        // Fact 23: `cpu_shares` sets no cap.
        let shares = try host("cpuShares")
        #expect(shares.CpuShares == 512 && shares.NanoCpus == 0 && shares.CpuQuota == 0)
        // Fact 24: past the limit the container is killed.
        for name in ["oomNoSwap", "oomDefaultSwap", "oomDeployLimit"] {
            let state = try #require(cases[name]?.inspect).state
            #expect(state.OOMKilled && state.ExitCode == 137, "\(name)")
        }
        // Fact 22: a limit above the host's memory is accepted.
        #expect(try host("memoryAboveHost").Memory == 68_719_476_736)
    }

    @Test func memoryUnitsMatchTheOracle() throws {
        let cases = try Oracle.load()
        for (name, entry) in cases where name.hasPrefix("unit") || name.hasPrefix("serviceUnit") {
            let value = entry.file.components(separatedBy: "\n")
                .first { $0.contains("memory:") || $0.contains("mem_limit:") }
                .map { $0.components(separatedBy: ":").dropFirst().joined(separator: ":").trimmed } ?? ""
            let accepted = entry.config.exit == 0
            if accepted, let memory = entry.inspect?.host.Memory {
                #expect(Units.bytes(value) == memory, "\(name)")
            }
        }
        #expect(Units.bytes("512Mi") == nil)
        #expect(Units.bytes("512MiB") == 536_870_912)
        #expect(Units.bytes("'512 MB'") == 536_870_912)
        #expect(Units.bytes("0.5g") == 536_870_912)
        #expect(Units.bytes("abc") == nil)
        #expect(Units.cpus("'0.5'") == 0.5)
        #expect(Units.cpus("50%") == nil)
        #expect(Units.isBareNumber("536870912"))
        #expect(!Units.isBareNumber("'536870912'"))
        #expect(!Units.isBareNumber(""))
    }
}
