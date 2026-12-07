# Escape-ratchet baseline — the evidence for the one operator decision (CON-629 / CON-642)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:16Z |
| Status | active |

## Table of contents

- [0. The decision is the operator's — this document does not make it](#0-the-decision-is-the-operators-this-document-does-not-make-it)
- [1. What the metric counts (read from the gate, with line numbers)](#1-what-the-metric-counts-read-from-the-gate-with-line-numbers)
- [2. The measured current value(s), with the exact commands](#2-the-measured-current-values-with-the-exact-commands)
- [3. Does the underlying record set exist? Partly — and the part that matters does not](#3-does-the-underlying-record-set-exist-partly-and-the-part-that-matters-does-not)
- [4. What a baseline would actually enforce today: nothing](#4-what-a-baseline-would-actually-enforce-today-nothing)
- [5. Options for the operator (§11.4.66) — cost, protection, and what each does not cover](#5-options-for-the-operator-11466-cost-protection-and-what-each-does-not-cover)
- [6. Two adjacent defects measured while producing this evidence](#6-two-adjacent-defects-measured-while-producing-this-evidence)
- [7. Reproduction](#7-reproduction)
- [8. Honest boundary (§11.4.6)](#8-honest-boundary-1146)
- [9. Related records](#9-related-records)

## 0. The decision is the operator's — this document does not make it

`scripts/gates/escape_ratchet_baseline.txt` reads `OPERATOR_DECISION_PENDING`, and it still reads that
after this document was written. **No baseline value was chosen here, and none was written to the
config.** The initial ceiling of the §11.4.238 escape ratchet is an operator decision under §11.4.66,
tracked as workable item `CON-629`; this document exists so that decision can be made against measured
facts instead of against the gate's one-line SKIP.

What this document *does* is measure the thing the decision needs, and report that **the honest answer
is not "a number"**: the ratchet has a populated ledger, a proven gate, and — as of this measurement —
**zero data points**, because the only recorded cycle reports `manual_qa_ran: false`. Any integer put
in that file today changes nothing observable (`§4`). That is the finding.

## 1. What the metric counts (read from the gate, with line numbers)

Source: `scripts/gates/cm_escape_ratchet.sh` (434 lines). Anchors: §11.4.238 (`Constitution.md`,
`### §11.4.238`, line 11561) and its EXTENSION (the FR-043/FR-044 schema + ratchet).

| Line(s) | What it establishes |
| --- | --- |
| 72 | `BASELINE="$SELF_DIR/escape_ratchet_baseline.txt"` — the ceiling is a **checked-in text file next to the gate**, one non-comment line. |
| 79 | `CHANNELS_ESCAPE_EXEMPT="automated_seam"` — the ONLY channel that is not an escape. |
| 80 | `CHANNELS_ALL="automated_seam manual_qa operator end_user agent_inspection"` — the closed channel set (§11.4.238 EXTENSION (1)). |
| 183, 190, 194 | Row refusals: off-closed-set channel, `none` without a written `justification`, `authored_by == produced_by` (producer self-attestation). |
| 218 | A missing ledger is `LEDGER FAIL` / exit 2 — not a silent pass. |
| 225 | `OPERATOR_DECISION_PENDING` → `BASELINE SKIP`, **exit 0** (the state today). |
| 249 | No cycle row at all → `CYCLE SKIP`, exit 0. |
| 253–255 | A cycle with defect rows but no closing `cycle` row → `CYCLE FAIL`. |
| 259 | `_esc` = defect rows in the cycle whose `channel != automated_seam` — **the escape count**. |
| 261 | `_caught` = defect rows whose channel **is** `automated_seam`. |
| 263 | `_none` = rows with `should_have_been_caught_by: none` — **tallied separately, never merged** (§11.4.238 EXTENSION (4)). |
| 269 | The always-printed `REPORT` line: `cycle`, `baseline`, `escapes`, `caught_by_automated_seam`, `classified_none`. |
| 273 | `manual_qa_ran: false` → `NODATA SKIP`: **no data point**, baseline unchanged even under `--ratchet` (§11.4.238 EXTENSION (3)). |
| 277 | `escapes > baseline` → `RATCHET FAIL`, exit 1. |
| 282 | `escapes < baseline` → PASS; only with `--ratchet` does it rewrite the baseline line. |

So the number the operator is being asked for is: **the maximum count of non-`automated_seam` defect
records a single recorded cycle may contain before the release seam refuses.** It is a per-cycle
escape **count**, never a ratio, never a percentage, and it is compared only against a cycle that also
recorded `manual_qa_ran: true` plus an `artifact_fingerprint`.

The gate's own logic is proven, not assumed: `bash scripts/gates/cm_escape_ratchet.sh --selftest` →
`SELFTEST SUMMARY pass=13 fail=0`, and the §1.1 paired mutation
`bash scripts/gates/cm_escape_ratchet_mutation_test.sh --quiet` → `total: PASS=10 FAIL=0`, `RESULT: PASS`.
The missing piece is data, not code.

## 2. The measured current value(s), with the exact commands

Ledger: `docs/requests/discovery_channel.jsonl` (3,182 bytes, sha256 prefix `48a27f8d8e0ebc02`,
8 JSONL rows, 0 malformed). Measured by parsing it directly — not by trusting the gate's own summary —
with a control needle per §11.4.273:

```bash
python3 - <<'EOF'
import json,collections,hashlib
raw=open('docs/requests/discovery_channel.jsonl',encoding='utf-8').read()
rows=[json.loads(l) for l in raw.split('\n') if l.strip() and not l.startswith('#')]
d=[r for r in rows if r['event']=='defect']
print('rows',len(rows),'events',dict(collections.Counter(r['event'] for r in rows)))
print('cycles',dict(collections.Counter(r['cycle'] for r in rows)))
print('defects',len(d),'channels',dict(collections.Counter(r['channel'] for r in d)))
print('escapes',sum(1 for r in d if r['channel']!='automated_seam'))
print('classified_none',sum(1 for r in d if r['should_have_been_caught_by']=='none'))
for r in rows:
    if r['event']=='cycle': print('cycle_row',r['cycle'],'manual_qa_ran=',r['manual_qa_ran'])
print('NEEDLE present(agent_inspection)=',sum(1 for r in d if r['channel']=='agent_inspection'))
print('NEEDLE absent(zzz_no_such_channel)=',sum(1 for r in d if r['channel']=='zzz_no_such_channel'))
EOF
```

Measured output:

```text
rows 8 events {'defect': 7, 'cycle': 1}
cycles {'overnight-2026-12-03': 8}
defects 7 channels {'agent_inspection': 6, 'operator': 1}
escapes 7
classified_none 1
cycle_row overnight-2026-12-03 manual_qa_ran= False
NEEDLE present(agent_inspection)= 6
NEEDLE absent(zzz_no_such_channel)= 0
```

The gate agrees, when handed a baseline it would otherwise enforce:

```bash
printf '7\n' > /tmp/base7.txt && bash scripts/gates/cm_escape_ratchet.sh --baseline /tmp/base7.txt
```

```text
REPORT	cycle=overnight-2026-12-03	baseline=7	escapes=7	caught_by_automated_seam=0	classified_none=1
ESC-VERDICT	NODATA	SKIP	cycle 'overnight-2026-12-03' recorded manual_qa_ran=false — NO DATA POINT (FR-044). Baseline unchanged at 7; a zero from a cycle nobody inspected is not a measurement.
```

**Current measured values: recorded cycles = 1. Data points = 0. Recorded defects = 7. Escapes =
7 (`agent_inspection` 6, `operator` 1). Caught by `automated_seam` = 0. `classified_none` = 1 (a
justified vendored-upstream defect, row 6).**

## 3. Does the underlying record set exist? Partly — and the part that matters does not

Stated plainly, because this is the load-bearing answer:

1. **The ledger exists and is populated** — one cycle, seven real out-of-band discoveries, each with a
   closed-set channel, a `should_have_been_caught_by` seam (six name a specific missing check) or a
   written `none` justification, and a verifier-seam `authored_by` distinct from `produced_by`. The
   §11.4.238 EXTENSION (1) schema is satisfied by every row.
2. **The cycle's manual-QA flag is `false`.** `docs/requests/discovery_channel.jsonl` row 7 records
   `manual_qa_ran: false`. Under §11.4.238 EXTENSION (3) that cycle is **NO DATA POINT** — correctly,
   because nobody ran a manual pass in `overnight-2026-12-03`. Both commits that ever touched the
   ledger (`ab2eca42`, `e324a532`) contain **zero** `manual_qa_ran: true` rows; measured with
   `git show <commit>:docs/requests/discovery_channel.jsonl | grep -c 'manual_qa_ran": *true'` → `0`
   for each. **There has never been a data point.**
3. **No writer seam exists.** `grep -rln "discovery_channel" --include=*.sh --include=*.py docs scripts tests`
   returns exactly two files: the gate and its selftest. Nothing appends records; the ledger is
   hand-written today, which is why the second cycle never appeared.
4. **No retrospective channel data exists either.** Neither tracker carries a discovery-channel field:
   `docs/Issues.md` has 551 `## KEY-NNN` item headings and `docs/Fixed.md` 54, and the count of
   `**Discovery-Channel:` style lines in each is **0** (the trackers' 13 + 8 mentions of the word
   "channel" are the *release-command* channel census of `tests/release/channels.tsv`, an unrelated
   sense). `docs/Fixed.md` contains 0 occurrences of "manual qa". So the historical escapes cannot be
   reconstructed from the trackers without inventing channel labels — which §11.4.6 forbids.

## 4. What a baseline would actually enforce today: nothing

Measured, both directions, using temporary baseline files (`/tmp/base7.txt`, `/tmp/base0.txt`) so the
real config was never touched:

| Baseline chosen | `escapes` | Verdict | Exit |
| --- | --- | --- | --- |
| `OPERATOR_DECISION_PENDING` (today) | — | `BASELINE SKIP` | 0 |
| `7` (today's measured count) | 7 | `NODATA SKIP` — no data point | 0 |
| `0` (strictest possible) | 7 | `NODATA SKIP` — no data point | 0 |

Even a ceiling of zero does not refuse, because the false-null guard fires first. So the audit's
finding — "a SKIP is not a PASS, the ratchet is not protecting anything" — is correct, and it is
**not fixed by choosing a number**. Three preconditions are missing, independently of the operator's
choice: a cycle that actually records `manual_qa_ran: true`, a verifier-seam writer that appends
records so such cycles exist at all, and a seam that runs the gate (see the last paragraph of §5).

## 5. Options for the operator (§11.4.66) — cost, protection, and what each does not cover

Each option is a complete decision; none is applied by this document.

**Option 1 — Pin today's measured `7` as a monotone-decrease adoption snapshot.**
Write `7` to `scripts/gates/escape_ratchet_baseline.txt`, recording that the value comes from a cycle
that is *not* a data point (an explicit, visible adoption exception, in the §11.4.135(5) style the
§11.4.238 EXTENSION grounds itself in). *Protects:* the moment any cycle records `manual_qa_ran: true`,
growth past the 7 known out-of-band discoveries refuses, and `--ratchet` can only lower. It encodes
"we start from the debt we actually have". *Costs:* the ceiling is derived from a no-data-point cycle,
so the exception must be written down and is itself reviewable; and it currently protects nothing
until a real cycle exists. *Does not cover:* a regime that finds **more** than 7 escapes in its first
real cycle would be refused for telling the truth — the operator should expect that first refusal and
decide in advance whether that is the intended signal (it is, under §11.4.238(A)) or a maturing
regime's growing pains.

**Option 2 — Pin `0`, the target state, and accept the red.**
Write `0`. *Protects:* maximally — §11.4.238(B)'s stated goal ("manual QA finds nothing new") becomes
the enforced ceiling from the first measured cycle, and no escape can ever be absorbed silently.
*Costs:* the first real cycle will refuse almost certainly (7 known escapes already), so the release
seam stays red until the automated regime genuinely catches these classes; §11.4.201(1) warns that a
gate refusing on a legitimate, expected state teaches people to bypass it — and the only bypass here is
`OPERATOR_DECISION_PENDING`, i.e. back to this decision. *Does not cover:* nothing about whether the
regime can reach 0 — it asserts the destination, not a path.

**Option 3 — Keep `OPERATOR_DECISION_PENDING` for this release and fund the three missing
preconditions as tracked work instead.**
Leave the file as it is, and track, as items under `CON-629`: (a) a verifier-seam writer that appends
`defect` rows and one closing `cycle` row per cycle, including the honest `manual_qa_ran` value;
(b) the first cycle whose manual pass actually runs, producing the first data point; (c) wiring
`cm_escape_ratchet.sh` into a real seam — today the only invocation outside the gate and its mutation
test is `tests/gates/test_standalone_canon_gates.sh`, which exercises the SKIP path, so the
"REFUSED at the release seam" language in §11.4.238 EXTENSION (2) has no consumer yet. *Protects:*
nothing in the interim, and says so — the alternative to a SKIP here is an invented metric, which
§11.4.201(8) forbids. *Costs:* the ratchet stays decorative for at least one more cycle, and the
release runbook row must keep reading "AWAITING YOUR DECISION". *Does not cover:* the audit finding
that the ratchet currently protects nothing — it only converts that into visible, tracked work.

Options 1 and 3 compose: Option 1 sets the number now, Option 3's items are still required before that
number can ever refuse anything.

## 6. Two adjacent defects measured while producing this evidence

Reported, not fixed here (out of scope for CON-642, and both belong to their own tracked items):

1. **The documented invocation does not run.** The gate's shebang is `#!/bin/sh` and
   `docs/scripts/cm_escape_ratchet.md` documents `sh scripts/gates/cm_escape_ratchet.sh`, but `sh` is
   `dash` on this host (`/bin/sh -> dash`) and the gate sources `scripts/lib/default_scan_root.sh`, which
   uses bashisms (`local` at line 23, a process substitution `< <(...)` at line 48). Measured:
   `sh scripts/gates/cm_escape_ratchet.sh` → `default_scan_root.sh: Syntax error: redirection
   unexpected`, **exit 2 and no `ESC-VERDICT` line at all** (a caller parsing verdicts sees nothing);
   `bash scripts/gates/cm_escape_ratchet.sh` → the documented SKIP, exit 0. The guide's own honest
   boundary claims dash-portability is "asserted by construction"; for the source step that is not true.
2. **Two stale records around this gate.** `docs/qa/release-readiness.md` line 71 reports the gate as
   `**FAIL** (exit 2)` with `ledger not readable`, and line 139 calls the same condition an "honest
   SKIP" — both predate the ledger landing. `scripts/gates/gate_ledger_deferrals.tsv` line 118
   (`OWED-GATE-087`, `CM-ESCAPE-RATCHET-NO-DATA-POINT-HONEST`) records the blocker as "*no escape-count
   baseline and no `manual_qa_ran` flag are recorded today*" — a baseline file and a `manual_qa_ran`
   flag both exist now, and the gate implements that contract and proves it via `--selftest`, so that
   deferral row is stale in both halves.
3. **The `docs/qa/` index count has drifted.** Before this revision its header claimed `296 documents`
   while the file listed 298 rows and `find docs/qa -name '*.md'` returns 303 Markdown files (still 4
   the index does not list). This revision added one row and set the header to its own row count
   (`299 documents listed`) rather than to the file count; reconciling the 4 unlisted files is not
   attempted here, because the index's generator is not identified (no script writes that file).
   Reachability is unaffected: `python3 scripts/testing/doc_reachability_report.py --check` exits 0
   with 939 in scope, 939 reached, 0 orphans.

## 7. Reproduction

```bash
# the shipped state (expected: BASELINE SKIP, exit 0)
bash scripts/gates/cm_escape_ratchet.sh

# the measurement, ignoring the operator-pending baseline (temp files, config untouched)
printf '7\n' > /tmp/base7.txt && bash scripts/gates/cm_escape_ratchet.sh --baseline /tmp/base7.txt
printf '0\n' > /tmp/base0.txt && bash scripts/gates/cm_escape_ratchet.sh --baseline /tmp/base0.txt

# the gate's own logic, proven
bash scripts/gates/cm_escape_ratchet.sh --selftest
bash scripts/gates/cm_escape_ratchet_mutation_test.sh --quiet
```

## 8. Honest boundary (§11.4.6)

- The escape **count** is a count of *recorded* escapes. It cannot see a defect nobody wrote down, so
  even a green ratchet proves the ratchet was respected — never that the discovery set is complete
  (§11.4.118), which is why §11.4.238's own honest boundary calls the ratchet "a valid necessary
  condition … not sufficient".
- It is a **per-cycle count**, so it tracks the discovery split only if every cycle records both its
  defect rows and one closing `cycle` row with a truthful `manual_qa_ran`. There is no mechanism today
  that forces either; that is defect 3 of §3, not something a baseline repairs.
- Choosing a number is not a claim that the regime can reach it. The number states the ceiling the
  operator will accept; the regime's ability to stay under it is what §11.4.238(C)'s coverage-escape
  loop is for.
- This document makes **no** recommendation by omission: the three options in §5 are presented with
  their costs, and the decision remains `CON-629`'s, recorded under §11.4.66.

## 9. Related records

- `docs/requests/discovery_channel.jsonl` — the ledger this baseline ratchets (§11.4.35 consumer data).
- `docs/Issues.md` `CON-629` — the open operator decision this document supplies evidence for.
- `docs/qa/release-runbook.md` line 152 — the operator-act row that reads "AWAITING YOUR DECISION".
- `docs/scripts/cm_escape_ratchet.md` — the gate's user guide.
- `Constitution.md` §11.4.238 (line 11561) and its EXTENSION; §11.4.66; §11.4.201(1)(8); §11.4.135(5);
  §11.4.261; §11.4.6; §11.4.44.
