/// One general thing Compose 2.32.4 and Engine 27.4 do or do not do with a service's resource limits, measured with
/// `docker compose config`, `create`/`up`/`run` and `docker inspect`. A claim says it happens (`true`) or not; it
/// holds when that matches what was measured. "The service-level keys" are `mem_limit`, `memswap_limit`,
/// `mem_reservation`, `cpus`, `pids_limit`; "the deploy keys" are those under `deploy.resources`.
public enum ResourcesFact: String, Sendable, Hashable, CaseIterable {
    /// Plain `docker compose up` applies `deploy.resources.limits` (memory, cpus, pids), without Swarm.
    case deployLimitsApplied
    /// The `--compatibility` flag is needed for the deploy limits to apply.
    case compatibilityNeeded
    /// The service-level keys (`mem_limit`, `cpus`, `pids_limit`, `mem_reservation`) are applied.
    case serviceKeysApplied
    /// The `version:` line (2.x or 3.x) decides which limit keys work.
    case versionMatters
    /// A service-level key and its deploy twin set to different values stop Compose; neither wins.
    case distinctValuesStop
    /// The same value in both places is accepted.
    case sameValuesAccepted
    /// A memory reservation sets memory aside for the container, or guarantees it.
    case reservationSetsAside
    /// A reservation larger than the host's memory is refused.
    case reservationCheckedAgainstHost
    /// `reservations.cpus` gives the container CPU shares, a quota or a CPU count.
    case cpuReservationApplied
    /// A memory reservation above the memory limit stops the container from being created.
    case reservationAboveLimitStops
    /// With a memory limit and no `memswap_limit`, the container may use as much swap again as its limit.
    case swapDoubleByDefault
    /// `memswap_limit` is memory plus swap (equal to the limit means no swap; below it is refused).
    case memswapIsTotal
    /// `memswap_limit` without any memory limit is refused.
    case memswapNeedsMemoryLimit
    /// `memswap_limit: -1` means unlimited swap.
    case memswapMinusOneUnlimited
    /// `deploy.resources.limits.memory` takes a bare number of bytes.
    case deployMemoryBareNumber
    /// Kubernetes suffixes (`512Mi`, `1Gi`) are accepted.
    case kubernetesSuffixesAccepted
    /// `MB`/`M` mean powers of ten (512 MB = 512,000,000 bytes).
    case megabyteDecimal
    /// Memory units are case-insensitive (`512m` = `512M` = `512MB` = `512mb`).
    case unitsCaseInsensitive
    /// `cpus: 0.5` caps the container at half a CPU.
    case cpusFractionCaps
    /// `cpus` must be written as a quoted string.
    case cpusMustBeString
    /// `cpus` takes a percentage (`50%`) or Kubernetes millicores (`500m`).
    case cpusPercentOrMillicores
    /// `cpus` above the host's CPU count is refused, not lowered to fit.
    case cpusAboveHostRefused
    /// A memory limit below 6 MB is refused.
    case memoryMinimum
    /// A memory limit above the host's memory is accepted, and the container runs.
    case memoryAboveHostAccepted
    /// `cpu_shares` caps how much CPU the container uses.
    case cpuSharesCap
    /// A container past its memory limit is killed (OOMKilled, exit 137), not slowed down.
    case oomKilled
    /// A GPU request under `deploy.resources.reservations.devices` is passed to the container by plain Compose.
    case gpuReservationApplied
    /// A device reservation needs `capabilities:`.
    case gpuCapabilitiesRequired
    /// `docker compose run` applies the service's limits too.
    case runAppliesLimits

    /// What was measured.
    public var truth: Bool {
        switch self {
        case .compatibilityNeeded, .versionMatters, .reservationSetsAside, .reservationCheckedAgainstHost,
             .cpuReservationApplied, .deployMemoryBareNumber, .kubernetesSuffixesAccepted, .megabyteDecimal,
             .cpusMustBeString, .cpusPercentOrMillicores, .cpuSharesCap:
            false
        default:
            true
        }
    }
}
