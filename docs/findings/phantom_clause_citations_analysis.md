# Phantom clause citations — per-citation analysis and mechanical repair plan

**Revision:** 1
**Last modified:** 2026-12-07T00:10:00Z

Analysis of the six phantom clause citations measured in
`docs/findings/phantom_clause_citations_2026-12-03.md`. That file measured the
gap and deliberately left two questions open ("whether each is a typo for a
sibling clause … or a removed clause left dangling. Establishing which requires
reading each of the 41 citation sites, which is a tracked repair, not a claim").

This file answers both questions for every site, with the quote and the
evidence. It changes no governance text: repairing it needs an operator decision
(§11.4.66), so what follows is the analysis plus a repair plan precise enough to
execute mechanically.

## 0. Snapshot identity (read this before using any line number)

The working tree was **under concurrent modification while this analysis ran**: a
sibling session committed `f489be50` → `c1b82eac` and rewrote the corpus between
two of my measurement passes, moving the very lines this file cites (e.g. the
`231(G)` site moved `12563` → `12767`). Every figure below is therefore one
snapshot, stated here so it can be reproduced or refuted:

| field | value |
| --- | --- |
| `git rev-parse --short HEAD` | `c1b82eac` |
| `Constitution.md` sha256 (first 16) | `5c28789fbdfdeb3a` |
| measured at | `2026-12-07T00:08Z` (Europe/Belgrade, `+01:00`) |
| anchors found by the splitter | 272 |

**Line numbers are a snapshot aid, not the repair key.** Each repair target in
§3 is identified by a unique search string; a repairer must locate by the string
and treat the number as corroboration. To re-check the snapshot:

```
grep -n -F '11.4.231(G)' Constitution.md     # expect exactly 1 hit
grep -n -F '11.4.279(H)' Constitution.md     # expect exactly 1 hit
grep -rn -F '11.4.167(K)' docs/scripts       # expect 3 hits in 2 files
grep -rn -F '11.4.279(G)' docs/scripts scripts/jev tests/jev   # expect 7 hits in 5 files
```

## 1. Instruments and control needles (§11.4.201(7)(b), §11.4.273)

No number in this file was trusted before the instrument that produced it was
proven able to see.

**Instrument A — clause-letter extractor.** Split `Constitution.md` on
`^### §(11\.4\.\d+)`, then within a section collect every line matching
`^\*\*\(([A-Z])\)`. Control needle ("if your set is EMPTY your instrument is
blind"):

```
11.4.231 line 11431 clauses ['A', 'B', 'C', 'D', 'E', 'F']
11.4.279 line 12551 clauses ['A', 'B', 'C', 'D', 'E']
11.4.167 line 10074 clauses ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H']
```

Non-empty, and it independently reproduces the finding's clause sets. Note that
`§11.4.231` also defines `(D.1)` and `(F.1)`–`(F.5)` — nested sub-clauses at
`**` heading level — which matters when judging whether a letter "exists".

**Instrument B — citation scan.** `git ls-files`, every tracked file that is text
(NUL probe over the first 4 KiB, files > 6 MB skipped), regex
`§11\.4\.(167|231|279)\s*\(([A-Z])(?:\.\d+)?\)`, excluding `docs/research/`,
`submodules/`, `.remember/` and any path containing `fixtures`.

*Retracted first attempt:* the pattern without a required closing paren
(`\(([A-Z])`) matched the `(U` of "(User mandate …" and invented 8 sites on a
non-existent `§11.4.231(U)`. Requiring `\)` after the letter fixed it. Only the
corrected instrument's figures are reported.

**Instrument C — history sweep ("was the clause REMOVED?").** For each letter,
`git log -S'**(L)' -- Constitution.md` lists every revision in which the count of
that clause-heading literal changed — which necessarily includes a revision that
*removed* such a heading. Each such revision's `Constitution.md` was then split
by Instrument A and the cited anchor's clause set recorded. Control needle — a
letter that provably exists must show PRESENT in the same sweep:

```
CONTROL §11.4.167(H): commits checked=16  PRESENT-in=14
CONTROL §11.4.231(F): commits checked=39  PRESENT-in=25
CONTROL §11.4.279(E): commits checked=49  PRESENT-in=14
```

Against that control:

```
PAIR §11.4.167(I) NEVER PRESENT in any of the 9 traversal commits checked
PAIR §11.4.167(K) NEVER PRESENT in any of the 4 traversal commits checked
PAIR §11.4.231(G) NEVER PRESENT in any of the 27 traversal commits checked
PAIR §11.4.279(F) NEVER PRESENT in any of the 39 traversal commits checked
PAIR §11.4.279(G) NEVER PRESENT in any of the 27 traversal commits checked
PAIR §11.4.279(H) NEVER PRESENT in any of the 16 traversal commits checked
```

Corroborated directly at the three revisions that carried these citations when
they were written — `9ebbf98d`, `b952bc5d`, `6374feb7` — each of which holds
`§11.4.167` = A–H, `§11.4.231` = A–F (+D.1), `§11.4.279` = A–E.

**Result: no clause letter was ever removed, and none of the six ever existed.**
Question (b) from the finding is answered negatively for all six — not one is a
dangling reference to a deleted clause.

**Count reconciliation with the finding.** The finding reports one file fewer per
citation than a naive scan: its own table contains all six strings and was
excluded from its own scan. Excluding that file reproduces its numbers exactly
(13 / 7 / 7 / 1 / 3 / 7). The finding's scan was Markdown-only; the scan here
covers every tracked text file, which adds the code and test sites the finding
said it had not measured (`279(G)`: 7 of its 12 sites).

## 2. The 81 sites, by role

The role a site plays decides whether it is a defect. Classes:

| class | meaning | action |
| --- | --- | --- |
| **A** live | a claim that rests on the non-existent clause | **repair** |
| **B** stale carrier | `CLAUDE_ANCHORS_FULL.md` still carries pre-correction text | **repair** |
| **C** correction note | quotes the phantom in order to state it is wrong | leave (rewriting makes it self-contradictory) |
| **D** `[sic]` quote | operator wording preserved on purpose (§11.4.6) | leave |
| **E** historical | CHANGELOG / amendment-log record of what was true then | leave (add a new entry instead) |
| **F** measurement | the finding table, the owed-gate row, the gate contract | leave |
| **G** mirror | regenerated `.html` / `groups/` / `progressive/rules/` / `.md` twin of A–D | fix only by regeneration/lockstep |

| citation | A | B | C | D | E | F | G | total |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `167(I)` | 0 | 4 | 11 | 5 | 3 | 3 | 5 | 31 |
| `167(K)` | 3 | 0 | 0 | 0 | 5 | 1 | 0 | 9 |
| `231(G)` | 1 | 0 | 0 | 0 | 0 | 1 | 11 | 13 |
| `279(F)` | 0 | 0 | 0 | 0 | 2 | 1 | 0 | 3 |
| `279(G)` | 7 | 0 | 0 | 0 | 4 | 1 | 0 | 12 |
| `279(H)` | 1 | 0 | 0 | 0 | 0 | 1 | 11 | 13 |
| **total** | **12** | **4** | **11** | **5** | **14** | **8** | **27** | **81** |

**The load-bearing conclusion: "13 files are phantom" does not mean 13 files must
be edited.** The real defect is 12 live lines (7 files) + 4 stale carrier lines
(1 file) = **16 lines in 8 files**. The other **65 sites must be left alone**; a
blind `167(I)` → `167(C)` substitution would turn "Older citations of
"§11.4.167(I)" … mean this clause (C)" into nonsense and would rewrite committed
history.

## 3. Per-citation verdicts

### 3.1 `§11.4.167(I)` — 31 sites / 21 files

**Anchor defines:** (A) one item = one work-stream, (B) CoW duplication, (C) own
branch + own tags, separate until approved, (D) trunk merged into every stream,
(E) submodule cascade, (F) build/device queues, (G) quality gauntlet,
(H) resumable stream lifecycle.

**Verdict: TYPO for `§11.4.167(C)` — already repaired in the canonical text, still
live in one stale carrier.** Not a removed clause (Instrument C). Class A is
empty: **no live citation remains in any canonical text or code.**

The mapping is stated as fact inside the corpus, three times:

* `Constitution.md:10320` (§11.4.167(C) amendment note) — *"Older citations of
  "§11.4.167(I)" for this rule mean this clause (C); §11.4.167 has clauses (A) to
  (H) only."*
* `Constitution.md:12985` (§11.4.288(C.4)) — *"Citation correction: several
  anchors cite "§11.4.167(I)" for the no-merge-until-approved rule; §11.4.167 has
  clauses (A) to (H) only and that rule is clause (C); the citations are corrected
  to (C)."*
* `CHANGELOG.md:1968` — *"citations of the non-existent "§11.4.167(I)" in
  §11.4.188, §11.4.195 and §11.4.211 corrected to (C) (the verbatim operator
  quote in §11.4.195 keeps its wording with a `[sic]` note)."*

The corrected canonical sentence is in place — §11.4.188's honest boundary reads
*(that stays §11.4.167(C)/§11.4.40/§11.4.41 no-merge-until-approved)*.

**The one remaining defect: `CLAUDE_ANCHORS_FULL.md`, four identical copies**
(`:3321`, `:4432`, `:5224`, `:5892`) of the §11.4.188 block, all still
pre-correction:

> *"…and it is NOT the approval-gated back-merge TO trunk (that stays
> §11.4.167(I)/§11.4.40/§11.4.41 no-merge-until-approved)."*

That file is a declared carrier (README: *"Full anchor text for Claude Code"*;
`scripts/fastcycle/tests/test_core_ondemand_red.sh:315` counts it among the 10
carrier files). `Constitution.md`'s own copy of the same sentence says `(C)`, so
the carrier has drifted from its source. No generator writes it (a `grep` over
`scripts/**/*.{sh,py}` finds no writer), so it is hand-maintained — which is
exactly why the earlier correction missed it. It is also holding **four duplicate
copies** of the same anchor block, which is why one stale sentence became four.

The 27 other sites are not defects: 11 correction notes, 5 `[sic]` quotes (the
operator's wording at §11.4.195 is preserved with *"[sic: clause (C); see
§11.4.288(C.4)]"*), 3 historical, 3 measurement, 5 mirrors of those.

### 3.2 `§11.4.167(K)` — 9 sites / 8 files

**Verdict: TYPO for `§11.4.167(H)`.** Not a removed clause.

The citation claims authority for *the single source of truth for "is this track
owed / what state is it in"*. Clause (H) is verbatim that:

> **(H) Resumable, data-safe stream lifecycle.** A stream registry (single source
> of "is this stream owed?", composes §11.4.116 / §11.4.147) tracks each
> stream's branch, base tag, build/out state, last-trunk-merge, and
> merge-approval state.

Live sites (3 lines / 2 files — all class A):

* `docs/scripts/multitrack_registry.md:20` — *"**Authority:** constitution
  §11.4.167(K) / §11.4.116 / §9.2 / §11.4.6"*
* `docs/scripts/multitrack_registry.md:26` — *"`.ws_state/streams.tsv` — the
  §11.4.167(K) single source of truth for "is this track owed / what state is it
  in"."* (wrapped across two source lines in the file)
* `docs/scripts/README.md:218` — *"…the §11.4.167(K) single source of truth for
  "is this track owed / what state is it in"."*

The wording is a near-quote of (H)'s own parenthetical, which is what makes this
mapping decidable rather than a guess.

The five `docs/amendment-log/status-summary-*.md` sites are historical and record
an **earlier** remediation of this same string — *"I1 §11.4.167(K)→bare
§11.4.167 unresolvable-cross-layer-cite"*. That row is itself the proof that this
phantom was found once before and the fix never reached `docs/scripts/*`. Leave
those rows as written; they are the record.

### 3.3 `§11.4.231(G)` — 13 sites / 13 files

**Verdict: INVENTED reference.** The letter never existed (27 traversal commits).
One authored parenthetical, propagated to 11 mirrors by regeneration.

Canonical and only authored site — `Constitution.md:12767`, inside
§11.4.279(E)(3):

> *"(3) From that moment every decision-model rule applies: the detection-first
> record (A), per-agent wiring with stated coverage gaps (§11.4.280), **the
> §11.4.231(G)/(C) exclusions (no review, merge, finding-layer, QA, readiness,
> evidence or verifier decision is ever served)**, the §11.4.277 validation gate
> before any gating use, …"*

Why it is not a typo with an obvious correction:

* §11.4.231's clauses are (A) lightest-capable-first, (B) dynamic mid-flight
  switching, (C) always-on composition, (D) honest boundary, (D.1) haiku
  prohibition, (E) hard pins override, (F) effort tiers. The only clause that
  *excludes* scopes is **(E)** — *"HARD PINS OVERRIDE THIS DEFAULT FOR THEIR
  SCOPES … review and merge-conflict-resolution are NOT eligible for
  sonnet/opus-by-complexity dispatch"*. It covers exactly two of the seven
  classes the parenthetical names.
* The other five classes (finding-layer, QA, readiness, evidence, verifier) have
  **no home anywhere in §11.4.231**; this parenthetical is where they are
  defined.
* The project's own code treats **§11.4.279(E)(3)**, not §11.4.231, as the home of
  the list: `scripts/decisions/decisions_engine.py:62` (*"§11.4.279(E)(3):
  review, merge, finding-layer, QA, readiness, evidence and verifier decisions are
  never …"*) and `:179` (`"anchor": "§11.4.279(E)(3)
  (review/merge/finding/QA/readiness/evidence/verifier are never served)"`).
* Nothing else in the corpus enumerates those classes (`grep 'ever served'` →
  this sentence, its mirrors, `decisions_engine.py`,
  `docs/manuals/decisions_wizard_manual.md:84`).

The letter therefore cannot be resolved mechanically. The repair is a governance
decision (§11.4.66) between two honest options that both preserve the meaning:

1. **Narrow it to what §11.4.231 actually says** — replace
   `the §11.4.231(G)/(C) exclusions` with
   `§11.4.231(E) removes review and merge from the ladder, and the remaining
   exclusions are defined by this clause`; or
2. **Drop the §11.4.231 reference** and cite `§11.4.284(D)` (decision models
   never generate) for the decision-layer half.

The 11 mirror sites (`AGENTS.md:1933`, `CLAUDE.md:695`, `GEMINI.md:674`,
`QWEN.md:599`, `groups/project-lifecycle-and-release.md:1753`,
`progressive/rules/11.4.279.md:13` and five `.html` twins) must **not** be edited
by hand — they regenerate from the canonical sentence.

### 3.4 `§11.4.279(F)` — 3 sites / 3 files (historical only)

**Verdict: INVENTED reference inside a historical record. No text repair.**

The only substantive site is `CHANGELOG.md:1729`, a v72.1 review-round narration:

> *"…docs disagree on whether `JEV_GATE=off` records its use (canon §11.4.279(F)
> says it logs nothing, the user manual says gate-off.log)."*

§11.4.279 defines A–E. Its only statement about `JEV_GATE=off` is the
"No escape hatch" line: *"no env kill-switch for detection itself (runtime
kill-switch `JEV_GATE=off` governs enforcement only, never detection)"* — which
says nothing about logging. **The canon never said "it logs nothing" at any
clause letter**; that reviewer's premise was wrong at the time. The manual's
behaviour is what shipped (`docs/jev/governance-guide.md:96`: *"Each use is
appended to `gate-off.log` …"*, citing §11.4.279 with no clause letter;
`scripts/jev/jev-status.sh:475` counts that log).

