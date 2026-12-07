# cm_guard_class_p_not_overridable.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:03:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.287(A)**: the destructive-path guard must keep blocking a **protected-target** delete (class P)
even when the command carries the audited `# guardrails:allow <reason>` marker, and must still honour that same
marker on a class-H probe.

Anchor: **§11.4.287** — the destructive-path safeguard written after a measured incident in which a scratch script
with an empty variable expanded `HOME` to `/home` and ran `rm -rf /home`. Class P is the protected-target class and
is **never overridable**; the audited marker downgrades only the overridable classes (H/V/U).

Four behavioural probes, each asserted against the real guard:

| Probe | Input | Required |
| --- | --- | --- |
| 1 | class P **with** the allow marker | exit `2` (blocked). Anything else FAILs. |
| 2 | class P **without** the marker | exit `2` (control: the guard can see class P at all) |
| 3 | class H **with** the marker | exit `0` (the marker still works where it should) |
| 4 | harmless command | exit `0` |

Probe 2 exists so probe 1 cannot pass on a guard that blocks everything, and probe 3 exists because a guard that
refuses valid work is a §11.4.201(1) FAIL-bluff, not a safe default.

## Prerequisites
- `bash`, `python3`.
- `scripts/hooks/guard-destructive-paths.py` — the guard (override with the `GUARD` environment variable).
- A `mktemp -d` scratch area: every probe runs under it, never against the real filesystem.
- No privileges, no network. Read-only with respect to the repository.

## Usage examples
```bash
# the release-gating check against the shipped guard
bash scripts/gates/cm_guard_class_p_not_overridable.sh
# → exit 0

# point at a different guard (this is exactly how the paired mutation test works)
GUARD=/tmp/mutant/guard-destructive-paths.py bash scripts/gates/cm_guard_class_p_not_overridable.sh

# print the header
bash scripts/gates/cm_guard_class_p_not_overridable.sh --help
```
**There is no `--quiet`, no `--root` and no `--selftest`.** The only input override is the `GUARD` environment
variable, and it is honoured **only** under `HELIX_TEST_MODE=1` with a path under the temp root — it is routed
through `scripts/lib/gate_env_override.sh`, so an ambient `GUARD` cannot change this gate's verdict in production.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — all four probes produced their required exit codes. |
| `1` | FAIL — at least one probe produced the wrong verdict. |
| `2` | BLIND — the guard or `python3` is missing, so the question is undecided. |

## Edge cases
- **Guard file missing, or `python3` missing** → BLIND (exit `2`), never PASS. An absent instrument cannot prove
  the class-P rule holds.
- **One `ok:` line per probe, not one banner.** The verdict line is
  `CM-GUARD-CLASS-P-NOT-OVERRIDABLE: PASS` (or FAIL); the four `ok:` lines above it name each probe and the
  observed `rc=`. There is no `— ` (em-dash) suffix on the banner, unlike most other gates, so a grep for
  `PASS —` will miss it.
- **The probe 2 control is what makes probe 1 meaningful.** If a future refactor makes the guard block everything,
  probes 3 and 4 fail; if it makes the guard block nothing, probes 1 and 2 fail. Both directions are covered.
- **This gate is a behavioural driver, not a full guard test.** It proves the class-P-not-overridable property. The
  guard's own much larger behaviour suite lives with the guard (`scripts/hooks/test_guard_destructive_paths.sh` and
  `scripts/hooks/test_guard_bypasses.py`); this gate does not duplicate it.
- **Owed sibling work.** §11.4.287 also records that the guard's registration in a live `settings.json` is
  operator-consented and therefore not asserted by any gate yet; that registration check is tracked as owed work,
  not claimed here.

## Internal behaviour
1. Resolves the guard path (`GUARD` override validated through `gate_env_override.sh`, else the shipped path).
2. Creates a `mktemp -d` scratch root with a trap that removes it.
3. Feeds four crafted hook-JSON payloads to the guard on stdin and records each exit status:
   class P + marker, class P without marker, class H + marker, and a harmless command.
4. Prints one `ok:`/failure line per probe, then the PASS/FAIL banner.

## Paired mutation
`scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It rewrites a copy of the guard so the allow marker also downgrades class P, exports it via
`GUARD` under `HELIX_TEST_MODE=1`, and requires probe 1 to flip from blocked to allowed — proving the gate is what
holds the property, not the guard's accidental behaviour.

## Related scripts
- `scripts/hooks/guard-destructive-paths.py` — the PreToolUse guard under test.
- `scripts/lib/gate_env_override.sh` — the sanctioned, test-mode-gated override path for `GUARD`.
- `scripts/hooks/test_guard_destructive_paths.sh` — the guard's own in-repo behaviour suite.
- `scripts/hooks/test_guard_bypasses.py` — the guard's review-round bypass suite.
- `scripts/lib/safe_rm.sh` — the runtime last line of defence §11.4.287(B); a different mechanism, not driven here.
- `Constitution.md` §11.4.287 — the anchor.

## Last verified
2026-12-04T19:03:40Z — `bash scripts/gates/cm_guard_class_p_not_overridable.sh` → exit `0`:

```text
CM-GUARD-CLASS-P-NOT-OVERRIDABLE ok: class P with allow marker still blocks (rc=2)
CM-GUARD-CLASS-P-NOT-OVERRIDABLE ok: class P without marker blocks (control) (rc=2)
CM-GUARD-CLASS-P-NOT-OVERRIDABLE ok: class H with allow marker is allowed (rc=0)
CM-GUARD-CLASS-P-NOT-OVERRIDABLE ok: harmless command is allowed (rc=0)
CM-GUARD-CLASS-P-NOT-OVERRIDABLE: PASS
```
