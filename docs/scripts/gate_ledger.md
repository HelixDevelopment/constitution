# gate_ledger.sh — §11.4.227(A) named-gate custody ledger (generate / check / selfcheck)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-16T01:32:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves this gate is not decoration](#how-11-proves-this-gate-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Measures whether every `CM-*` gate token *named* in the governance corpus is
either IMPLEMENTED or DEFERRED under a tracked item, and ratchets the
unimplemented count downwards.

It ASSERTS: **the corpus does not name a gate that has no seam.** A gate name
with neither an executable gate site nor a registered deferral row is silent
gate debt, and silent gate debt is the shape that let 241 of 413 named gates sit
unimplemented while every presence-only propagation gate stayed green — "the
corpus measures its own health in words present, and so it grows words".

"Implemented" is decided STRUCTURALLY: the token must appear inside a real
executable gate site, never in a prose carrier (§11.4.201(7)(a)). A markdown
document that *mentions* `CM-SOMETHING` does not implement it.

## Prerequisites

- The corpus files to scan (`Constitution.md`, `CLAUDE.md`, `AGENTS.md`, …).
- An implementation directory (`scripts/gates/`) and a deferrals TSV
  (`scripts/gates/gate_ledger_deferrals.tsv`).
- The two checked-in ratchet inputs for `check`: a ledger file and a baseline file.

## Usage examples

```bash
# emit a ledger: <gate>\t<STATUS>\t<evidence>, STATUS in {IMPLEMENTED,DEFERRED,UNIMPLEMENTED}
bash scripts/gates/gate_ledger.sh generate scripts/gates \
    scripts/gates/gate_ledger_deferrals.tsv Constitution.md CLAUDE.md AGENTS.md > /tmp/ledger.tsv

# ratchet + vanished-name check against the checked-in baseline
bash scripts/gates/gate_ledger.sh check /tmp/ledger.tsv \
    scripts/gates/gate_ledger_baseline.txt /tmp/prev-names.txt

# prove the tool itself still refuses a lowered count / vanished name
bash scripts/gates/gate_ledger.sh selfcheck /tmp/scratch-impl
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | ledger within baseline; no name vanished without a citation |
| `1` | a ratchet row exceeded its ceiling, or a gate NAME vanished without an explicit removal citation |
| `2` | BLIND / config: input unreadable, or the census would silently count everything |

`generate` emits a ledger on stdout and exits 0 on success. `selfcheck` exits 0
only when every planted fixture behaves as declared.

There is no dedicated SKIP code. A *deferral* is a ledger row
(`DEFERRED`), not an exit status — the difference matters: a deferral is
counted and ratcheted, a SKIP exit would be invisible.

## What a FAIL means, and the top three causes

1. **A new gate was named without an implementation or a deferral.** The corpus
   gained `CM-NEW-GATE` in prose only. Fix: implement the gate, or add a row to
   `gate_ledger_deferrals.tsv` naming a tracked §11.4.197 item.
2. **A gate name was deleted to lower the count.** This is the gaming channel the
   check closes. Fix: restore the name plus an explicit removal citation (a
   genuine repeal stays legal — cite it, as the §11.4.166 precedent does).
3. **The baseline was raised.** The ceiling is monotone-decreasing. A deliberate
   raise is a reviewable act, not a routine edit; if the count went *down*,
   regenerate the baseline in the same commit as the work that paid it.

## How §1.1 proves this gate is not decoration

`bash scripts/gates/gate_ledger.sh selfcheck <scratch-dir>` plants fixtures —
a gate with no seam, a deleted name, a raised count — and requires the matching
sub-check to FAIL. The paired `cm_gate_ledger_ratchet.sh` +
`cm_gate_ledger_ratchet_mutation_test.sh` family covers the ratchet half.

A useful manual mutation: add a fake `CM-NEVER-IMPLEMENTED` token to a scratch
copy of the corpus and confirm `generate` marks it `UNIMPLEMENTED` and `check`
exits 1. If it comes back `IMPLEMENTED`, the structural scan is matching prose and
every number it has ever reported is worthless.

## Control-needle aspect (§11.4.201(7)(b))

`gate_ledger.sh` is a scanner, so the blind-scan trap is live: a census that
cannot read the corpus must report BLIND (exit 2), never zero unimplemented. If
`generate` ever reports zero tokens, check the corpus arguments actually resolve
before believing it.

## Internal behaviour

`generate` walks each corpus file for `CM-*` tokens, then for each token searches
the implementation directory for a structural occurrence in an executable gate
site; DEFERRED is resolved from the deferrals TSV. `check` diffs the ledger
against the baseline per class and runs the vanished-name comparison against the
previous-names snapshot, optionally consulting a removals TSV for citations.

**Where a name starts and ends (review round 4).** A `CM-*` name starts only where the character before it is
not `[A-Za-z0-9_-]`, so `PRE-CM-X` names nothing (`\b` alone accepted a name glued behind a dash). The same
start rule is used by the token reader, the slash-group expander, the gate-site search and
`scripts/lib/owed_accounted.sh`. A name is an anchor stem only when it ends in `-<digits>` (so `CM-ZQ2` is a
gate name in its own right, and `CM-ZQ-2` a stem). Deferral rows are matched by the whole name. Each of these
boundaries has its own case in `tests/gates/test_gate_ledger_wrapped_name.sh` (W1 to W4, P1 to P4, R1 to R13 and R12b).

## Related scripts

- `cm_gate_ledger_ratchet.sh` — the ratchet half of the same discipline.
- `cm_script_docs_ratchet.sh` — the §11.4.18 sibling that copies this shape for
  documentation debt.
- `gate_ledger_deferrals.tsv` / `gate_ledger_baseline.txt` — the data, not code.

## Last verified date

2026-12-04 (read against `scripts/gates/gate_ledger.sh`, 824 lines). Revision 2 (2026-12-16): the name
boundaries paragraph, read against the round-4 change of `scripts/gates/gate_ledger.sh`.
