# ComposeResourcesClaimKit

Ask a chat model how to cap a Compose service's memory and CPU, and the answer often repeats advice from the Compose
v1 days. "The `deploy:` section is ignored by `docker compose up`; it only applies in Swarm mode" (plain
`docker compose up` applies it). "Run with `--compatibility` to make the deploy limits work" (they work without it).
"If both are set, `deploy.resources.limits.memory` takes precedence over `mem_limit`" (different values stop Compose).
"A reservation guarantees that memory" (it sets nothing aside). "Setting a memory limit turns swap off" (the container
may use as much swap again). "`512Mi` works" (it is refused). "`cpu_shares: 512` caps it at half a CPU" (it is a
weight). Each of these sends someone after a fix for a problem they do not have, or leaves a container that keeps
dying with exit code 137.

ComposeResourcesClaimKit reads what an answer says about a Compose service's **resource limits** and checks each
claim against what Docker Compose 2.32.4 and Engine 27.4 actually did. It is part of the
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway) ecosystem of Swift packages
for checking LLM answers.

![Architecture](Screenshots/architecture.svg)

## What it checks

| Kind | Example | How it is judged |
| --- | --- | --- |
| General facts | "`deploy.resources` only applies in Swarm mode" | 29 measured facts: where limits apply, `--compatibility`, the `version:` line, both forms set, reservations, swap, units, `cpus`, `cpu_shares`, OOM kills, GPUs, `docker compose run` |
| The answer's own compose file | `mem_limit: 512Mi`, `cpus: '50%'`, `mem_limit: 1g` next to a `512M` deploy limit | what Compose or the Engine refused: different values in both forms, values it cannot read, `memswap_limit` below the limit or without one, a reservation above the limit, a limit under 6 MB, a device reservation without `capabilities:` |

Every rule comes from a measurement. `Scripts/oracle/resources.py` wrote 53 compose projects, ran
`docker compose config --format json` on each, then `docker compose create` (or `up -d` / `run -d` where the case
needed a running container) and read the container's `HostConfig` and `State` with `docker inspect`: `Memory`,
`MemoryReservation`, `MemorySwap`, `NanoCpus`, `CpuShares`, `CpuQuota`, `PidsLimit`, `DeviceRequests`, `OOMKilled`
and the exit code. Only the cached `swift:6.0` image was used (`pull_policy: never`), every project carried a run
token, and every one was taken down after its case. `Scripts/oracle/FACTS.md` is the fact sheet;
`Scripts/oracle/resources.json` the record. `ParityTests` asserts the measured values and checks the compose-file
reader against every case.

Some of what the measurements showed (Compose 2.32.4, Engine 27.4, cgroup v2, a 2-CPU 2 GB VM):

- **Plain `docker compose up`, `create` and `run` apply `deploy.resources.limits`** (memory, cpus, pids). No Swarm,
  no `--compatibility` (the flag only renames containers to `project_service_1`). The service-level keys
  (`mem_limit`, `cpus`, `pids_limit`, `mem_reservation`) work too, and the `version:` line (`2.4` or `3.8`) changes
  nothing: Compose only warns that it is obsolete.
- **Both forms set to different values stop Compose**: `can't set distinct values on 'mem_limit' and
  'deploy.resources.limits.memory'`. Neither wins. The same value in both is accepted.
- **A memory reservation sets nothing aside**: Docker records it as a soft limit (`MemoryReservation`), and a 64 GB
  reservation started on the 2 GB VM. `reservations.cpus` sets nothing at all on a single container. A reservation
  above the limit is refused at create.
- **A memory limit alone does not turn swap off**: `MemorySwap` is twice the limit. `memswap_limit` is memory plus
  swap (equal to the limit means no swap; below it is refused; without a memory limit it is refused; `-1` is
  unlimited).
- **Units**: `512m`, `512M`, `512MB`, `512mb`, `'512 MB'`, `0.5g`, `524288k` and `512MiB` all gave 536870912 bytes.
  `512Mi` (Kubernetes) is refused (`invalid suffix: 'mi'`), and so is a bare number under
  `deploy.resources.limits.memory` (`must be a string`). `cpus` takes `0.5` or `'0.5'`, not `'50%'` or `500m`.
- `cpus` above the host's CPU count is refused at create (not lowered to fit); a memory limit above the host's memory
  is accepted. Under 6 MB is refused. `cpu_shares` sets a weight, no quota.
