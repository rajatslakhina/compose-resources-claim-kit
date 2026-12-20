/// The sentences the kit writes for a wrong claim.
enum Wording {
    static func fact(_ fact: ResourcesFact) -> String {
        switch fact {
        case .deployLimitsApplied:
            "Plain `docker compose up` applies `deploy.resources.limits` (memory, cpus, pids) to the container; no "
                + "Swarm and no extra flag needed (Compose 2.32.4)."
        case .compatibilityNeeded:
            "`--compatibility` is not needed: the deploy limits apply without it. The flag only changes container "
                + "names to the old `project_service_1` form."
        case .serviceKeysApplied:
            "`mem_limit`, `cpus`, `pids_limit` and `mem_reservation` still work in current Compose; they were not "
                + "removed."
        case .versionMatters:
            "The `version:` line makes no difference: with `2.4` or `3.8` both the service-level keys and "
                + "`deploy.resources` are applied, and Compose only warns that `version` is obsolete."
        case .distinctValuesStop, .sameValuesAccepted:
            "A service-level key and its `deploy.resources` twin may hold the same value, but different values stop "
                + "Compose (\"can't set distinct values on 'mem_limit' and 'deploy.resources.limits.memory'\"); "
                + "neither one wins."
        case .reservationSetsAside, .reservationCheckedAgainstHost:
            "A memory reservation sets nothing aside and is not checked against the host: Docker records it only as "
                + "a soft limit, and a 64 GB reservation started on a 2 GB machine."
        case .cpuReservationApplied:
            "`reservations.cpus` changes nothing on a single container: no CPU shares, quota or CPU count is set."
        default:
            swap(fact)
        }
    }

    static func swap(_ fact: ResourcesFact) -> String {
        switch fact {
        case .reservationAboveLimitStops:
            "A memory reservation above the memory limit stops the container from being created (\"Minimum memory "
                + "limit can not be less than memory reservation limit\")."
        case .swapDoubleByDefault:
            "A memory limit alone does not turn swap off: without `memswap_limit` the container may use as much swap "
                + "again as its limit (Docker sets memory plus swap to twice the limit)."
        case .memswapIsTotal:
            "`memswap_limit` is memory plus swap, not swap alone: equal to the memory limit means no swap, and a value "
                + "below the memory limit is refused."
        case .memswapNeedsMemoryLimit:
            "`memswap_limit` needs a memory limit (`mem_limit` or `deploy.resources.limits.memory`); on its own it is "
                + "refused (\"You should always set the Memory limit when using Memoryswap limit\")."
        case .memswapMinusOneUnlimited:
            "`memswap_limit: -1` means unlimited swap."
        case .deployMemoryBareNumber:
            "`deploy.resources.limits.memory` must be a string such as `512M`; a bare number is refused (\"must be a "
                + "string\"). `mem_limit` does take a bare number of bytes."
        case .kubernetesSuffixesAccepted:
            "Kubernetes suffixes are refused: `512Mi` fails with \"invalid suffix: 'mi'\". Write `512m`, `512M` or "
                + "`512MiB`."
        case .megabyteDecimal, .unitsCaseInsensitive:
            "Memory units are case-insensitive and binary: `512m`, `512M`, `512MB` and `512mb` are all 536870912 "
                + "bytes (512 × 1024 × 1024)."
        default:
            cpu(fact)
        }
    }

    static func cpu(_ fact: ResourcesFact) -> String {
        switch fact {
        case .cpusFractionCaps, .cpusMustBeString:
            "`cpus: 0.5` caps the container at half a CPU, written as a number or as a quoted string."
        case .cpusPercentOrMillicores:
            "`cpus` takes a plain number: `'50%'` and Kubernetes millicores such as `500m` are refused. Write `0.5`."
        case .cpusAboveHostRefused:
            "`cpus` above the host's CPU count is refused when the container is created (\"Range of CPUs is from 0.01 "
                + "to ...\"); it is not lowered to fit."
        case .memoryMinimum:
            "A memory limit below 6 MB is refused (\"Minimum memory limit allowed is 6MB\")."
        case .memoryAboveHostAccepted:
            "A memory limit above the host's memory is accepted without a word, and the container runs."
        case .cpuSharesCap:
            "`cpu_shares` is a relative weight, not a cap; it sets no quota and no CPU count. Use `cpus` (or "
                + "`cpu_quota` with `cpu_period`) to cap."
        case .oomKilled:
            "A container that goes past its memory limit is killed (OOMKilled, exit code 137); it is not slowed down "
                + "or paused."
        case .gpuReservationApplied, .gpuCapabilitiesRequired:
            "A GPU request under `deploy.resources.reservations.devices` is passed to the container by plain "
                + "`docker compose`, and it needs `capabilities:` (without it Compose stops)."
        default:
            "`docker compose run` applies the service's limits too."
        }
    }

    static func problem(_ problem: ResourcesProblem) -> String {
        switch problem {
        case let .distinctValues(key, deployKey):
            "`\(key)` and `\(deployKey)` hold different values; Compose stops with \"can't set distinct values\". "
                + "Keep one of them."
        case let .invalidValue(key, value):
            "`\(key): \(value)` is refused. " + invalidReason(key, value)
        case .swapBelowLimit:
            fact(.memswapIsTotal)
        case .swapWithoutLimit:
            fact(.memswapNeedsMemoryLimit)
        case .reservationAboveLimit:
            fact(.reservationAboveLimitStops)
        case .memoryBelowMinimum:
            fact(.memoryMinimum)
        case .deviceWithoutCapabilities:
            "A device reservation needs `capabilities:` (for a GPU, `capabilities: [gpu]`); without it Compose stops."
        }
    }

    static func invalidReason(_ key: String, _ value: String) -> String {
        if ResourcesFileReader.cpuKeys.contains(key) { return fact(.cpusPercentOrMillicores) }
        if key.hasPrefix("deploy."), Units.isBareNumber(value) { return fact(.deployMemoryBareNumber) }
        if ResourcesFileReader.memoryKeys.contains(key) { return fact(.kubernetesSuffixesAccepted) }
        return "It must be a whole number."
    }

    /// The code line a file problem rests on.
    static func line(_ problem: ResourcesProblem) -> String {
        switch problem {
        case let .distinctValues(key, deployKey): "\(key) and \(deployKey) differ"
        case let .invalidValue(key, value): "\(key): \(value)"
        case .swapBelowLimit: "memswap_limit below the memory limit"
        case .swapWithoutLimit: "memswap_limit without a memory limit"
        case .reservationAboveLimit: "memory reservation above the limit"
        case .memoryBelowMinimum: "memory limit below 6 MB"
        case .deviceWithoutCapabilities: "devices: without capabilities:"
        }
    }
}
