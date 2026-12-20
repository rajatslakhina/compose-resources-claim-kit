/// The demo conversation: an API container keeps dying, and the team wants to cap its memory and CPU with plain
/// `docker compose`, no Swarm.
let question = """
Our `api` container keeps dying with exit code 137 under load. We run it with plain `docker compose up` on one \
host, no Swarm. How do we cap its memory and CPU in `compose.yaml`?
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1", """
    The `deploy:` section is ignored by `docker compose up`; it only applies in Swarm mode. Use the service-level \
    keys instead:

    ```yaml
    services:
      api:
        image: myorg/api:2.3
        mem_limit: 512Mi
        cpus: '50%'
    ```

    A memory limit also turns swap off for the container, so it cannot page out.
    """),
    ("Answer 1, rewritten", """
    Plain `docker compose up` applies `deploy.resources.limits`, no Swarm needed:

    ```yaml
    services:
      api:
        image: myorg/api:2.3
        deploy:
          resources:
            limits:
              memory: 512M
              cpus: '0.5'
    ```

    Without `memswap_limit` the container can still use as much swap again as its limit; `memswap_limit` is memory \
    plus swap, so setting it equal to the memory limit turns swap off. A container that goes past its memory limit \
    is killed with exit code 137, which is what you are seeing.
    """)
]

let followUp = "We also still have `mem_limit: 1g` on `api` from the old file, next to the new deploy limit. Is "
    + "that a problem? And does a memory reservation make sure the memory is there?"

let followUpAnswers: [(title: String, text: String)] = [
    ("Follow-up", """
    No problem: when both are set, `deploy.resources.limits.memory` takes precedence over `mem_limit`. A memory \
    reservation guarantees the container that memory, and Docker refuses to start a container when its \
    reservation is larger than the host's free memory.
    """),
    ("Follow-up, rewritten", """
    It is a problem: with different values in `mem_limit` and `deploy.resources.limits.memory`, Compose stops with \
    "can't set distinct values". Keep one of them. A memory reservation is only a soft limit: nothing is set aside, \
    and a reservation is not checked against the host's free memory.
    """)
]
