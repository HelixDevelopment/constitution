# tests/context/test_consumer_mode_mutation.sh — paired mutation runner for WP12

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-25 |
| Last modified | 2026-12-27T11:37:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Applies the one-edit mutants of `tests/context/fixtures/consumer_mutants.py` / `consumer_mutants_rows.py` (backup hash unchecked, write status ignored, size or byte checks removed, post-check removed, restore-failure exit, in-place write, settings.local.json ignored, evidence not bound to project/time, comment hook accepted, `disableAllHooks` ignored, unknown carrier form read as full, fence skipped, BOM dropped, quoting dropped, normalisation removed, setup/update/hook wiring and timeouts, and the original nine) to copies placed next to the originals, runs the matching suites on each (consumer_mode + safety, setup, update wiring, hook step) and requires every one to fail.

## Prerequisites

`bash`, `python3`, `nice`.

## Usage examples

```bash
bash tests/context/test_consumer_mode_mutation.sh [mutant-name ...]
```

## Exit codes

`0` all killed; `1` a mutant survived or an edit did not apply; `2` environment.

## Edge cases

Each mutant copy must parse (`bash -n`) and the edit must apply exactly once, otherwise BAD-MUTANT. Mutant copies are removed by a guarded trap. Equivalent mutants are not listed (a removed first guard in `opt-in` is subsumed by the next check).

## Related scripts

`tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_mode_safety.sh`, `tests/context/test_consumer_hook_step.sh`, `tests/context/test_consumer_setup_bytes.sh`, `tests/context/test_consumer_update_wiring.sh`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
Round 3 adds mutants n3, n15 to n25 (fence character, length, info string, inline span, list-item fence; hook operator cutting and the true/echo rule; state-write failure; missing evidence file; the STEP 4h and setup timeout branches).

Round 2 of the follow-up: the runner starts with a control run of the UNMUTATED script on the shapes and base suites (exit 2 `CONTROL-FAIL` when they do not pass, so a "KILLED" cannot come from a suite that never started); kind `hk` runs the shapes suite, then the base and safety suites. Rows a1..a12 adopt the 12 mutants of the PR 149 review (a2..a6, a11 re-expressed on the closed-list seams; a7 and a9 equivalent), plus rows on the interpreter fit, table membership, FILE-to-COMMAND tie, newline filter, unquoted-root check, event match and the fence container stack.

Round 3 of the follow-up: the control run now also covers `test_consumer_mode_safety.sh` (with `CM_SKIP_ENOSPC=1`, as the mutant runs use). The 16 mutants of the round-2 review (v1 to v16, 14 had survived) are adopted, plus w1 to w30 on the new fence and hook code; every row's old text occurs exactly once (`mutants verify`).

Round 4 of the follow-up: the reviewer's 15 round-3 mutants are adopted (n1 and n2 as the corrected `a2` and `a3`, which had set the interpreter to the path and so died for the wrong reason; n3 to n15 as rows of the same names), plus n14b (the quote-in-item refusal removed), n30 to n36 (lone CR, link definitions, VT/FF boundaries). `v12` and `v15` are killed by new shapes (v15 produced a false ok). `v8` (an ordered marker `01.` interrupting a paragraph) and `v10` (the inner break test of the marker loop) are EQUIVALENT: 0 differences in 7000 random documents from the fuzz vocabularies (two seeds), so they have no row. `n14` (the tilde fence in a quote) only refuses less: a documented refusal is pinned by `MUST_REFUSE` in the shapes data, so the mutant that drops it fails the suite.

Late round 4: six round-3 rows (`w3`, `w4`, `w15`, `w22`, `w23`, `w25`) are retired because the quote-in-item rule, link-definition rule, lone-CR rule and VT/FF boundary now refuse the shapes that killed them: each mutant only refuses less, every extra acceptance was correct against CommonMark (0 false ok in 12000+ random documents). They are not counted as killed; the rows file keeps a comment for each.

Round 5 (Roadmap-Item CON-PENDING-CTXOPT-WP12-STRUCT): the reader refuses what it does not model, so mutant rows were re-expressed on the new code. Obsolete rows (w26, n3, n4, n5, n14, n14b, n31, n34 to n36: their seams no longer exist) were removed; w3, w15 (now: `<` dropped from the quote-refusal pattern), w22, w25, v8 and v10 are restored and killed by new shapes; new rows qr1 to qr13 and qp1 (quote refusal), ld1 to ld5 (link definitions), h1 to h5 (HTML), x1 and x2 (tab expansion), q4 and q6. The reviewer's q1 to q3 (link-definition title and quote-prefix edits) are obsolete because that code is now one refusal, covered by ld1 to ld5. w4 (its seam, the quote branch of the item paragraph line, was dead code and is deleted) and w23 (raw start inside an HTML block: a refuse-only conservatism, no false ok found, extra acceptances correct) are retired, not equivalent-claimed. Full runner result: see the CHANGELOG entry of this round.
