# Phantom clause citations — 6 measured, not 17, not 0

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:18:44Z |
| Status | active |

## Table of contents

- [The finding](#the-finding)
- [Provenance (D44: a number with no provenance is a guess)](#provenance-d44-a-number-with-no-provenance-is-a-guess)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)

## The finding

Six clause-letters are cited across the corpus that the cited anchor does not define:

| citation | files | anchor defines | verdict |
| --- | --- | --- | --- |
| `§11.4.167(I)` | 13 | A–H | PHANTOM |
| `§11.4.167(K)` | 7 | A–H | PHANTOM |
| `§11.4.231(G)` | 7 | A–F | PHANTOM |
| `§11.4.279(F)` | 1 | A–E | PHANTOM |
| `§11.4.279(G)` | 3 | A–E | PHANTOM |
| `§11.4.279(H)` | 7 | A–E | PHANTOM |

Eleven other citations into the same three anchors verify OK.

`§11.4.288(C.4)` predicted exactly this class and specified a gate for it
(`CM-PHANTOM-CLAUSE-CITATION-RESOLVES`). This file is the measurement that gate
would have produced.

## Provenance (D44: a number with no provenance is a guess)

Instrument: inline Python, three successive attempts, control needle each time.

**Attempt 1 — WRONG, retracted.** Split on `^\*\*§11\.4\.\d+ —`; caught only 26
of 271 headings. Reported `NONE FOUND` for three anchors that plainly exist.

**Attempt 2 — WRONG, retracted.** Split on `^### §11.4.N` (correct, 271 anchors)
but matched clause letters with `\(([A-Z])\)\s*[—:]`; the real form is
`**(A) TITLE.**`, so the needle stayed EMPTY and "17 phantoms" was garbage.

**Attempt 3 — NEEDLE PROVEN.**
- heading split: `^### §(11\.4\.\d+)` → 271 anchors
- clause letters: `^\*\*\(([A-Z])\)` → 231: A–F, 279: A–E, 167: A–H (all non-empty)
- citation scan: `(§11\.4\.(?:167|231|279))\(([A-Z])\)` across tracked `*.md`,
  excluding `docs/research/`, `fixtures`, `.git/`, `submodules/`, `.remember/`

Only attempt 3's numbers are reported. Scanned range: tracked Markdown only; the
same citations inside `*.sh`/`*.py` were not measured and are NOT claimed clean.

## Honest boundary (§11.4.6)

Measured: 6 citations point at clause letters the anchor does not define.
NOT measured: whether each is a typo for a sibling clause (likely for
`167(C)`→`167(I)`) or a removed clause left dangling. Establishing which requires
reading each of the 41 citation sites, which is a tracked repair, not a claim.
Repairing the text is governance editing needing an operator decision
(§11.4.66) — so this file records the gap rather than silently rewriting the
Constitution.
