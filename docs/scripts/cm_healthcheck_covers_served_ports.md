# cm_healthcheck_covers_served_ports.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Forensic anchor (BOB-138, measured 2026-08-20)](#forensic-anchor-bob-138-measured-2026-08-20)
  - [Why the served set is DECLARED, not DERIVED (§11.4.6 / §11.4.201(1))](#why-the-served-set-is-declared-not-derived-1146-1142011)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The BLIND-is-a-FAIL rule — this gate's defining behaviour](#the-blind-is-a-fail-rule-this-gates-defining-behaviour)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-HEALTHCHECK-COVERS-SERVED-PORTS` for **§11.4.201** (a guard asserts the real condition) and **§11.4.254**
(boot-time invariants and the capability matrix).

It asserts that **every port a compose service SERVES appears in that service's health check**. A health check
probing only a **subset** of the served ports asserts a **proxy signal** ("one port answers") in place of the
**real condition** ("this service is serving"), so the container can report healthy indefinitely while its
primary capability is dead. §11.4.201 names that class directly.

### Forensic anchor (BOB-138, measured 2026-08-20)
In a consuming project a single service served **two** ports from **one** process but its health check probed
only the first. Live measurement on a container reporting `Up 4 hours (healthy)`:

```text
curl --max-time 6 localhost:<port-A>/  -> HTTP 200 in 0.096s
curl --max-time 6 localhost:<port-B>/  -> HTTP 000 after 6.0s
```

The capability behind port B — the product's **primary user-facing capability** — had been dead for roughly two
hours and no signal anywhere in the stack could see it. The health check was green the entire time.

### Why the served set is DECLARED, not DERIVED (§11.4.6 / §11.4.201(1))
Deriving the served set from the compose file is not universally possible, and where attempted naively it
produces a **false-positive refusal** — which §11.4.201(1) forbids exactly as firmly as a false pass:

- a service on `network_mode: host` has **no** `ports:` mapping to derive from;
- the only port numbers in such a block are environment variables, and those mix two different meanings no
  syntactic rule separates — a port the service **serves** vs. a port it merely **connects to** upstream.
  Sweeping `*_PORT` would demand a health check for a *dependency's* port.

So the served set comes from a consumer-owned manifest, and the gate's job is the comparison, not the inference.

## Prerequisites
- `bash`, `python3`, and PyYAML in the resolved interpreter (the compose file is parsed as YAML).
- A compose file (`--compose`) and a served-port manifest (`--manifest`).

## Usage examples
```bash
# the standard invocation
bash scripts/gates/cm_healthcheck_covers_served_ports.sh \
  --compose docker/compose.yaml --manifest docker/served_ports.tsv

# choose a specific python interpreter
bash scripts/gates/cm_healthcheck_covers_served_ports.sh \
  --compose compose.yaml --manifest served_ports.tsv --python /usr/bin/python3

# FAIL lines only
bash scripts/gates/cm_healthcheck_covers_served_ports.sh \
  --compose compose.yaml --manifest served_ports.tsv --quiet
```
Flags: `--compose`, `--manifest`, `--python`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared served port appears in its service's health check, for every service checked. |
| `1` | A served port is **not** covered by the health check — **and also** when zero services were checked, or PyYAML is missing. |
| `2` | Usage/argument error (missing value, unreadable path). |

### The BLIND-is-a-FAIL rule — this gate's defining behaviour
Most gates in this directory use exit 2 for BLIND. **This one does not**, and the choice is stated in its own
header as "Property B: a blind gate is a FAIL, never a SKIP and never a PASS":

- **zero services checked ⇒ FAIL (1)**, printing
  `This is a BLIND gate, not a clean tree (§11.4.201(6)).`
- **PyYAML missing ⇒ FAIL (1)**, printing
  `FAIL — PyYAML missing in the resolved interpreter (blind gate)`.

So when this gate exits 1, **read the message before hunting for a missing port**: it may be telling you the
instrument could not see, and the fix is the interpreter or the manifest, not a health-check edit. Exit 2 is
reserved for a malformed command line.

## Edge cases
- **`network_mode: host` services** have no `ports:` block; their served ports must come from the manifest.
- **A service that serves one port still needs that port covered** — the check is per-port, not "at least one".
- **`*_PORT` environment variables are not evidence of a served port.** That is precisely the ambiguity the
  declared manifest exists to resolve; sweeping them would invent requirements for upstream dependencies.
- **PyYAML resolution matters.** `--python` pins the interpreter; a venv mismatch produces the blind-gate FAIL
  rather than a wrong answer, which is the correct direction to fail.
- **Honest scope (§11.4.6).** A PASS proves every *declared* served port is probed. It does not prove the
  declared set is complete — derive-and-declare is a review obligation (§11.4.254 capability matrix), and a
  manifest that omits a port re-creates the BOB-138 blind spot by construction.

## Internal behaviour
Parses the compose file, manifest and interpreter; guards arguments (exit 2). It then delegates the parse and
comparison to an embedded Python program: YAML-load the compose file, enumerate services and their health-check
commands, and for each manifest row confirm the port appears in that service's health check. A zero-service
result and a PyYAML ImportError both take the FAIL-because-blind path (§11.4.201(6)) rather than a skip.

## Related scripts
- `scripts/gates/cm_healthcheck_covers_served_ports_mutation_test.sh` — the paired §1.1 mutation test; it
  removes a probed port from a health check and proves the gate flips to exit 1.
- `docs/services/CAPABILITY_MATRIX.md` (§11.4.254) — the declared capability/port surface this manifest should
  agree with.

## Last verified
2026-12-04 — condition, BOB-138 forensic, the BLIND-is-a-FAIL rule, flags and exit contract read from
`scripts/gates/cm_healthcheck_covers_served_ports.sh` (284 lines) in this worktree.