A CHANGELOG entry is a record of a past review round, not a live citation.
Rewriting it would falsify the record. Leave it; if it must be marked, add a new
CHANGELOG entry rather than editing the old one.

### 3.5 `§11.4.279(G)` — 12 sites / 7 files — **the only citation with code sites**

**Verdict: INVENTED reference to a clause that was never written. Highest value of
the six: 7 of its 12 sites are executable or executable-adjacent.**

The sites assert that §11.4.279(G) *reserves* exit codes 1 and 4 and documents the
whole 0–5 contract:

* `scripts/jev/bootstrap.sh:57` — *"# Exit codes (§11.4.279(G); 2 is never a
  pass):"*
* `scripts/jev/bootstrap.sh:59` — *"#   1 a stage failed (reserved by
  §11.4.279(G); NOT emitted by this script: …)"*
* `scripts/jev/bootstrap.sh:64` — *"#   4 clone fallback refused (reserved by
  §11.4.279(G); NOT emitted by this script)"*
* `docs/scripts/bootstrap.md:53` — *"## Exit codes / failure contract
  (§11.4.279(G); 2 is never a pass)"*
* `docs/scripts/bootstrap.md:15` — the auto-generated **table-of-contents link**
  to that heading (a dead anchor if the heading is renamed without regenerating
  the TOC):

  ```
  - [Exit codes / failure contract (§11.4.279(G); 2 is never a pass)](#exit-codes-failure-contract-114279g-2-is-never-a-pass)
  ```
