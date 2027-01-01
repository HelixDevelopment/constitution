# ldc_judge — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-20 |
| Last modified | 2026-12-21T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/lib/ldc_judge.sh`.

## Overview

The child process that **judges** a landing candidate (CON-446 structural replacement, CON-516, CON-517). `ldc_run` extracts `scripts/` of the base commit
to a read-only directory and starts the base's copy of this file with a fixed minimal environment, so the code that decides the verdict is read from the
base. The class closed: code the candidate controls takes part in producing the verdict on that candidate. How:

- **INV-1** no execution before the verdict is frozen: "changed" is decided from git object ids (a digest `Db`/`Dc` of the check's declared closure, one NOTE (review F1): the judge executes no candidate code FILE before the freeze, but the base checks DO read candidate DATA (README, CHANGELOG, gate file names) and are the only thing standing between that data and a shell, so they must treat it as data; the audit of the two shipped checks is in the findings doc; the judge itself cannot guarantee it (the structural suite's S10b runs a candidate payload in phase A on purpose).
  `git ls-tree -r` listing per commit; an absent declared path is an `ABSENT` record; a gitlink in a closure is `FAIL-closure-unreadable`).
- **INV-2** every process that can run candidate-influenced code runs in the sandbox of [`ldc_sandbox`](ldc_sandbox.md) (bubblewrap is mandatory; no weaker mode).
- **INV-3** the verdict is a pure function of the per-row table, computed once at the end.
- **INV-4** a changed or new check is accepted only by `NAME@<full id>` (the full lowercase id of the reviewed head commit or of its tree, compared as a
  string, never resolved) given as an argument. Nothing is read from the environment.
- **INV-5** the file is only comments and functions; its last line is `{ main "$@"; exit "$?"; }` and every `source` is at the top of `main`, so bash has read
  everything before the first child starts.

Phase A (no candidate code file is executed; the base checks do read candidate data, see INV-1 note): base closure staged from objects, base check run sandboxed, row classified; rows are frozen to `drift_checks_phaseA.tsv` and
`drift_verdict_phaseA.txt`. Phase B runs only when it can still change the verdict (every non-accepted row passed, every global row passed, at least one
acceptable row with a bound acceptance): the candidate's own copy runs from its staged candidate closure, sandboxed, giving `PASS-candidate-check` or
`FAIL-candidate-check`. Raw check logs stay in the private scratch; only `log_bytes` and `log_sha256` are published.

## Usage

`bash ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir> <timeout> <accept list> <reviewed head> <scratch dir>`; started by `ldc_run`, not by hand.
`<head>` is the candidate commit that lands (the merge result for a pull request); `<reviewed head>` is the reviewed pull-request head the acceptance binds to.

## Exit codes / failure contract

`0` every row passed; `1` a row failed; `2` BLIND (usage, duplicate check name, unbound or unknown acceptance, path overlap, no working sandbox or scope, the child
never started). Rows: `PASS`, `not-applicable`, `FAIL`, `FAIL-timeout`, `FAIL-output-capped`, `FAIL-resource-limit`, `FAIL-script-missing`,
`FAIL-closure-unreadable`, `FAIL-check-changed`, `FAIL-new-check`, `PASS-candidate-check`, `FAIL-candidate-check`, and global rows `FAIL-sandbox-unavailable`,
`FAIL-path-overlap`, `FAIL-acceptance-invalid` (every error in `--accept-check-change` or the reviewed head; was mislabelled path-overlap), `FAIL-duplicate-check`, `worktree-changed`, `candidate-moved`. `FAIL-check-changed` and `FAIL-new-check` are the only acceptable states.
When a landing is refused and the reviewed change is a real one, the break-glass path is a recorded operator decision or a section 11.4.271 waiver, never a
weaker mode of this judge.

## Related scripts

[`landing_drift_checks`](landing_drift_checks.md), [`pr_landing_check`](pr_landing_check.md), [`land_vehicle`](land_vehicle.md).

## Last verified date

2026-12-20 (gate-logic evidence: `tests/release/test_con446_516_517.sh`).


## Review round 1 fixes (CON-PENDING-CON446-FIX2)

- F4: in phase B the closure of the head must equal the closure of the reviewed head byte for byte, otherwise `FAIL-candidate-check` and nothing runs (the merge result must not change what was accepted).
- F2: `sandbox_probe.txt` records `scope_mode` and `fallback_decision`; without a recorded decision the prlimit mode is refused and the judge is BLIND (rc 2, `FAIL-sandbox-unavailable`).
- F10: the accept list and the closure lists are split without pathname expansion.
