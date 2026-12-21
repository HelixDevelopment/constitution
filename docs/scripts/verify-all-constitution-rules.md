# `scripts/verify-all-constitution-rules.sh`

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-05 |
| Last modified | 2026-12-19T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The naming gap this does not hide](#the-naming-gap-this-does-not-hide)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Timing store and TIMEOUT verdict](#timing-store-and-timeout-verdict)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)
- [Last verified](#last-verified)

The §11.4.32 post-constitution-pull validation sweep: it runs every declared rule
check, aggregates one machine-readable verdict, and refuses to report PASS unless
every check actually ran. §11.4.32 calls this script "the enforcement engine for
every other §11.4.x and CONST-NNN rule".

## Overview

CON-672. The anchor named this script and twelve tracked files cited it, but the
file did not exist (audit: `docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md`,
section F1). That is the §11.4.227(A) state the corpus calls worse than nothing:
a rule reported in force with nothing enforcing it. This script is that engine.

Three design decisions are worth knowing before you read the code.

**The check set is data, not code.** `config/constitution_rules_sweep.tsv`
declares each check: its id, the rule it enforces, whether it is a delegated
`gate` or a `builtin` audit, the runner, and the paired §1.1 mutation test. A
hand-listed set of script names inside the sweep would be a second source of
truth that drifts from the tree (§11.4.251). Deleting a row retires a §11.4.32
obligation, so it is a governance edit, never a cleanup.

**A zero is not an answer.** Three instrument probes run before any check
(§11.4.201(7), §11.4.273): the registry must be readable, well-formed and
non-empty; a synthetic always-PASS runner must map to PASS and an always-FAIL
runner to FAIL through the *same* executor the real checks use; and a row
pointing at a runner that does not exist must map to BLIND. If any probe
misbehaves the whole sweep is BLIND (exit 2). A sweep that reports PASS because
it ran zero gates is precisely the failure this anchor exists to prevent, so
"registry declares zero checks" is BLIND here, never PASS.

**Delegation, not reimplementation.** Of the six checks §11.4.32 names, two are
already landed gates and are delegated to verbatim — `cm_hub_engine_no_ownorg_nesting.sh`
for CONST-051(C), and the covenant-propagation family batch runner for the
governance cascade. The other four had no implementation anywhere in the tree
when this landed, so they live in `scripts/lib/constitution_rule_audits.sh`
alongside `gate_coverage` (added 2026-12-05), which asserts that every gate in
`scripts/gates/` is either registered here or declared with a recorded reason.
The registry has since grown well past those six — to 291 declared checks, 284 of
them gate-backed — and is the authoritative scope.

### The naming gap this does not hide

§11.4.32(1) names `scripts/verify-governance-cascade.sh`. That file does not
exist in this tree, and neither does a §11.9/CONST-* anchor verifier by any
other name (measured 2026-12-05). The **landed equivalent** is
`scripts/gates/covenant_propagation_suite.sh`, which re-runs every anchor's own
`CM-COVENANT-114-N-PROPAGATION` gate across every carrier — the same cascade, by
content rather than by that script name. The registry row records the
substitution; the anchor text still names a path that is absent. Correcting the
anchor text is a governance edit and is reported to the conductor rather than
made silently here.

### `--pre-update-ref <id>` and the `@PRE_UPDATE_REF@` args token

`--pre-update-ref <full 40/64-hex id>` names the constitution commit before the update being validated; the post-update hook passes the
old commit of the range it already validated (STEP 5e). The sweep forwards it only to registry rows whose args column carries the token
`@PRE_UPDATE_REF@` (today `CM-HOST-LIMITS-DERIVED`: `--pre-update-ref @PRE_UPDATE_REF@`); with no id the token and its flag are dropped from
the row's args. Anything that is not a full hex id is a usage error (exit 4). Test: `tests/gates/test_pre_update_ref_forwarding.sh`.

## Prerequisites

- `bash` 4+, coreutils (`timeout`, `mktemp`, `awk`), and `git` (for the HEAD
  identity in the JSON artifact and for the audits' path enumeration).
- The registry at `config/constitution_rules_sweep.tsv` and, optionally, an
  exception file at `config/constitution_rules_sweep_exceptions.tsv`.
- No network. No device. Nothing is written outside `--json-out`.

## Usage

```bash
# the mandate: run it after every constitution pull, before the new HEAD is canonical
scripts/verify-all-constitution-rules.sh

# see the declared scope without paying for the checks (the cascade family is ~7.5 min)
scripts/verify-all-constitution-rules.sh --list

# the fast subset (~35 s) — a PARTIAL sweep, never a full §11.4.32 PASS
scripts/verify-all-constitution-rules.sh \
  --only CONST-051C-nested-own-org,CONST-053-gitignore,CONST-052-case,CONST-050A-mock-from-production,CONST-035-anti-bluff-smoke

# one check, with an evidence artifact for a tracker item
scripts/verify-all-constitution-rules.sh --only CONST-053-gitignore \
  --json-out /tmp/sweep.json

# sweep a consumer checkout instead of this tree
scripts/verify-all-constitution-rules.sh --root /path/to/project
```

Output is one row per check plus a `SWEEP-RESULT|…` line; every check also emits
`SWEEP|<id>|<verdict>|<rc>|<rule>`, and the check's own `AUDIT|…`, `NOT-CHECKED`,
`NOTE` and directed `FAIL: <rule> — <what> at <path>` lines are echoed verbatim
so nothing a check said is swallowed.

## Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | `PASS` | every declared check ran and passed |
| 1 | `FAIL` | at least one check failed — §11.4.32(3)/(4): each FAIL is a directed entry and a Reopened/Bug tracker item |
| 1 | `TIMEOUT` | a check exceeded `--timeout` (exit 124/137 after the budget really elapsed): the check's verdict is `TIMEOUT` and the sweep exits 1, like a FAIL; never a pass |
| 2 | `BLIND` | a check could not be decided, a requested timing store could not be written (or lost a record), the checks that ran differ from the registry's declared set (a malformed row — empty id, rule, kind or runner, fewer than 4 columns — is a BLIND check, never skipped), or an instrument probe failed; includes an empty registry, an unreadable one, an unresolvable `--only`, and a broken audit configuration. **Never a pass.** |
| 4 | `PARTIAL-SKIP` | nothing failed, but at least one check was skipped for absent topology (e.g. no hub engine checked out). A partial sweep, never a §11.4.32 PASS. |
| 130 | interrupted | INT or TERM reached the sweep: the running check's process group was killed and the sweep exited without a verdict |

A built-in audit's exit 4 (configuration error) maps to BLIND; a delegated
gate's exit 4 maps to SKIP (the house meaning of 4 for gates). `timeout`'s 124
and 137 map to the verdict `TIMEOUT` (sweep FAIL, exit 1) only when the budget really
elapsed; a gate's own inner timeout (124 early) and any unexpected status map to FAIL.
A usage error (for example an invalid `--timeout`) exits 4 before any check runs.

## Edge cases

- **Empty registry** → BLIND with the reason named. This is the one case a naive
  sweep gets dangerously wrong.
- **Runner absent on disk** → BLIND for that row; availability of a script is not
  a licence to skip a rule.
- **Registry header row** is skipped (a registry with a `check_id`/`kind` header
  must not be read as a malformed data row — that was a real defect caught by the
  test suite's first run).
- **`--only` naming an undeclared check** → BLIND, so a typo cannot look like a
  clean run.
- **A gate that is not executable** is still run (`bash <file>`), because this
  repository's convention is exactly that; requiring `+x` would refuse correct
  behaviour (§11.4.201(1)).
- **A skipped check never masks a red one**: FAIL outranks BLIND, which outranks
  PARTIAL-SKIP, in the aggregate.

## Internal behaviour

1. Parse args; resolve `--registry` / `--exceptions` defaults against `--root`.
2. Probe 1 — registry readable, ≥1 row, every row's kind is `gate` or `builtin`.
3. Probes 2–3 — execute synthetic PASS / FAIL / absent runners through the real
   `run_check` + `verdict_of` pair and assert the mapping.
4. For each declared row (filtered by `--only`): run it with `timeout`, map the
   exit status, print the row + the check's own lines, accumulate counts.
5. Aggregate, print `SWEEP-RESULT`, write the JSON artifact when asked, print a
   per-verdict remediation paragraph.

## Timing store and TIMEOUT verdict

Each check's wall time, verdict and tier is appended to a per-user JSONL store outside the audited tree (`--timing-store FILE|off`); `--timeout` must be a whole number of seconds (anything else is a usage error). A check over `--timeout` gets the verdict `TIMEOUT` (sweep result FAIL, never PASS) and checks are captured to a file so a background grandchild cannot stall the sweep. PASS is affirmative (the checks that ran must be exactly the checks the registry declares, both taken from one parse of the registry, and every one must pass). `SWEEP-RESULT` ends with `|timeout=N|store_fail=N`. Details: `docs/scripts/gate_timing_store.md`.

## Related scripts

- [`sweep_base_cache.sh`](sweep_base_cache.md) - replays the base-commit sweep verdict set instead of re-running it.
- `scripts/lib/constitution_rule_audits.sh` — the five built-in audits.
- `config/constitution_rules_sweep_unregistered.tsv` — every gate NOT in the
  sweep, with a closed-class reason (read by `gate_coverage`).
- `scripts/gates/covenant_propagation_suite.sh` — the delegated cascade check.
- `scripts/gates/cm_hub_engine_no_ownorg_nesting.sh` — the delegated CONST-051(C) check.
- `scripts/post_update_hook.sh` STEP 5e — the wired pull-time invocation.
- `config/constitution_rules_sweep.tsv`, `config/constitution_rules_sweep_exceptions.tsv`.
- `tests/constitution/test_verify_all_constitution_rules.sh` (exactness) and
  `tests/constitution/test_verify_all_constitution_rules_mutation.sh` (the paired
  §1.1 meta-test that plants a violation per check).

## Honest boundary

The sweep proves that every *declared* check ran and returned its verdict. It does
not prove that a declared check is a *good* check (that is §11.4.115(F) and each
gate's own mutation test), or that a PASS means the codebase satisfies the rule's
intent rather than its letter. Its filters are text instruments: CONST-052 checks
directory names only, CONST-050(A) does not see dynamically-loaded doubles, and
CONST-053 classifies by path pattern, not by content. Those limits are printed by
the audits themselves rather than left implicit.

**Sweep coverage (measured 2026-12-05, gate_coverage).** Until 2026-12-05 the
completeness gap was real and silent: 372 gate scripts existed under
`scripts/gates/`, only 120 were declared, so **252 gates (68 %) had never run
automatically** — and nothing anywhere said so. The `gate_coverage` built-in
audit closes that: every gate is now either registered here (it runs) or declared
in `config/constitution_rules_sweep_unregistered.tsv` with a class from a closed
set plus a falsifiable reason, and a gate in neither file is a sweep FAIL. As of
that date: 164 newly registered, 88 declared unregistered, **0 unclassified**.
The remaining limit is honest and narrow — `gate_coverage` proves the sets
*partition* the tree; it does not prove a recorded reason is a good one, and the
88 unregistered gates still do not run by default. Those 88 are the standing
backlog this audit makes visible: 25 fail on the current tree, 32 exceed the
runtime bound, 13 lack their §1.1 paired test, 12 need device/network topology,
4 write into the audited tree, and 2 are nondeterministic under load.

## Last verified

2026-12-19 — `tests/constitution/test_verify_all_constitution_rules.sh` 338 cases, 2 failures (both assertion A20, `gate_coverage` over the real tree reports FAIL 377; the same two failures occur on main before this item, not caused by it); `tests/constitution/test_gate_timing_store.sh` 132/0; `tests/constitution/test_gate_timing_no_leak.sh` 5/0; `tests/constitution/test_gate_timing_store_mutation.sh` 39 patches, all killed.