* `docs/scripts/jev-probe.md:58` — *"Exit `2` is never a pass (§11.4.279(G))."*
* `tests/jev/test_bootstrap_header_truth.sh:6` — *"#   H3  the header lists every
  exit code of §11.4.279(G): 0 1 2 3 4 5"* — comment only; the H3 assertions parse
  the header body and never match the citation string, so the comment can be
  corrected without touching them

No anchor reserves 1/4/5. Exhaustive check of exit-code statements across the Jev
anchors:

```
§11.4.277:12436  (A.1) Exit codes of `llmctl validate` … : 0 … 1 … 2
§11.4.281:12623  Refinement note (2026-11-12) … exit code … 5 = endpoints detected but none usable
§11.4.291:12907  Exit statuses of `llmctl capacity --json`: 0 … 75 … 3
```

§11.4.281 is the wizard's own anchor and defines A–E: the script (A), the
interactivity contract (B), the trigger (C), the CLI entry (D), the gate (E) — and
never enumerates an exit-code table. The 0/1/2/3/4/5 contract exists only in the
script header itself (documented per §11.4.18) plus the 2026-11-12 refinement
note that introduced exit 5. The doctrine the citation leans on — "cannot
determine is never a pass" — is real but lives at §11.4.201(6) (FALSE-NULL) and in
§12.9's explicit four-code contract.

