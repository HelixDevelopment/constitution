# build_deploy_qa_events.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`build_deploy_qa_events.py` is the **pure validate-and-join core** for three event records: a build verdict,
the join of a build with a deploy, and (per the same record family) QA events. It answers one question
mechanically — does this build's fingerprint match the fingerprint the deploy actually put on the device? —
and it answers it without touching any file.

It is the fixture-testable core only. The **wiring** — emitting into `docs/build/resources/builds.tsv`,
`scripts/flash.sh`'s post-verify step, `scripts/lib/critical_blocker_gate.sh` — is plan task T040
(conductor-only, serial) and is explicitly **out of scope** here. Reading a clean exit from this tool as
"the shell pipeline is wired" would be exactly the gap §11.4.197 exists to catch.

Contract: T022's RED-test header is authoritative; plan.md T-A08, tasks.md T040; FR-001, SC-001.

## Prerequisites

- `python3`.
- Exactly one positional argument: a JSON input file. No subcommand, no stdin.

## Usage examples

```bash
python3 scripts/fastcycle/cycle/build_deploy_qa_events.py build-event.json
```

Input shapes, selected by the `kind` field:

```json
{"kind":"build_event","build_id":"B-1","status":"SUCCESS","verdict":"ALLOW","fingerprint":"abc123"}
{"kind":"join","build":{"build_id":"B-1","status":"SUCCESS","verdict":"ALLOW","fingerprint":"abc123"},
 "deploy":{"target_serial":"S1","fingerprint":"abc123","time":"2026-12-04T19:00:00Z"}}
```

## Exit codes

| Kind | Code | Meaning |
| --- | --- | --- |
| `build_event` | `0` | The verdict is in the closed set; stdout is exactly `KIND=build_event` + `VERDICT=<v>`. |
| `build_event` | `1` | The verdict is absent, empty or outside `{ALLOW,FAIL,REFUSE}`; stdout is exactly `REFUSE build_id=<id> verdict_INVALID=<value read>`. |
| `join` | `0` | The build verdict is valid **and** both fingerprints are present and equal; stdout is `KIND=join`, `FINGERPRINT`, `VERDICT`, `DEPLOY_TARGET`. |
| `join` | `1` | Any of: invalid verdict, a missing/blank fingerprint on either side, a mismatch, a missing `target_serial`, a non-ISO-8601-UTC deploy time. |
| any | `2` | Usage error: wrong argument count, unreadable/unparseable input. |

The join failure line is **ordered and specific** — `verdict_INVALID`, then `fingerprint_MISSING=<build|deploy|both>`,
then `fingerprint_MISMATCH=<build-fp>/<deploy-fp>`, then `target_serial_MISSING`, then
`deploy_time_INVALID=<value read>` — so the first line names the first thing wrong, in that order.

## Internal behaviour

- **The verdict vocabulary is reused, not re-invented**: `ALLOW | FAIL | REFUSE` is verbatim
  `critical_blocker_gate.sh`'s `CBG_RC_ALLOW=0` / `CBG_RC_FAIL=1` / `CBG_RC_REFUSE=4` set
  (§11.4.227 extend-don't-duplicate). A second vocabulary would eventually disagree with the shell gate that
  makes the same decision.
- **Two round-hardened rules are load-bearing here.** (R6-F1) a join whose two fingerprints are both absent
  or both `""` used to pass as an identity match — it no longer does. (V4-6) a **whitespace-only** value is
  absent too, because `" " == " "` is no identity, and the contract's `time` field is validated instead of
  ignored.
- **Every echoed value is rendered as one unambiguous token** (`_show`): a plain token that is not valid JSON
  verbatim, otherwise its JSON encoding with spaces as the `\u0020` escape and `/` escaped — so no value can
  forge a field, a line, or a split point in the operator's output.

## Edge cases

- **A fingerprint that matches but a deploy time in local time** is `deploy_time_INVALID`, not a pass.
- **Control/invisible format characters only** in a field count as absent, not as a value.
- **`kind` outside the two known values** is a usage error; there is no "unknown kind, guess the shape" path.
- **A `FAIL` build joined to a matching deploy** exits `0` — the tool asserts *consistency*, not success; the
  verdict carried through says `FAIL`.

## Related scripts

- `scripts/lib/critical_blocker_gate.sh` — the source of the `ALLOW/FAIL/REFUSE` vocabulary.
- `scripts/flash.sh` — its post-verify step is the out-of-scope consumer (T040).
- `verify/gate_determinism_sweep.py` — the same "the finding is the output" reporting discipline.
