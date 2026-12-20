#!/usr/bin/env python3
"""Oracle for ComposeResourcesClaimKit: for each case it writes a fresh compose project, runs
`docker compose config --format json`, then `docker compose create` (or `up`/`run` where the case needs a running
container) and reads the container's `HostConfig` with `docker inspect`. Only the cached `swift:6.0` image is used
(`pull_policy: never`); every project carries a run token and is taken down after its case."""
import json, os, re, subprocess, sys, tempfile, time, uuid

TOKEN = "res" + uuid.uuid4().hex[:6]
BASE = os.path.realpath(tempfile.mkdtemp(prefix="resources-oracle-"))
ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
if "DOCKER_HOST" in os.environ:
    ENV["DOCKER_HOST"] = os.environ["DOCKER_HOST"]
IMAGE = "swift:6.0"
FIELDS = ["Memory", "MemoryReservation", "MemorySwap", "NanoCpus", "CpuShares", "CpuQuota", "CpuPeriod",
          "PidsLimit", "DeviceRequests"]


def run(args, cwd, timeout=120):
    result = subprocess.run(args, cwd=cwd, env=ENV, capture_output=True, text=True, timeout=timeout)
    return result.returncode, result.stdout, result.stderr


def clean(text):
    text = re.sub(r'^time="[^"]*" level=(\w+) msg=', r"\1: ", text)
    return text.replace(BASE + "/", "").replace(TOKEN, "")


def first_error(stderr):
    lines = [line.strip() for line in stderr.splitlines() if line.strip()]
    errors = [line for line in lines if "rror" in line or "invalid" in line.lower() or "must" in line.lower()
              or "can not" in line.lower() or "cannot" in line.lower() or "minimum" in line.lower()
              or "range of" in line.lower()]
    return clean(errors[-1] if errors else (lines[-1] if lines else ""))


def project(name, service_yaml, top=""):
    root = os.path.join(BASE, name + TOKEN)
    os.makedirs(root, exist_ok=True)
    with open(os.path.join(root, "compose.yaml"), "w") as handle:
        handle.write(top + "services:\n  s:\n    image: " + IMAGE + "\n    pull_policy: never\n" + service_yaml)
    return root, name.lower() + TOKEN


def config(root, extra=()):
    code, out, err = run(["docker", "compose", *extra, "config", "--format", "json"], root)
    if code != 0:
        return code, None, first_error(err), []
    svc = json.loads(out)["services"]["s"]
    keep = {k: svc.get(k) for k in ["mem_limit", "memswap_limit", "mem_reservation", "cpus", "pids_limit",
                                    "cpu_shares", "cpu_quota", "cpu_period"] if svc.get(k) is not None}
    resources = (svc.get("deploy") or {}).get("resources")
    if resources:
        keep["deploy.resources"] = resources
    warnings = [clean(line) for line in err.splitlines() if line.strip()]
    return 0, keep, "", warnings


def host_config(container):
    code, out, err = run(["docker", "inspect", container], "/")
    if code != 0:
        return None
    data = json.loads(out)[0]
    host = data["HostConfig"]
    state = data["State"]
    return {"host": {field: host.get(field) for field in FIELDS},
            "state": {"Status": state.get("Status"), "OOMKilled": state.get("OOMKilled"),
                      "ExitCode": state.get("ExitCode")}}


def down(root, name):
    run(["docker", "compose", "-p", name, "down", "-v", "--remove-orphans"], root, timeout=120)


cases = {}


def case(label, service_yaml, top="", extra=(), action="create", wait=0):
    root, name = project(label, service_yaml, top)
    with open(os.path.join(root, "compose.yaml")) as handle:
        entry = {"file": handle.read(), "flags": list(extra), "action": action}
    code, model, error, warnings = config(root, extra)
    entry["config"] = {"exit": code, "error": error, "model": model, "warnings": warnings}
    if code == 0:
        if action == "create":
            args = ["docker", "compose", *extra, "-p", name, "create"]
        elif action == "up":
            args = ["docker", "compose", *extra, "-p", name, "up", "-d"]
        else:
            args = ["docker", "compose", *extra, "-p", name, "run", "-d", "--name", name + "-run", "s"]
        code, out, err = run(args, root, timeout=180)
        entry["create"] = {"exit": code, "error": first_error(err) if code != 0 else ""}
        if wait:
            time.sleep(wait)
        container = name + "-run" if action == "run" else name + "-s-1"
        # `--compatibility` names containers the Compose v1 way, with underscores.
        entry["inspect"] = host_config(container) or host_config(name + "_s_1")
        if action == "run":
            run(["docker", "rm", "-f", container], "/")
    down(root, name)
    cases[label] = entry


SLEEP = '    command: ["sleep", "2"]\n'
# 1-4: where the limits go.
case("deployLimits", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 512M\n"
     "          cpus: '0.5'\n          pids: 100\n")
case("serviceKeys", SLEEP + "    mem_limit: 512m\n    cpus: 0.5\n    pids_limit: 100\n    mem_reservation: 256m\n")
case("reservationsCpus", SLEEP + "    deploy:\n      resources:\n        reservations:\n          cpus: '0.25'\n")
case("reservationsMemory", SLEEP + "    deploy:\n      resources:\n        reservations:\n          memory: 256M\n")
# 5-8: the same limit in both places.
case("bothSameMemory", SLEEP + "    mem_limit: 512m\n    deploy:\n      resources:\n        limits:\n"
     "          memory: 512M\n")
case("bothDifferentMemory", SLEEP + "    mem_limit: 1g\n    deploy:\n      resources:\n        limits:\n"
     "          memory: 512M\n")