Repair options (operator decision):

1. **Re-point** to the anchors that do hold the doctrine:
   `(§11.4.281; exit-code contract per §11.4.201(6))`; or
2. **Land the missing clause** so the citations become true, as a new clause (F)
   in §11.4.281 (its next free letter) rather than in §11.4.279 — the contract is
   the wizard's. Larger, and it is governance editing.

Either way `scripts/jev/bootstrap.sh` and `docs/scripts/bootstrap.md` move in the
**same** commit (§11.4.18: in-source block + external guide), the guide's TOC is
regenerated, and `tests/jev/test_bootstrap_header_truth.sh` stays green.

### 3.6 `§11.4.279(H)` — 13 sites / 13 files

**Verdict: INVENTED reference; the intended target is §11.4.279's honest boundary,
clause (E)(6).**

Canonical and only authored site — `Constitution.md:13011`, inside §11.4.289's
"Why a new anchor" paragraph:

> *"§11.4.187 and §11.4.279(H) say a hermetic green proves a contract, not live
> behaviour; …"*

The §11.4.187 half is exact and checkable in the same corpus — §11.4.187's honest
boundary reads: *"a mock-driven GREEN proves the spawn/resume/fallback CONTRACT,
never live-quota behaviour, and the two are never conflated or substituted for
each other."*