- **Past its memory limit a container is killed** (`OOMKilled: true`, exit 137) with and without the default swap
  allowance. A GPU request under `deploy.resources.reservations.devices` reaches the container as a device request;
  without `capabilities:` Compose stops.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-resources-claim-kit.git", from: "1.0.0")
```

## Usage

```swift
import ComposeResourcesClaimKit

let checker = ResourcesClaimChecker()
let report = checker.check(answer, context: question)
switch report.verdict {
case .noClaims: break                       // nothing about resource limits that could be checked
case .verified: break                       // every claim holds
case .wrong: print(report.corrections)      // one sentence per mistake, saying what Compose and Docker do
}

// A conversation: a later turn that is not about limits itself keeps only a mistake stated again.
let ledger = ResourcesLedger()
let first = await ledger.review(firstAnswer, context: firstQuestion)
let later = await ledger.review(nextAnswer, context: nextQuestion)
print(later.repeatedCount, await ledger.statistics)
```

`ResourcesClaim.Kind` is `.statement(ResourcesFact, says:)` or `.fileProblem(ResourcesProblem)`; each
`ResourcesFinding` has a severity (`holds` / `wrong`) and, when wrong, the correction.

## How it reads an answer

- **Not a claim.** A deploy job, step or pipeline is CI talk: the bare word "deploy" is not the compose key (1.0.1).
  A clause in the past or in Compose v1 ("used to", "older", "before Compose V2", "in the v1 days") states nothing
  about today.
- **Gate.** A turn is read when it is about Compose (Docker or Compose words, a compose file, or keys only a compose
  file has, such as `mem_limit` and `deploy.resources`) and about resource limits. A turn whose answer names another
  tool with limits (Kubernetes, ECS, Nomad, the JVM, Node, systemd), or whose question does and says nothing of
  Compose, is read only in sentences that name Docker or Compose. Compose v1 and podman are not judged.
- **Swarm wording.** "Only applies in Swarm mode", "requires Swarm", "Swarm-only" and "only under `docker stack
  deploy`" become one word before reading, so the verb inside them ("applies") does not read as the claim; "doesn't
  require Swarm" and "is not only for Swarm" read the other way. A sentence that is about `docker stack deploy` itself
  is left alone.
- **Statements.** Each sentence is split into clauses; a clause needs a fact's subject (inline code counts), any words
  the fact also needs, and a polarity phrase. A negation just before the phrase turns it; any other negation, a hedge,
  an instruction or a goal states nothing. A phrase inside a longer one of the other kind belongs to the longer one
  ("only works with"). A clause that opens on "it" or "they" points back at the clause before; a short reply, or one
  that opens on "Yes,"/"No,", answers the question itself, unless the question's last sentence asks about code
  outside resource limits ("I set `mem_limit: 512m`. Is `restart: always` ignored?").
- **Code.** In a fenced compose file (a top-level `services:`), each service's keys are read as dotted paths and
  checked the way Compose and the Engine checked them, unless the line before the block warns against it. `cpus` above
  the host's CPU count depends on the host, so it is not flagged.

## Demo

![Demo output](Screenshots/demo-output.svg)

`swift run ComposeResourcesClaimDemo` runs one conversation: an `api` container keeps dying with exit code 137 and the
team wants caps without Swarm. The first answer is wrong four times (deploy limits said to need Swarm, `512Mi`,
`'50%'`, a memory limit said to turn swap off); its rewrite holds on three claims. A follow-up about a leftover
`mem_limit: 1g` and reservations is wrong three times and its rewrite holds on three. A last turn repeats the first
mistake and the ledger marks it. `swift run ComposeResourcesClaimDemo --set answers.json` prints each item's verdict
for an answer set.

## Quality gates

![Quality gates](Screenshots/quality-gates.svg)

- `swift build --build-tests`: 0 warnings, 0 errors (Swift 6.4.4).
- `swift test --enable-code-coverage --no-parallel`: 35 tests in 10 suites, 0 failures.
- `llvm-cov report`: 100.00% of lines (1009) and functions on all 16 library files (regions 98.91%).
- `swiftlint lint --strict`: 0 violations (SwiftLint 0.63.2).
- Parity: the compose-file reader finds a problem in exactly the 15 oracle cases Compose or the Engine refused (the
  16th, `cpus` above the VM's 2 CPUs, depends on the host and is left alone), and none in the other 37.
- Blind sets: four sets of 50 (30 correct, 10 wrong, 10 neighbouring-tool answers), each written by an agent that saw
  only `Scripts/oracle/FACTS.md`, never the code, and frozen (md5 recorded) before anything was measured.
  - Set 1 was the tuning set (at the first build: 1 of 30 correct flagged, 7 of 10 caught, 0 of 10 neighbours read).
  - **Sets 2 and 3, held back and measured once on the first release candidate: set 2 flagged 3 of 30 correct, caught
    7 of 10, read 0 of 10; set 3 (terse replies) flagged 0, caught 3, read 0.** Both were then used for fixes.
  - **Set 4, written after those fixes and measured once on the second candidate: 2 of 30 correct flagged, 4 of 10
    caught, 0 of 10 read.** Its two false flags were fixed before tagging (a compose file shown as "your service
    probably looks like this", and a short reply reading its subject from the question); its misses were left alone.
  - On the released tree (`BlindTests`): 0 of 120 correct answers flagged; 10, 9, 9 and 4 of 10 wrong answers
    caught; 0 of 40 neighbours read. Set 4's 4 of 10 is the honest recall figure for answers the reader never saw.
- Plain words and neighbours (`AdjacentTests`): Kubernetes, ECS, the JVM, Node, systemd, Nomad, `ulimits`,
  `shm_size`, `docker stack deploy`, and Compose sentences using "deploy", "limit" or "reserve" for other things read
  nothing wrong; `docker run` flags read only what holds.
- Cross-kit: built from the demo's released versions, 23 sibling kits (every Docker and Compose kit, plus YAML, unit
  and arithmetic) flag 0 of this kit's 120 correct answers; this kit reads 15 of the 2073 answers in the siblings'
  blind sets (14 OOM-kill statements in ComposeStopClaimKit's sets and one deploy statement, all of which hold) and
  flags none.
- Linux: `swift:6.0` container: 0 diagnostics, 35 tests pass, demo output byte-identical to macOS (md5 `5e33244a...`).
- **Set 5, written after the 1.0.1 fix (with history sentences, two-topic questions and CI "deploy" talk asked for)
  and measured once on the released 1.0.1 tag: 1 of 30 correct flagged, 3 of 10 caught, 0 of 10 neighbours read.**
  Not tuned on. The flagged answer is history the rule does not know ("Years ago the `deploy` section only meant
  something to Swarm, but today a plain `docker compose up` ... puts the caps on"); it is the next patch's first item.

## Limits

- Recall is lower than precision on purpose: a sentence the reader cannot tie to one fact and one polarity is left
  alone. Terse replies that never name the key ("Skipped.", "Half a core.") are mostly missed.
- Not measured, so not judged: Swarm (`docker stack deploy`) and its other `deploy` keys (`placement`,
  `update_config`, `restart_policy`; `replicas` with ports is ComposePublishClaimKit's), Compose v1, podman,
  Kubernetes, how fast a capped container runs, swap on a host with swap enabled, GPUs on a host that has one,
  `ulimits`, `shm_size`, `blkio`.
- The VM had 2 CPUs and 2 GB: the facts about the host's limits are stated without the numbers, and `cpus` above the
  host is never flagged in a compose file, because the kit does not know the reader's host.
- Numbers in prose are not converted (an answer saying `memswap_limit: 1g` gives "1g of swap" is not caught unless it
  also says how `memswap_limit` counts).

## Changes

- **1.0.1** (2026-12-20). A probe of the released 1.0.0 with ordinary Docker talk flagged 7 of 13 correct answers:
  a deploy job or step ("The deploy didn't work because the container ran out of memory"), history ("Before Compose
  V2, `deploy.resources` was ignored by `docker-compose up`"), and short replies to a question that names a limit key
  but asks about another ("I set `mem_limit: 512m`. Is `restart: always` ignored after a manual stop?" / "Yes, it is
  ignored after a manual stop."). 1.0.1 needs a compose form of `deploy` (`deploy:`, `deploy.resources`, "deploy
  section/key/limits"), skips clauses about the past or Compose v1, and lets a short reply lean on the question only
  when the question's last sentence names no code outside resource limits. The 13 sentences are in `AdjacentTests`.
  Blind sets 1-4 and the demo output are unchanged. A fifth blind set, measured once on the 1.0.1 tag, flagged 1 of
  30 correct answers (history worded as "Years ago ..."), still open.
- **1.0.0** (2026-12-20). First release.

## License

MIT
