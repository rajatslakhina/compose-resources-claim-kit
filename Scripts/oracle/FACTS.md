# What Compose 2.32.4 and Engine 27.4 do with resource limits

Measured on 2026-12-20 (Docker Compose 2.32.4, Engine 27.4.0 on colima, macOS; the VM had 2 CPUs and about 2 GB of
memory, cgroup v2). `resources.py` writes one fresh project per case (the cached `swift:6.0` image,
`pull_policy: never`, a run token in every project name, `PATH` and `HOME` only), runs
`docker compose config --format json`, then `docker compose create` (or `up -d`, or `run -d`, where the case needs
it), and reads the container's `HostConfig` and `State` with `docker inspect`. It writes `resources.json`; the case
names below are its keys. "The service-level keys" are `mem_limit`, `memswap_limit`, `mem_reservation`, `cpus`,
`pids_limit`; "the deploy keys" are `deploy.resources.limits.{memory,cpus,pids}` and
`deploy.resources.reservations.{memory,cpus,devices}`.

| # | Fact | Measured | Cases |
|---|------|----------|-------|
| 1 | Plain `docker compose up` (and `create`) **applies** `deploy.resources.limits` (memory, cpus, pids) to the container. No Swarm, no `docker stack deploy`, no extra flag. | true | `deployLimits`, `deployLimitsUp` |
| 2 | The `--compatibility` flag is **not** needed for that: the container gets the same limits with or without it (the flag only changes container names to `project_service_1`). | true | `deployLimits`, `compatibility` |
| 3 | The service-level keys `mem_limit`, `cpus`, `pids_limit`, `mem_reservation` **are** applied by current Compose too; they were not removed. | true | `serviceKeys` |
| 4 | The `version:` line makes **no** difference: with `version: '2.4'` or `version: '3.8'` both the service-level keys and the deploy keys are applied (Compose only warns that `version` is obsolete). | true | `versionTwo`, `versionLineServiceKeys`, `versionLineDeploy` |
| 5 | Setting a service-level key and its deploy twin to **different** values stops Compose (`can't set distinct values on 'mem_limit' and 'deploy.resources.limits.memory'`, exit 15). Neither one wins. Same for `cpus`, `pids_limit` and `mem_reservation`. | true | `bothDifferentMemory`, `bothDifferentCpus`, `bothDifferentPids`, `bothDifferentReservation` |
| 6 | The **same** value in both places is accepted. | true | `bothSameMemory` |
| 7 | A memory reservation (`reservations.memory` or `mem_reservation`) does **not** set memory aside or guarantee it: Docker records it only as a soft limit (`MemoryReservation`). | true | `reservationsMemory`, `reservationAboveHost` |
| 8 | A reservation larger than the host's memory is **not** checked: a 64 GB reservation on a 2 GB VM created and started. | true | `reservationAboveHost` |
| 9 | `reservations.cpus` changes **nothing** on a single container: no CPU shares, quota or CPU count is set. | true | `reservationsCpus` |
| 10 | A memory reservation above the memory limit stops `create` (`Minimum memory limit can not be less than memory reservation limit`). | true | `reservationAboveLimit` |
| 11 | With a memory limit and no `memswap_limit`, the container may use **as much swap again** as its limit: `MemorySwap` is twice the limit. A memory limit alone does **not** turn swap off. | true | `swapDefault`, `deployLimits` |
| 12 | `memswap_limit` is memory **plus** swap, not swap alone: equal to the memory limit means no swap at all, and a value below the memory limit is refused (`Minimum memoryswap limit should be larger than memory limit`). | true | `swapEqual`, `swapBelowMemory` |
| 13 | `memswap_limit` without any memory limit is refused (`You should always set the Memory limit when using Memoryswap limit`); a `deploy.resources.limits.memory` counts as the memory limit. | true | `swapWithoutMemory`, `swapWithDeployLimit` |
| 14 | `memswap_limit: -1` means unlimited swap. | true | `swapUnlimited` |
| 15 | `deploy.resources.limits.memory` must be a **string**: a bare number such as `536870912` is refused (`must be a string`). (`mem_limit` takes a bare number of bytes.) | true | `unitBare`, `unitBareSmall`, `serviceUnitBare` |
| 16 | Kubernetes suffixes are refused: `512Mi` fails (`invalid suffix: 'mi'`), in `mem_limit` and in the deploy keys. (`512MiB`, with the `B`, is accepted and means the same as `512m`.) | true | `unitMi`, `serviceUnitMi`, `unitMiB` |
| 17 | Memory units are case-insensitive and binary: `512m`, `512M`, `512MB`, `512mb`, `'512 MB'`, `0.5g` and `524288k` all gave 536870912 bytes (512 × 1024 × 1024); `1gb` gave 1073741824. | true | `unitLowerM`, `unitUpperM`, `unitMB`, `unitLowerMb`, `unitSpaced`, `unitFractionG`, `unitK`, `unitGb`, `serviceUnitMB` |
| 18 | `cpus: 0.5` caps the container at half a CPU (`NanoCpus` 500000000), written as a number or as a quoted string. | true | `cpusNumber`, `cpusString`, `serviceKeys` |
| 19 | `cpus` takes a plain number only: `'50%'` and Kubernetes millicores `500m` are refused (`strconv.ParseFloat`). | true | `cpusPercent`, `cpusMillicores` |
| 20 | `cpus` above the host's CPU count is refused when the container is created (`Range of CPUs is from 0.01 to 2.00, as there are only 2 CPUs available`); it is not lowered to fit. | true | `cpusAboveHost` |
| 21 | A memory limit below 6 MB is refused (`Minimum memory limit allowed is 6MB`). | true | `memoryTiny` |
| 22 | A memory limit **above** the host's memory is accepted without a word, and the container runs. | true | `memoryAboveHost`, `limitAboveHostRuns` |
| 23 | `cpu_shares` is **not** a cap: it sets only a relative weight (`CpuShares`), with no CPU quota or CPU count. (`cpu_quota` with `cpu_period` is a cap.) | true | `cpuShares`, `cpuQuota` |
| 24 | A container that goes past its memory limit is **killed** (`OOMKilled: true`, exit code 137), with or without the default swap allowance and for `mem_limit` and the deploy limit alike. It is not slowed down or paused. | true | `oomNoSwap`, `oomDefaultSwap`, `oomDeployLimit` |
| 25 | A GPU request under `deploy.resources.reservations.devices` (`driver: nvidia`, `count: 1`, `capabilities: [gpu]`) **is** passed to the container by plain `docker compose` (it shows as a device request). | true | `gpuReservation` |
| 26 | A device reservation needs `capabilities:`; without it Compose stops (validation error). | true | `gpuNoCapabilities` |
| 27 | `docker compose run` applies the service's deploy limits too. | true | `deployLimitsRun` |

Not measured, so the kit stays silent: Swarm (`docker stack deploy`) and its other `deploy` keys (`placement`,
`update_config`, `restart_policy`, `replicas`; `replicas` with ports is ComposePublishClaimKit's), Compose v1
(`docker-compose` 1.x), podman, Kubernetes, how fast a capped container runs, what happens with swap on a host that
has swap enabled (the VM had none in use), GPUs on a host that has one, `ulimits`, `shm_size`, `blkio`.