The §11.4.279 half exists too, but at **(E)(6)**:

> *"(6) Honest boundary (§11.4.6): this clause mandates the mechanism and claims
> NO live measurement. … NOT claimed: correctness beyond fixtures, a measured
> token-reduction proof from a real hosted run, behaviour under provider timeouts
> (UNCONFIRMED), enforcement …"*

"correctness beyond fixtures" is precisely "a hermetic green proves a contract,
not live behaviour", so `(H)` is the wrong letter for a real statement.
**Recommended repair: `§11.4.279(E)(6)`.** The 11 mirrors regenerate.

## 4. Mechanical repair plan

**Order: canonical → derived → carriers. Never history.**

### Step 1 — the 16 lines in 8 files (locate by the search string, not the number)

| # | file : line (snapshot) | locate by this unique text | replacement |
| --- | --- | --- | --- |
| 1 | `Constitution.md:12767` | `§11.4.231(G)/(C) exclusions` | §3.3 option 1 or 2 |
| 2 | `Constitution.md:13011` | `§11.4.279(H)` | `§11.4.279(E)(6)` |
| 3 | `docs/scripts/multitrack_registry.md:20` | `constitution §11.4.167(K)` | `constitution §11.4.167(H)` |
| 4 | `docs/scripts/multitrack_registry.md:26` | `the §11.4.167(K) single source` | `the §11.4.167(H) single source` |
| 5 | `docs/scripts/README.md:218` | `the §11.4.167(K) single source` | `the §11.4.167(H) single source` |
| 6 | `docs/scripts/bootstrap.md:53` | `## Exit codes / failure contract (§11.4.279(G)` | per §3.5 |
| 7 | `docs/scripts/bootstrap.md:15` | the TOC line quoting the same heading | **regenerate the TOC**, do not hand-edit |
| 8 | `docs/scripts/jev-probe.md:58` | `never a pass (§11.4.279(G))` | per §3.5 |
| 9 | `scripts/jev/bootstrap.sh:57` | `# Exit codes (§11.4.279(G)` | per §3.5 |
| 10 | `scripts/jev/bootstrap.sh:59` | `reserved by §11.4.279(G)` | per §3.5 |
| 11 | `scripts/jev/bootstrap.sh:64` | `reserved by §11.4.279(G)` | per §3.5 |
| 12 | `tests/jev/test_bootstrap_header_truth.sh:6` | `exit code of §11.4.279(G)` | per §3.5 |
| 13–16 | `CLAUDE_ANCHORS_FULL.md:3321,4432,5224,5892` | `§11.4.167(I)/§11.4.40/§11.4.41` | `§11.4.167(C)/§11.4.40/§11.4.41` |

