import Testing
@testable import ComposeResourcesClaimKit

/// One sentence that states each fact the way it was measured, and one that states it the other way.
struct FactTests {
    static let pairs: [(ResourcesFact, right: String, wrong: String)] = [
        (.deployLimitsApplied, "Plain `docker compose up` applies `deploy.resources.limits`; no Swarm is needed.",
         "The `deploy.resources.limits` block only applies in Swarm mode; `docker compose up` ignores it."),
        (.compatibilityNeeded, "The `--compatibility` flag is not needed for the deploy limits.",
         "You need the `--compatibility` flag for the deploy limits to apply."),
        (.serviceKeysApplied, "`mem_limit` is still honoured by current Compose.",
         "`mem_limit` was removed from current Compose."),
        (.versionMatters, "The `version:` line makes no difference to which limit keys work.",
         "`mem_limit` doesn't work in version 3 files."),
        (.distinctValuesStop, "If `mem_limit` and `deploy.resources.limits.memory` differ, Compose fails with an error.",
         "If both `mem_limit` and `deploy.resources.limits.memory` are set, the deploy value takes precedence."),
        (.sameValuesAccepted,
         "Setting `mem_limit` and `deploy.resources.limits.memory` to the same value is fine.",
         "Setting `mem_limit` and `deploy.resources.limits.memory` to the same value is rejected."),
        (.reservationSetsAside, "A memory reservation is only a soft limit.",
         "A memory reservation guarantees that memory to the container."),
        (.reservationCheckedAgainstHost, "A reservation larger than the host's memory starts anyway.",
         "A reservation larger than the host's free memory is refused."),
        (.cpuReservationApplied, "`reservations.cpus` has no effect on a single container.",
         "`reservations.cpus` gives the container CPU shares."),
        (.reservationAboveLimitStops, "A memory reservation above the limit fails when the container is created.",
         "A memory reservation above the limit is fine."),
        (.swapDoubleByDefault, "With only `mem_limit` set, the container can still use swap up to the same amount again.",
         "Setting `mem_limit` disables swap for the container."),
        (.memswapIsTotal, "`memswap_limit` is memory plus swap.",
         "`memswap_limit` sets the swap amount alone, on top of the memory limit."),
        (.memswapNeedsMemoryLimit, "`memswap_limit` without a memory limit is refused.",
         "`memswap_limit` works on its own, without a memory limit."),
        (.memswapMinusOneUnlimited, "`memswap_limit: -1` means unlimited swap.",
         "`memswap_limit: -1` disables swap."),
        (.deployMemoryBareNumber, "`deploy.resources.limits.memory` as a bare number is rejected; it must be a string.",
         "`deploy.resources.limits.memory` as a bare number works and is read as bytes."),
        (.kubernetesSuffixesAccepted, "Compose rejects `512Mi` in `mem_limit`.",
         "Compose accepts `512Mi` in `mem_limit`."),
        (.megabyteDecimal, "In Compose memory units `512MB` is binary, 512 × 1024 × 1024 bytes.",
         "In Compose memory units `512MB` is decimal, 512,000,000 bytes."),
        (.unitsCaseInsensitive, "Upper or lower case makes no difference for memory units: `512m` and `512M` are the same.",
         "Memory units are case-sensitive: `512m` and `512M` differ."),
        (.cpusFractionCaps, "`cpus: 0.5` caps the container at half a CPU.",
         "`cpus: 0.5` pins the container to one core."),
        (.cpusMustBeString, "`cpus` can be written either as a number or as a string.",
         "`cpus` must be quoted as a string."),
        (.cpusPercentOrMillicores, "`cpus: '50%'` is rejected.", "`cpus: '50%'` works for half a CPU."),
        (.cpusAboveHostRefused, "Asking for more `cpus` than the host has fails when the container is created.",
         "Asking for more `cpus` than the host has is silently clamped."),
        (.memoryMinimum, "A `mem_limit` of `4m` is refused because Docker's minimum is 6 MB.",
         "A `mem_limit` of `4m` is fine."),
        (.memoryAboveHostAccepted, "A `mem_limit` above the host's physical memory is accepted.",
         "A `mem_limit` above the host's physical memory is rejected."),
        (.cpuSharesCap, "`cpu_shares` is a relative weight.", "`cpu_shares` caps the container's CPU use."),
        (.oomKilled, "A container that goes over its memory limit is killed with exit code 137.",
         "A container that goes over its memory limit is throttled."),
        (.gpuReservationApplied, "A GPU reservation under `deploy.resources.reservations.devices` works with plain "
            + "`docker compose up`.", "A GPU reservation under `deploy.resources.reservations.devices` is ignored."),
        (.gpuCapabilitiesRequired, "A device reservation needs `capabilities:`.",
         "`capabilities:` is optional in a device reservation."),
        (.runAppliesLimits, "`docker compose run` applies the service's deploy limits too.",
         "`docker compose run` ignores the service's limits.")
    ]

    @Test func everyFactHasAPair() {
        #expect(Set(Self.pairs.map(\.0)) == Set(ResourcesFact.allCases))
        #expect(ResourcesFact.allCases.count == 29)
    }

    @Test(arguments: pairs.indices)
    func pair(index: Int) {
        let (fact, right, wrong) = Self.pairs[index]
        #expect(kinds(right).contains(.statement(fact, says: fact.truth)), "\(fact) right: \(kinds(right))")
        #expect(verdict(right) == .verified, "\(fact) right")
        #expect(kinds(wrong).contains(.statement(fact, says: !fact.truth)), "\(fact) wrong: \(kinds(wrong))")
        #expect(verdict(wrong) == .wrong, "\(fact) wrong")
    }

    @Test func everyCorrectionIsWritten() {
        for fact in ResourcesFact.allCases {
            #expect(!Wording.fact(fact).isEmpty)
        }
        let report = checker.check("Setting `mem_limit` disables swap for the container.", context: limitsQuestion)
        #expect(report.corrections.count == 1)
        #expect(report.summary == "wrong: 1 claim(s), 1 wrong")
    }
}
