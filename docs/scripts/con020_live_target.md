# con020_live_target.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:41:34Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **live deployment target** of the shape §11.4.289(D) names: a real, long-lived
process that owns a deployment root, installs an artifact into it on request, and
answers a query about what it currently has installed — over a Unix socket, with
the identity of what answered included in the answer.

It exists so the CON-020 custody pair can be recorded at the `runtime` evidence
class **honestly**: the harness asks this running process, at run time, for its own
identity and for the fingerprint of the artifact it has deployed. The class is
therefore derived from a live target's report, not from a flag a caller passed
(§11.4.226(2)).

## Prerequisites

- `python3` ≥ 3.9 (stdlib only).
- `git` — only for `deploy git:<rev>:<path>` specs.
- A writable deployment root and a short socket path (`AF_UNIX` paths are limited
  to ~107 bytes; the default `/tmp/constitution-con020-live-target/target.sock` is
  well inside that).

## Usage examples

```bash
# start (the probe does this for you; run by hand for inspection)
python3 scripts/custody/probes/con020_live_target.py \
    --root /tmp/constitution-con020-live-target --repo "$PWD" --idle-timeout 600 &

# deploy the pre-fix artifact and read back what the target now holds
python3 - <<'PY'
import socket
c = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); c.connect("/tmp/constitution-con020-live-target/target.sock")
c.sendall(b"deploy git:c2f6b3cb^:scripts/label-sync/adapters/generic/label-agent-run.sh\n")
print(c.recv(65536).decode())
PY

# liveness only (never needs a deployment)
printf 'identity\n' | socat - UNIX-CONNECT:/tmp/constitution-con020-live-target/target.sock

# ask it to stop
python3 scripts/custody/probes/con020_live_target.py \
    --root /tmp/constitution-con020-live-target --stop
```

Requests, one per connection: `deploy git:<rev>:<path>`, `deploy file:<path>`,
`identity`, `stop`.

## Edge cases

- **No artifact deployed yet** — `identity` still answers (liveness must not depend
  on a deployment, or a freshly started target looks dead); `deploy` reports
  `status=no-artifact-deployed` only if the artifact vanished after installation.
- **A bad spec** (unknown scheme, a revision that does not resolve) → the target
  answers `status=deploy-refused reason=…`, and the probe exits 2.
- **A stale socket file with no listener** — the probe removes it before binding.
- **Idle timeout** (default 300 s; the probe starts it at 600 s) → the target exits
  and removes its socket, so a forgotten target never lingers.
- **`deploy` is atomic** — bytes are written to `<artifact>.incoming`, fsynced and
  then `os.replace`d, so a reader never sees a half-written artifact.
- The library fixture (`adapters/lib/adapter_lib.sh`) is written only when absent,
  so a caller can substitute its own.

## Internal behaviour

- **Deployment**: resolves the spec to bytes, installs them at
  `<root>/adapters/generic/label-agent-run.sh` (mode `+x`), ensuring the window
  fixture library exists beside it.
- **Report**: `target=` is assembled from facts the process can read about itself —
  hostname and boot id from `/proc`, its own pid, its executable path and that
  executable's sha256, the deployment root and the artifact path. `fingerprint=` is
  the sha256 of the installed artifact, read from the deployment **at answer time**,
  so a redeployment changes it and the harness sees a different artifact for RED and
  GREEN. `guard_cmd=` is the command that runs the guard against the installed path.
- **Persistence**: every report is also written to `<root>/target.identity` for
  audit.
- **Transport**: one request per `AF_UNIX` connection, mode `0600`; a single-threaded
  accept loop, so requests are serialised.

## Related scripts

- `scripts/custody/probes/con020_pretrap_window_probe.sh` — its only caller in the
  normal workflow.
- `scripts/label-sync/adapters/tests/test_pretrap_window_live.sh` — the guard named
  in the reported `guard_cmd`.
- `scripts/custody/record_custody_pairs.sh` — the harness that consumes the report.

## Last verified

2026-12-06 — started, deployed `c2f6b3cb^` (`fingerprint=e4a6832f…`) then the working
tree (`fingerprint=64ad126a…`), answered `identity` before any deployment, and
stopped cleanly via `--stop`.
