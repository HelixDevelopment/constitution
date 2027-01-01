# cm_canonical_mirror_body_lockstep.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Normalisation (the anchor's own, nothing more)](#normalisation-the-anchors-own-nothing-more)
- [Edge cases](#edge-cases)
- [What it does NOT check](#what-it-does-not-check)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-CANONICAL-MIRROR-BODY-LOCKSTEP` asserts §11.4.230's own gate contract, including its two
golden-BAD fixtures that "pass every existing gate today": (i) a **canonical-only** body edit and
(ii) the same edit applied consistently to every **full-block mirror** with `Constitution.md`
untouched. Scope is DECLARED, not inferred, in `config/canonical_mirror_lockstep.tsv`
(`anchor`, `mirror`, `form`).

For every `full-block` row: the canonical block exists exactly once, the mirror block exists
exactly once, and the two **normalised bodies are byte-identical**. For every `compact-pointer`
row: the mirror must NOT carry a full block-start (a pointer that silently grows a drifting full
copy is the hazard the declaration exists to name) — a compact summary is a legitimate
cross-layer variance (§11.4.227(B)) and is never failed for its content.

## Prerequisites
`bash`, `python3`, `mktemp`; `Constitution.md`, the declared mirrors and the config all resolved
under `--repo`.

## Usage
```bash
bash scripts/gates/cm_canonical_mirror_body_lockstep.sh [--repo DIR] [--config FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (`FAIL: <anchor>/<mirror>: body diverges (canonical sha256 …, mirror …)`),
`2` BLIND.

## Normalisation (the anchor's own, nothing more)
The heading MARKER is normalised — `### §N — …` and `**§N — …**` are the same block — and every
run of whitespace collapses to one space. Nothing else: a changed word, a reordered clause, a
dropped sentence and a changed hex value all change the digest, which is the point. A block ends
at the next block-start line of either declared form; deeper headings inside a block are body.

## Edge cases
* A mirror carrying the block TWICE is a FAIL (0 or >1 block-starts both named).
* A row declared `compact-pointer` whose mirror carries a full block is a FAIL.
* Zero declared rows is BLIND: an empty scope is not a clean corpus (§11.4.201(6)).
* The needle compares an identical fixture pair (must MATCH) and a pair differing by one word
  (must MISMATCH) through the **same** comparison code; a comparison that cannot separate them is
  BLIND, never PASS — which is also why a "delete the equality check" mutant cannot go green.

## What it does NOT check
It does not infer scope: an anchor whose mirrors carry full blocks but is not declared here is
invisible. It also does not compare block TITLES (the marker is normalised by design), and it is
distinct from `CM-ANCHOR-BLOCK-INTEGRITY`, which counts block-STARTS.

## Related
`cm_anchor_block_integrity.sh` (§11.4.227(B) start counting), §11.4.230(E), §11.4.157.
Paired suite: `cm_canonical_mirror_body_lockstep_mutation_test.sh`.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Last verified
2026-12-07 — `PASS` on this tree (§11.4.230 body sha256 868eb8c8…, 96,943 chars, identical in
`Constitution.md`, `CLAUDE.md` and `AGENTS.md`; needle PASS); paired suite 17/17.