case("bothDifferentCpus", SLEEP + "    cpus: 1\n    deploy:\n      resources:\n        limits:\n          cpus: '0.5'\n")
case("bothDifferentPids", SLEEP + "    pids_limit: 50\n    deploy:\n      resources:\n        limits:\n"
     "          pids: 100\n")
case("bothDifferentReservation", SLEEP + "    mem_reservation: 128m\n    deploy:\n      resources:\n"
     "        reservations:\n          memory: 256M\n")
# 9-13: swap.
case("swapDefault", SLEEP + "    mem_limit: 512m\n")
case("swapEqual", SLEEP + "    mem_limit: 512m\n    memswap_limit: 512m\n")
case("swapUnlimited", SLEEP + "    mem_limit: 512m\n    memswap_limit: -1\n")
case("swapBelowMemory", SLEEP + "    mem_limit: 512m\n    memswap_limit: 256m\n")
case("swapWithoutMemory", SLEEP + "    memswap_limit: 1g\n")
case("swapWithDeployLimit", SLEEP + "    memswap_limit: 512m\n    deploy:\n      resources:\n        limits:\n"
     "          memory: 512M\n")
# 14: a reservation above the limit.
case("reservationAboveLimit", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 256M\n"
     "        reservations:\n          memory: 512M\n")
# 15: unit spellings.
for label, value in [("unitLowerM", "512m"), ("unitUpperM", "512M"), ("unitMB", "512MB"), ("unitLowerMb", "512mb"),
                     ("unitMi", "512Mi"), ("unitMiB", "512MiB"), ("unitFractionG", "0.5g"), ("unitBare", "536870912"),
                     ("unitBareSmall", "512"), ("unitGb", "1gb"), ("unitSpaced", "'512 MB'"),
                     ("unitK", "524288k")]:
    case(label, SLEEP + f"    deploy:\n      resources:\n        limits:\n          memory: {value}\n")
case("serviceUnitMB", SLEEP + "    mem_limit: 512MB\n")
case("serviceUnitMi", SLEEP + "    mem_limit: 512Mi\n")
case("serviceUnitBare", SLEEP + "    mem_limit: 536870912\n")
# 16-18: cpus forms and bounds.
case("cpusNumber", SLEEP + "    deploy:\n      resources:\n        limits:\n          cpus: 0.5\n")
case("cpusString", SLEEP + "    deploy:\n      resources:\n        limits:\n          cpus: '0.5'\n")
case("cpusPercent", SLEEP + "    deploy:\n      resources:\n        limits:\n          cpus: '50%'\n")
case("cpusMillicores", SLEEP + "    deploy:\n      resources:\n        limits:\n          cpus: 500m\n")
case("cpusAboveHost", SLEEP + "    deploy:\n      resources:\n        limits:\n          cpus: '64'\n")
case("memoryTiny", SLEEP + "    mem_limit: 4m\n")
case("memoryAboveHost", SLEEP + "    mem_limit: 64g\n")
# 19-21: the file format and the compatibility flag.
case("versionLineServiceKeys", SLEEP + "    mem_limit: 512m\n    cpus: 0.5\n", top="version: '3.8'\n")
case("versionLineDeploy", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 512M\n"
     "          cpus: '0.5'\n", top="version: '3.8'\n")
case("versionTwo", SLEEP + "    mem_limit: 512m\n", top="version: '2.4'\n")
case("compatibility", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 512M\n"
     "          cpus: '0.5'\n", extra=("--compatibility",))
# 22-23: shares and quotas.
case("cpuShares", SLEEP + "    cpu_shares: 512\n")
case("cpuQuota", SLEEP + "    cpu_quota: 50000\n    cpu_period: 100000\n")
# 24: a GPU reservation.
case("gpuReservation", SLEEP + "    deploy:\n      resources:\n        reservations:\n          devices:\n"
     "            - driver: nvidia\n              count: 1\n              capabilities: [gpu]\n")
case("gpuNoCapabilities", SLEEP + "    deploy:\n      resources:\n        reservations:\n          devices:\n"
     "            - driver: nvidia\n              count: 1\n")
# 25: `docker compose run` and `up` apply the deploy limits too.
case("deployLimitsRun", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 512M\n"
     "          cpus: '0.5'\n", action="run")
case("deployLimitsUp", SLEEP + "    deploy:\n      resources:\n        limits:\n          memory: 512M\n"
     "          cpus: '0.5'\n", action="up")
# 26-28: run time. Memory past the limit, with no swap and with the default swap; a reservation larger than the VM.
OOM = '    command: ["tail", "/dev/zero"]\n'
case("oomNoSwap", OOM + "    mem_limit: 64m\n    memswap_limit: 64m\n", action="up", wait=12)
case("oomDefaultSwap", OOM + "    mem_limit: 64m\n", action="up", wait=15)
case("oomDeployLimit", OOM + "    deploy:\n      resources:\n        limits:\n          memory: 64M\n",
     action="up", wait=15)
case("reservationAboveHost", '    command: ["sleep", "3"]\n' + "    deploy:\n      resources:\n        reservations:\n"
     "          memory: 64G\n", action="up", wait=1)
case("limitAboveHostRuns", '    command: ["sleep", "3"]\n' + "    mem_limit: 64g\n", action="up", wait=1)

code, out, _ = run(["docker", "info", "--format", "{{.NCPU}} {{.MemTotal}} {{.CgroupVersion}}"], "/")
ncpu, memtotal, cgroup = out.split()
version = run(["docker", "compose", "version", "--short"], "/")[1].strip()
engine = run(["docker", "version", "--format", "{{.Server.Version}}"], "/")[1].strip()
json.dump({"compose": version, "engine": engine, "vm": {"cpus": int(ncpu), "memory": int(memtotal),
                                                          "cgroup": cgroup},
           "cases": cases}, sys.stdout, indent=1, sort_keys=True)
print()