Rows 3–12 touch §11.4.18 script documentation, so in-source block and external
guide land together (rows 6–9 and 9–11 are those pairs). Row 12 is a comment only
— verify by running the test after editing. Rows 13–16 are one sentence in four
copies: a `sed -i` on that single string is safe there (it appears nowhere else in
that file) and should be followed by a duplicate-block check, since four copies of
one anchor is a separate §11.4.227(B) smell.

### Step 2 — regenerate the derived carriers (never hand-edit them)

```
python3 scripts/anchors/constitution_generate.py generate --source Constitution.md \
        --groups-dir groups --index-out constitution_index.yaml
python3 progressive/generate_split.py
scripts/testing/sync_governance_twins.sh
```

Confirm with `cm_constitution_index_fresh.sh`, `generate_split.py --check`,
`sync_governance_twins.sh --check`.

### Step 3 — the four hand-maintained `.md` twins

`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `QWEN.md` are lockstep mirrors with no
generator in this tree (`grep` over `scripts/**/*.{sh,py}` finds no writer). The
`231(G)` sentence at `AGENTS.md:1933`, `CLAUDE.md:695`, `GEMINI.md:674`,
`QWEN.md:599` and the `279(H)` sentence at `AGENTS.md:2017`, `CLAUDE.md:779`,
`GEMINI.md:746`, `QWEN.md:683` take the same wording as rows 1–2. Mechanical
check afterwards: `grep -c` for `231(G)` and `279(H)` must be 0 in all four, and
the new string present exactly once each.

### Step 4 — do NOT touch (65 sites)

| class | sites | why |
| --- | --- | --- |
| C — correction notes | 11 | they quote the phantom to explain it; rewriting makes them self-contradictory |
| D — `[sic]` quotes | 5 | §11.4.6 — a verbatim operator quote is not repaired |
| E — historical (CHANGELOG, amendment log) | 14 | add a NEW entry instead of editing the record |
| F — measurement / gate docs | 8 | the finding table, the owed-gate row, the gate contract |
| G — mirrors of C/D/E/F | 27 | regenerated with the sources, never edited individually |

### Step 5 — the gate this analysis makes buildable (`OWED-GATE-155`)

The registered deferral's stated blocker is *"no clause-letter extractor per anchor
exists in-repo"*. **Instrument A is that extractor** — ~15 lines, no dependency.
The deferral row already anticipates the classification requirement
(`scripts/gates/gate_ledger_deferrals.tsv:289`: *"golden-FALSE: a historical
quotation marked [sic] or an explicit correction note"*), so the exclusion set is
not an invention of this file. The gate must:

1. Build the clause-letter set per anchor (Instrument A);
2. Scan for citations (Instrument B) and **classify every site first** — without
   classification the gate fires on 65 legitimate sites, a false-positive refusal
   that §11.4.201(1) rates as serious as a false negative, and which trains the
   next agent to bypass it;
3. Skip classes C, D, E, F (and the mirrors that regenerate from them);
4. FAIL on classes A and B. Golden-TRUE: a fresh `§11.4.231(G)` in a live
   sentence. Golden-FALSE (§11.4.107(10)): every class C and D site above.

## 5. Honest boundary (§11.4.6)

Established with captured evidence: all six citations point at clause letters that
never existed in **any** revision (Instrument C, control-needled); `167(I)`→(C)
and `167(K)`→(H) are decidable from in-corpus statements and verbatim wording;
`279(H)`→(E)(6) is decidable from the honest-boundary text it paraphrases;
`231(G)` and `279(G)` have **no** decidable sibling, so their repair is an operator
decision (§11.4.66) between the options in §3.3 and §3.5, not a substitution.

Not claimed:

* that these mappings are the *author's* intent — they are the only targets the
  corpus supports, and the two decidable ones are proven by the corpus's own
  statements;
* that the snapshot is the current tree — it is `c1b82eac` / `Constitution.md`
  sha256 `5c28789f…` at `2026-12-07T00:08Z`, and the tree was moving while this
  was written (§0). Re-run the four `grep` commands in §0 before repairing;
* that the derived carriers are fresh — only that they are derived and must be
  regenerated after Step 1;
* that `CM-PHANTOM-CLAUSE-CITATION-RESOLVES` exists — it does not
  (`OWED-GATE-155`); Step 5 specifies it, it does not ship it;
* that this file decides any governance text — Steps 1–3 need an operator
  decision (§11.4.66) because they edit governance text.
