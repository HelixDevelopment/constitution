# scripts/gates/cm_carrier_script_classes.sh — CM-CARRIER-SCRIPT-CLASSES (WP5a follow-up F7)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T00:00:00Z |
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

Checks that every tracked file that names a governance carrier (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) by literal name, or by bare name next to another carrier (`for n in CLAUDE AGENTS GEMINI QWEN`), or reaches carriers through a carrier list (`carrier_forms`, `anchor_block_carriers`, `canonical_mirror_lockstep`, `carriers/full`, `carrier_body`, `agent_carriers`), has exactly one row in `config/context/carrier_script_classes.tsv`: a class from a closed set, a target, a WP5b verdict derived from them, and an evidence line that really names a carrier. The census is a whole-tree `git grep` with no directory allowlist for code: any tracked file of the six directories `scripts/ tests/ skills/ plugins/ .pi/ templates/`, and any tracked code-kind file (`.sh .py .go .ts .mjs .js .awk .pl .rb`) anywhere except `submodules/`. UNCLASSIFIED is a FAIL. The rows that say `adapt` are the scripts WP5b must change before a root carrier body can be a pointer (`--list-adapt` prints them; it exits 1 and prints `FAIL` lines on stderr, nothing on stdout, when the table is defective). `adapted-wp5a` is derived only from real use of `carrier_body`: a non-comment line that sources `carrier_body.sh` or calls `carrier_body` with an argument, or embedded Python that joins or runs the path `carrier_body.sh`; the bare word in a comment or a string is not use. Rows whose target is not `canonical-root` (test-fixture, consumer, fixture, none) are refused when a code line copies, cats, greps, heads, awks, seds or counts a real root carrier through a variable naming the real tree (`$REAL`, `$REPO_ROOT`, `$SRC`, `$CONST*`, `$LAYOUT_SRC_ROOT` and similar); an `only-names-path` script is refused when a code line reads a carrier with cp, cat, sed, grep, head, tail, awk, wc, cut, cmp, diff, a hash tool, a redirect, `read_text` or `open(`.

## Prerequisites

`bash`, `awk`, `git`, `grep`, `mktemp`. The root must be a git work tree (the census is `git ls-files`).

## Usage examples

```bash
bash scripts/gates/cm_carrier_script_classes.sh
bash scripts/gates/cm_carrier_script_classes.sh --list-adapt
bash scripts/gates/cm_carrier_script_classes.sh --root /path/to/tree --tsv /path/to/classes.tsv
```

## Exit codes

`0` PASS; `1` FAIL (a missing, stale, duplicate, malformed or UNCLASSIFIED row, a derived verdict that disagrees, an evidence line that names no carrier, an `only-names-path` script with a code line that reads a carrier, a non-`canonical-root` row whose code reads a real root carrier, or `--list-adapt` on a defective table); `2` BLIND (no data file, not a git work tree, empty census, or a control needle failed: a known carrier-naming file was not found, or the fabricated path was); `64` usage.

## Edge cases

**Not seen by the census (disclosed exclusions):** `submodules/`; non-code files outside the six directories (prose, evidence logs, data lists, for example under `docs/`: an md or html that merely quotes a carrier name); code files without one of the listed extensions outside the six directories (an extensionless script there); a carrier named by a string built at run time (`"CLAUDE"+".md"`, `$n.md` with `n` from a variable); symlinks (git grep does not follow them: `.pi/extensions/pi-constitution.ts` is a link to `plugins/pi-constitution/pi-constitution.ts`, which carries the row); and a file that reaches a carrier only by calling an already-classified library (for example `scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`): the library row stands for its callers. Other config lists (`config/covenant_propagation_exclusions.tsv`, `config/delivery.conf`) hold path globs or shared file names, not a carrier list.

**Limits of the static checks:** they are lexical. A reader that gets the real root through a variable not named like the real tree, or through an option (`--carriers-root "$ROOT"`, which is how `tests/context/test_session_usage.sh` reads the real carriers), is not seen by the relabelling check; only a thin-vs-full run shows it. A string that contains text shaped like a call to `carrier_body` counts as use. The grep-style read check cannot tell a pattern from a file (`grep -c CLAUDE.md` on a pipe is flagged; a single-quoted first argument is not). Classes of `only-names-path` and `test-fixture` rows come from the naming lines plus these checks, not from a full read of each file.

**Thin-vs-full runs** (scratch copy, four carriers cut to 30 lines plus a pointer; `docs/qa/ctx_wp5b_f7/thin_carrier_red_runs.tsv` round 1, `..._round2.tsv` round 2) are the check that really shows a dependency. Round 2: 54 test-fixture or none scripts, one at a time with a 60 or 90 s cap per state: 21 no change, 1 RED (`tests/context/test_session_usage.sh`, re-classed `adapt`), 15 INVALID (they fail in the full scratch state too, so no verdict), 17 UNVERIFIED (a state hit the cap; their rows say so in the reason). The INVALID and UNVERIFIED scripts (32; a few are `adapt` rows already) stay as classified only because nothing shows otherwise; they are not proven independent of the root carriers.

Pinned adapt set (round 3): `config/context/carrier_adapt_pinned.txt` lists the 47 reviewed adapt rows. A pinned path must keep a canonical-root row labelled `adapt` or `adapted-wp5a`; an `adapt` row that is not pinned FAILs; `--pinned FILE` overrides the path; an absent file is BLIND. The relabel check is lexical: it catches the variable names REAL, REPO, SRC and CONST read through a reading tool or a redirect, nothing more, which is why the pinned set exists. Rows that say CLONES THE REAL REPOSITORY are tests that clone this repository (their upstream content holds the real root carriers) and are not independent of it.

## Related scripts

`scripts/gates/cm_carrier_script_classes_mutation_test.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/gates/cm_thin_carrier_delivery.sh`.

## Last verified

2026-12-26: gate PASS on the real tree (324 files, 47 `adapt` rows, all pinned in `config/context/carrier_adapt_pinned.txt`; no `eval`), mutation test 46 of 46 cases (M31 to M43 added: pinned set, trailing comment, survivors R1, R2, R4 to R7 of review round 2, each killed); eight gate mutants (floor cut to `cp`, writer or generator not deriving `adapt`, each of the two needles removed, bare-word `carrier_body` accepted, relabel check removed, `--list-adapt` exiting 0 on a defective table, census restricted to the six directories) are each killed (evidence under `docs/qa/ctx_wp5b_f7/`).