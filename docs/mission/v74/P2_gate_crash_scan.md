# P2 — Gate crash scan: 5 dead gates found, 8 suspects cleared, 1 real ratchet failure

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:39:20Z |
| Status | active |

## Table of contents

- [The defect class](#the-defect-class)
- [Confirmed dead (found by accident, then fixed)](#confirmed-dead-found-by-accident-then-fixed)
- [Suspects cleared by execution, not by inspection](#suspects-cleared-by-execution-not-by-inspection)
- [One real failure the scan surfaced](#one-real-failure-the-scan-surfaced)
- [Method note](#method-note)

## The defect class

A gate with `#!/bin/sh` that sources a library declaring `# shellcheck shell=bash` and using
process substitution `< <(...)` dies with:

```
Syntax error: redirection unexpected
```

It crashes **before producing any verdict**. To a caller that only reads exit status, a
crashing gate and a failing gate are indistinguishable. So a dead gate looks exactly like a
gate that ran. Nothing reports it.

## Confirmed dead (found by accident, then fixed)

All five had `#!/bin/sh` and actually exercised the bash-only line:

| Gate | Now |
| --- | --- |
| `cm_control_needle_required` | `CN-SUMMARY PASS=5 FAIL=0` |
| `cm_dependency_register_verdicts` | `CN-SUMMARY PASS=0 FAIL=n` |
| `cm_escape_ratchet` | `ESC-VERDICT BASELINE SKIP operator_decision_pending` |
| `cm_mechanism_observed_refusing` | `CN-SUMMARY PASS=3 FAIL=n` |
| `cm_unreferenced_gate_bound_or_retired` | `REFUSE: store_UNREADABLE` |

Fixed by changing each shebang to `#!/usr/bin/env bash`, matching the library's own declared
shell. All five now emit real verdicts — including honest `REFUSE` and `SKIP` outcomes.

## Suspects cleared by execution, not by inspection

Eight further gates carried the same shebang+library shape:

```
cm_chain_entry_union_rule            rc=0  no crash
cm_chain_integrity_detects_alteration rc=0  no crash
cm_dependency_adoption_admitted       rc=0  no crash
cm_git_hooks_installed                rc=2  no crash (honest REFUSE)
cm_instrument_trap_scan               rc=0  no crash
cm_mutation_score_on_diff             rc=2  no crash (usage: --diff required)
cm_rule_binds_to_seam                 rc=1  no crash (see below)
test_wiring_sweep_precondition        (checked separately)
```

A shebang is a heuristic. Running them is evidence. These eight never reach the bash-only
line, so they were never broken. Changing their shebangs would have been an unnecessary diff.

## One real failure the scan surfaced

`cm_rule_binds_to_seam`:

```
FAIL: FR-010 ratchet violated — measured no-seam rule count 254 EXCEEDS the recorded
      baseline 0
CM-RULE-BINDS-TO-SEAM: FAIL — 1 finding(s)
```

This is the §11.4.201 rule: a rule that binds to no seam cannot assert anything. 254 rules
are currently in that state against a baseline of 0. This is the largest single gap the scan
found and it is a separate work item — it is not caused by the shebang defect.

## Method note

The five dead gates were found while proving that an unrelated fix changed no verdict. I ran
the previous version from `/tmp` to compare, which changed `SELF_DIR` and made it source
`/lib/...`, so the comparison was meaningless — and the corrected comparison is what exposed
the crash. Two instrument errors, recorded so they are not repeated:

1. Comparing two copies of a script from different directories, when the script derives its
   root from its own location.
2. A non-discriminating test for the SC2295 fix (`key="a*b/slug" strip="a*b/"` gives `slug`
   in both forms; only `key="aXXb/slug"` discriminates).
