# gates / cm_script_docs_ratchet.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T20:56:39Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [What counts as documented — the two floors](#what-counts-as-documented-the-two-floors)
- [Exclusion fence (closed set, §11.4.224(E))](#exclusion-fence-closed-set-114224e)
- [Baseline format and provenance](#baseline-format-and-provenance)
- [Measured baseline (2026-12-04)](#measured-baseline-2026-12-04)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Relationship to the independent audit of 2026-12-04](#relationship-to-the-independent-audit-of-2026-12-04)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_script_docs_ratchet.sh` is the §11.4.18 documentation-debt
ratchet: `CM-SCRIPT-DOCS-RATCHET`.

§11.4.18 requires every script under `scripts/` to carry BOTH an in-source
documentation block AND an external guide at `docs/scripts/<name>.md`. That
requirement was never MEASURED in this repository, so the debt behind it was
free to grow: a script could land with no guide and nothing anywhere would
notice. The count of scripts missing at least one of the two artefacts is large
(measured 2026-12-04: 1155 of 1225 in-scope scripts, 94.3%), and writing them
all in one pass is not a plan — an unmeasured debt is.

This gate is therefore a CENSUS plus a MONOTONE-DECREASING RATCHET, the same
house shape §11.4.227(A) already uses for gate debt
(`scripts/gates/cm_gate_ledger_ratchet.sh` + `gate_ledger_baseline.txt`) and
§11.4.261(C) uses for finding debt
(`scripts/gates/cm_zero_findings_monotone_ratchet.sh` +
`docs/findings/zero_findings_ratchet.tsv`). The debt may be PAID (count falls,
always fine) or HELD (count unchanged, fine). It may not GROW (count rises —
FAIL) and it may not be HIDDEN (a census that cannot run is BLIND, exit 2,
never a clean zero — §11.4.201(6)).

## Prerequisites

* `bash` 4.3 or newer (associative arrays), `find`, `awk`, `sort`.
* The project root must contain `scripts/` (the census population). Its absence
  is BLIND, not "nothing to document".
* `docs/scripts/*.md` is the guide set. Its absence is not an error — every
  script then simply owes its guide, and the ratchet measures that truthfully.
* The checked-in baseline `docs/findings/script_docs_ratchet.tsv`. Its ABSENCE
  is a hard FAIL (`RATCHET_BASELINE_MISSING`), because a debt ceiling nobody
  recorded is the absence of the mechanism, not compliance.

## Usage examples

```bash
# the gate: verdict against the checked-in ratchet (exit 0 PASS / 1 FAIL / 2 BLIND)
bash scripts/gates/cm_script_docs_ratchet.sh

# the same census on another checkout
bash scripts/gates/cm_script_docs_ratchet.sh --root /path/to/project

# just the numbers, no verdict (INFORMATIONAL — this exit is not a PASS, §11.4.1)
bash scripts/gates/cm_script_docs_ratchet.sh --census-only --quiet

# WHICH scripts carry the debt, not just how many (INFORMATIONAL — not a PASS):
# `<path><TAB><missing_insource|missing_guide|missing_both>`, sorted by path
bash scripts/gates/cm_script_docs_ratchet.sh --list-missing --quiet

# seed / regenerate the checked-in baseline from the CURRENT census
bash scripts/gates/cm_script_docs_ratchet.sh --print-baseline --quiet \
    > docs/findings/script_docs_ratchet.tsv

# the paired §1.1 mutation test (16 sub-cases, hermetic)
bash scripts/gates/cm_script_docs_ratchet_mutation_test.sh
```

## Inputs

| Input | Role |
| --- | --- |
| `scripts/**/*.{sh,py,bash,zsh}` | the census population (regular files only) |
| `docs/scripts/<basename>.md` | the guide for one script, keyed on the script's basename without its extension |
| `docs/findings/script_docs_ratchet.tsv` | the checked-in ceiling (`<class><TAB><count>`) |

## Outputs

A census summary — population, fully-documented count, the not-fully-documented
`TOTAL`, and the three class counts `missing_insource` / `missing_guide` /
`missing_both` — followed by the per-exclusion-class counts actually applied, a
per-directory debt table, one `OK`/`FAIL` line per ratcheted row with its
headroom, a `SUMMARY current=<n> baseline=<n> delta=<n> failures=<n>` line, and
a final PASS/FAIL banner. Nothing is written to the tree; the gate is read-only.

## What counts as documented — the two floors

The gate applies two calibrated floors. Both are printed on every run so a
reader never has to guess what was measured.

**In-source block floor.** The script's leading header documentation block
carries at least **5 non-blank content lines**, where the block is: an optional
shebang, then either a Python module docstring or a run of `#` comment lines,
with blank lines inside the block tolerated.

The measure is deliberately CONTENT-AGNOSTIC about which §11.4.18 field names
appear. The mandated field set (Purpose / Usage / Inputs / Outputs /
Side-effects / Dependencies / Cross-references) is honoured in several real
house styles — `# ── Purpose ──` dash banners, `# Purpose` hash headings, and
plain `Purpose   ...` columns inside a Python docstring all exist in this tree
and all document their tool honestly. A marker-name test scored 19
already-documented scripts (`scripts/hooks/*.sh` and
`scripts/codegraph/runner_patches/*.py`) as undocumented — exactly the
§11.4.201(1) false-positive refusal this gate must not commit — while a prose
QUALITY test is not mechanically decidable at all (§11.4.6). Calibration for
the 5-line floor, measured 2026-12-04: of the 72 scripts that already carry a
real guide, the only one below the floor was a test fixture, which the exclusion
fence removes from scope anyway. The floor rejects a bare script and passes
every script a real guide was written for.

**String prefixes on a Python module docstring.** A module docstring may carry
one (or two) prefix letters — `r"""` for a regex-heavy prose block, `u"""`,
`b"""`, `rb"""`, `'''` variants and their upper-case forms. The census strips up
to two such letters before the triple-quote test, because a prefix is not
documentation-invisible: without the strip a fully documented module reads as
having NO header block at all. Measured 2026-12-06: `scripts/constitution_ext/
ext_yaml.py` carries 23 header lines and scored **0** until this was fixed — the
§11.4.201(1) false-positive refusal, on one file in the whole tree. Pinned by
mutation case T17.

**Guide floor.** `docs/scripts/<basename>.md` exists as a regular file, carries
at least **15 non-blank lines**, and contains at least one `# ` H1 heading. This
is the anti-bluff floor: 1155 empty stub files would otherwise "pay" the whole
debt in one commit, which is the bluff §11.4 forbids and would make the ratchet
reward the wrong thing. Calibration: every one of the 72 guides present when this gate landed
(74 after this pass's own two) clears both conditions, so the floor refuses no
real guide.

`docs/scripts/README.md` is the directory INDEX, not a script guide, and is
excluded from the guide set by name — otherwise a script literally named
`README` would appear documented by the index.

## Exclusion fence (closed set, §11.4.224(E))

A file under `scripts/` is out of scope under exactly one of four justified
classes. The counts actually applied are printed on every run, so the fence is
ENUMERATED rather than silent. Adding a fifth class requires editing the gate's
own header comment in a reviewable commit.

| Class | Rule | Measured 2026-12-04 |
| --- | --- | --- |
| E1 `non-shipping-fixtures-and-golden-assets` | path contains a `fixtures` / `fixture` / `testdata` / `golden` segment — synthetic inputs and decoy payloads the real gates consume (§11.4.289 fixture-INPUT class); nobody runs them, they ship to no operator | 130 |
| E2 `generated-code` | first five lines carry a generated-file banner (`Code generated ... DO NOT EDIT`, `@generated`, `THIS FILE IS GENERATED`) — its documentation belongs to its generator (§11.4.77) | 0 |
| E3 `vendored-third-party` | path under a `third_party/` segment — not ours to document (§11.4.28) | 0 |
| E4 `symlink-shim` | a symbolic link; `find -type f` never yields one, so a one-line forwarder is judged by the real script it points at, which stays in scope | 2 |
| E5 `disposable-test-residue` | the BASENAME begins with `.`. A §1.1 mutation test snapshots the script under test to a pid-suffixed copy (for example `scripts/fastcycle/tests/.con097_mut_$$.sh`) and removes it from a `trap ... EXIT`; a SIGKILLed or timed-out run cannot run that trap, so the copy survives as debris. It is a runtime artefact of a tool — the §11.4.30 build-derivative class — never an authored script, and counting it charged the ratchet for a killed test run instead of for documentation debt. Calibration: zero dot-prefixed script basenames are TRACKED under `scripts/` in this tree, so the class takes nothing an author wrote; a NEW script is not dot-prefixed and stays fully in scope, preserving the pre-commit value of the census. Measured 2026-12-06: 2 such orphans present. Pinned by mutation case T18 | 2 |

One further number is reported: `instrument-silent`. A zero-byte file produces
no record in the awk pass at all (awk never enters its body), so the census is
rebuilt by joining the instrument's per-file counts back onto the authoritative
`find` enumeration; a file the instrument was silent about is recorded with 0
header lines and COUNTED here rather than silently patched away. Measured
2026-12-04: 1 (`scripts/anchors/__init__.py`). Without that join the first
version of this gate reported 1224 in-scope scripts where `find` enumerated
1225 — a file silently dropped by an instrument, which is precisely the
§11.4.201(6) false-null the gate exists to refuse.

## Baseline format and provenance

`docs/findings/script_docs_ratchet.tsv` holds `<class><TAB><max-count>` rows;
`#` comments and blank lines are inert. Four class rows plus one `dir:<name>`
row per top-level directory under `scripts/`:

| Row | Meaning |
| --- | --- |
| `TOTAL` | ceiling on the not-fully-documented count (the union of both gaps) |
| `missing_insource` | ceiling on scripts with no in-source block at the floor |
| `missing_guide` | ceiling on scripts with no valid guide at the floor |
| `missing_both` | ceiling on scripts missing both (a subset of each) |
| `dir:<name>` | ceiling on `TOTAL`, restricted to one top-level directory |

`TOTAL = missing_insource + missing_guide - missing_both` (union, not sum), and
the `dir:` rows MUST sum to `TOTAL` — the gate FAILs a baseline where they do
not (`BASELINE_DIR_SUM_MISMATCH`), because per-directory ceilings that do not
constrain the total would be decoration and the inconsistency could hide debt. A
script directly under `scripts/` (with no subdirectory of its own) is filed
under the literal pseudo-directory `top-level`, so no file sits outside a
ceiling.

Every number in the file is MEASURED, never hand-picked: it is the count
`bash scripts/gates/cm_script_docs_ratchet.sh --census-only --quiet` printed on
the day it was seeded (§11.4.135 / §11.4.224(E) brownfield adoption — day one is
GREEN by construction, and the ceiling may only shrink). The file carries its
own provenance header with the measurement date, the population, the exclusion
counts and both census commands.

Regenerating is `--print-baseline`. That path exists so the file can be
reproduced, not so ceilings can be raised quietly: raising a value requires an
explicit, reviewable commit stating why the §11.4.18 backlog legitimately grew.
Lowering it after debt is paid is the intended direction, and the gate reminds
the operator to do exactly that whenever it observes a lower count than the
ceiling.

## Measured baseline (2026-12-04)

The census immediately BEFORE this gate and its own two guides landed:

```text
population=1225 scripts | fully-documented=70 | NOT fully documented=1155 (94.3%)
  missing_insource=65  missing_guide=1155  missing_both=65
  exclusions: E1 fixtures/golden=130  E2 generated=0  E3 third_party=0
              E4 symlink-shim=2  E5 dot-prefixed-residue=2
              instrument-silent(zero-byte)=1
```

The checked-in ceiling is the census AFTER those two genuinely written guides
landed — `TOTAL 1154` on a population of 1226, fully documented 72 — i.e. the
ratchet was seeded from a measured number, two scripts were documented for real,
and the ceiling was lowered in the same pass so the gain cannot be re-spent. No
stub guide was written to move the number: a stub is exactly the bluff this gate
refuses (§11.4), and 15 non-blank lines plus an H1 is the floor a stub cannot
clear.

The gap is overwhelmingly the EXTERNAL GUIDE (1155) rather than the in-source
block (65), and every script that lacks a block also lacks a guide
(`missing_both == missing_insource`). Work should therefore be sequenced by
guide-first, directory by directory.

Per-directory debt, measured the same run (biggest first — sequence the work by
this, never alphabetically):

| Directory | Missing / in scope |
| --- | --- |
| `gates` | 454 / 458 |
| `fastcycle` | 283 / 283 |
| `codegraph` | 47 / 68 |
| `multitrack` | 46 / 50 |
| `label-sync` | 46 / 46 |
| `issue_sync` | 34 / 34 |
| `top-level` (`scripts/*.sh`) | 24 / 28 |
| `hooks` | 22 / 25 |
| `anchors` | 20 / 20 |
| `mechanical` | 16 / 16 |
| `lib` | 13 / 15 |
| `jev` | 13 / 13 |
| `catalog-engine` | 12 / 12 |
| `validation`, `sync`, `forge` | 10 each |
| `sonarqube` | 8 / 8 |
| `release` | 8 / 11 |

The full table is printed by every run and every `dir:` row is ratcheted
individually, so paying down one directory never has to wait for the others —
but it also means the ceiling for that directory must be lowered in the same
commit, or the gain can be re-spent by a new undocumented script.
## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS — every class and directory is at or below its ceiling |
| 1 | FAIL — the debt GREW (a class or directory exceeded its ceiling), the baseline is missing, or the baseline's `dir:` rows do not sum to `TOTAL` |
| 2 | BLIND or config error — root/`scripts/` unreadable, the census enumerated ZERO in-scope scripts, the control needle was not seen, a script path cannot be represented, or the baseline is unparseable (non-numeric or duplicate key). Never 0 |
| 64 | usage error |

## Edge cases

* **Zero in-scope scripts.** BLIND (2), not PASS. An empty enumeration means the
  instrument saw nothing, and §11.4.201(6) forbids reading that as a clean tree.
* **A new, fully documented script.** PASSES. The count does not move, and a
  ratchet that penalised properly documented new work would be unprofitable
  nonsense. Case T4 of the mutation test pins this.
* **A new undocumented script.** FAILS immediately, citing `RATCHET_EXCEEDED`
  with `live=` and `ceiling=`. Write the guide and block, or raise the ceiling in
  an explicit commit.
* **Debt in a directory the baseline never ratcheted.** FAILS with implicit
  ceiling 0 — a new directory cannot start life as an unmeasured hole.
* **A directory that no longer holds debt.** Prints `OK ... live=0` and says so
  explicitly, rather than leaving the reader to infer it from silence.
* **`--census-only`.** Informational. Its exit 0 is NOT a verdict (§11.4.1); a
  caller that treats it as one has misread the flag.
* **`--list-missing`.** Informational, for the same reason — and it exists so the
  debt can be PAID without rebuilding the enumeration by hand. A hand-rolled scan
  (`find scripts/<dir> -name '*.sh'`) diverges from this census on exactly the
  shapes that matter — scripts one directory deeper (`scripts/<dir>/guards/`),
  the `.py` population, and the E1–E3 fence — so an operator acting on their own
  scan silently misses files the gate is counting (§11.4.274: mechanical work
  belongs in the tool; §11.4.273: an unauditable census is not evidence). It
  refuses (BLIND, exit 2) if its own row count ever disagrees with `TOTAL`, so
  the listing and the tally cannot drift apart.
* **Paths with a tab or CR.** BLIND: the census refuses to mis-pair a row with a
  name rather than emit a corrupted count.

## Internal behaviour

1. `find` enumerates the population, applying E1/E3 at walk time; `-type f`
   structurally applies E4.
2. ONE `awk` pass over the whole population emits
   `<path><TAB><non-blank header doc lines><TAB><generated flag>` — a per-file
   subprocess fork per script (2 × 1225) would put the measurement itself into
   the ground (§11.4.273).
3. Those counts are JOINED back onto the authoritative enumeration so no file can
   be silently dropped, and the join is asserted (rows == enumerated paths).
4. The guide set is validated ONCE (72 files), then the per-script test is an
   associative-array lookup rather than a fork per script.
5. Class and per-directory tallies are folded in one pass over the joined census,
   the baseline is parsed into ceilings, and every ceiling is compared.

## Honest boundary (§11.4.6)

This gate measures STRUCTURAL PRESENCE at a calibrated floor: a header block of
at least 5 non-blank lines and a guide of at least 15 non-blank lines with an
H1. It does NOT judge whether the prose is CORRECT, CURRENT, or useful, and no
mechanical test can (§11.4.18's own boundary, and the reason the guide floor is
a size/shape floor rather than a quality score). A padded-but-empty guide clears
the floor; the defence against that is review (§11.4.142/§11.4.194), not this
gate. Conversely a genuinely excellent two-line header on a trivial script would
be counted as debt — the floor is a floor, and paying it costs two lines.

The gate is also STATELESS per run: it proves the CURRENT census does not exceed
the CURRENT checked-in ceiling. It does not audit git history to prove a ceiling
was never raised; that is a heavier, separate verification a consumer may layer
on top. And the per-script identity of the debt is deliberately NOT locked: a
commit may document script A and leave script B undocumented while the total is
unchanged, which is the intended behaviour of a count ratchet (the per-directory
ceilings keep that honest at directory granularity).

## Relationship to the independent audit of 2026-12-04

An independent audit measured 1353 scripts under `scripts/`, of which 56 both
carried an in-source block and had a guide, and 1283 lacked a guide. This gate's
first census measured 1225 in scope and 70 fully documented. The two are
consistent once the fences are compared, and the difference is stated here rather
than papered over:

* the audit counted the 130 `fixtures`/`golden` files that E1 excludes, so its
  population is larger;
* the audit's in-source definition scored `.py` tools and prose-header hooks
  differently from this gate's 5-line header floor, which is why it counted fewer
  scripts as documented (56 vs 70).

**UNCONFIRMED:** the audit's "in-source blocks are actually good (gates
407/436)" figure could not be reproduced here with any marker definition —
measured on 2026-12-04 for the 436 gate `.sh` files: 366 carry a `Purpose`
marker, 358 carry `Purpose` + `Usage`, 23 carry all seven §11.4.18 field names.
The instrument that produced 407/436 is unknown, so the number is recorded as
unreproduced provenance and no ceiling depends on it.

One further note on sequencing data: the audit's per-directory priority list
(`gates` 261, `fastcycle` 189, `label-sync` 42, `issue_sync` 26, `multitrack`
21, `jev` 13) ranks the SAME directories in broadly the same order as the table
above but with smaller counts, because it scored in-source blocks generously.
The gate's own table is the one the ratchet enforces, so it is the one to
sequence by.

## Related scripts

* `scripts/gates/cm_script_docs_ratchet_mutation_test.sh` — the paired §1.1
  mutation test (14 sub-cases) proving this gate is load-bearing in both
  directions and BLIND where it must be.
* `scripts/gates/cm_gate_ledger_ratchet.sh` — the §11.4.227(A) named-gate ledger
  ratchet whose shape this one follows.
* `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the §11.4.261(C)
  per-class + TOTAL ratchet, the other sibling.
* `scripts/gates/cm_docs_composite_sync.sh` — the §11.4.60 documentation sync
  gate; a different question (are the exports fresh), never a substitute for
  this census.
* `scripts/testing/doc_revision_bump.sh` — the §11.4.44 revision-header bumper
  to run as the last step before staging any guide written for this debt.

## Last verified

2026-12-04: `bash scripts/gates/cm_script_docs_ratchet.sh` → PASS (rc 0) at the
checked-in ceiling; `bash scripts/gates/cm_script_docs_ratchet_mutation_test.sh`
→ PASS, 14/14 sub-cases; both files parse clean under `bash -n` and
`shellcheck -S warning`.
