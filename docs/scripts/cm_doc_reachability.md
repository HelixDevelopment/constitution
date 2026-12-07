# cm_doc_reachability.sh — CM-DOC-REACHABILITY gate guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T15:42:31Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Enforces §11.4.212: every in-scope document must be reachable from `README.md`, directly or through a
chain of links. A document that no path reaches is an orphan — it exists, it may be correct, and nobody
will find it.

The gate exists because its absence was **measured**: 172 script guides were written in one session and
93 of them landed unreachable, with nothing failing. Reachability had been a voluntary command that ran
only when someone remembered it.

## Prerequisites

`python3` (standard library only) and `scripts/testing/doc_reachability_report.py`. The gate consumes
that tool by reference and never re-implements the link walk — two implementations would disagree, and
neither would be trustworthy.

**The instrument is resolved from the repo that owns the gate, never from `--root`.** That separation is
the point: `--root` names the tree to MEASURE, so it can be any project — including a consumer that ships
no `scripts/testing/` at all. Resolving the instrument under `--root` was a real defect (see
*Fixed defects* below).

## Usage examples

```bash
# normal use (default root = the tree owning this gate, default permitted orphans = 0)
bash scripts/gates/cm_doc_reachability.sh

# measure ANY tree, including a consumer of this constitution
bash scripts/gates/cm_doc_reachability.sh --root /path/to/project

# a project mid-cleanup that declares its current debt
bash scripts/gates/cm_doc_reachability.sh --max-orphans 5
```

Every run prints `measuring root=<abs path>` plus how that tree was chosen (`selected by --root` or
`default: the tree that owns this gate`). When the gate is installed inside a parent project (the normal
consumer submodule shape) and no `--root` was given, it also prints a WARNING naming the parent and the
exact command to measure the parent instead.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **PASS** — the measured tree has no unreachable in-scope document. |
| `1` | **FAIL** — orphans exceed `--max-orphans` in the measured tree. |
| `2` | **BLIND** — the instrument could not see (0 documents in scope, or 0 reached). NOT compliance. |
| `2` | **UNVERIFIED** — the instrument produced no JSON or unparseable JSON; its own stderr is echoed. |
| `3` | **USAGE** — bad argument, `--root` is not a directory, `mktemp` failed, `python3` absent, or **this gate's own** instrument is missing (a config error about the gate, never about the measured tree). |

`2` and `3` are **not success**. A caller that treats either as a pass has rebuilt the silent green this
gate removes.

## Edge cases

**A zero is not evidence until the instrument proves it can see.** Two states would otherwise produce a
false green, and both are reported as BLIND (exit 2), never PASS:

- `documents_in_scope == 0` — an empty corpus and a fully-reachable corpus both print `orphans=0`.
- `documents_reached == 0` — the start document could not be read, so reachability was never computed.

An unparseable instrument output is also BLIND. A caller that treats exit 2 as success has rebuilt the
silent green this gate removes. A zero-document tree is reported with its own absolute path in the
message, so "0 orphans" can never be read without also reading that the corpus was empty.

**A verdict about one tree is never reported as a verdict about another.** The gate never falls back to a
different tree than the one requested; if the requested tree cannot be measured it refuses (exit 2 or 3)
and names that tree.

**Fixed defects (measured 2026-11-26 against the consumer `/mnt/DATA1TB/projects/llm_catalog`).** The
gate used to resolve its instrument under `--root`. Two consequences, both reproduced:

- `--root <consumer>` died with `USAGE — instrument missing` (exit 3), because consumers do not ship
  `scripts/testing/`. Reproduced: exit 3, zero measurement.
- **Far worse, a bare run quietly PASSED while measuring the constitution** — a green verdict about a
  tree nobody asked about. Reproduced: `PASS — 1945 document(s) … 0 orphan(s) (root=…/constitution)`.

Both paths are gone. The consumer now measures honestly; at the time of the fix it reported
`FAIL — 8 orphan(s) out of 22 in scope` (6 top-level `*.md`, 1 under `docs/development`, 1 under
`docs/superpowers/specs`), which is the real §11.4.212 state of that tree.

**A directory link counts.** `README.md` linking `docs/scripts/` resolves to `docs/scripts/README.md`,
so an index document makes everything it lists reachable. That is why adding an index is cheaper than
adding 93 individual links.

## Internal behaviour

1. Resolves the instrument from the gate's own repo (`<gate-repo>/scripts/testing/doc_reachability_report.py`).
2. Resolves `--root` (default: the gate's repo) to an absolute path and prints it with its provenance.
3. Runs `doc_reachability_report.py --check --json --root <root>`, capturing its stderr to a temp file.
4. Extracts `documents_in_scope`, `documents_reached`, `edges_resolved`, `orphans` from the JSON — never
   by parsing prose.
5. On empty/unparseable output: exit 2 UNVERIFIED and echo the instrument's own stderr, so the cause
   (e.g. `entry document missing: README.md`) is read, never guessed.
6. Applies the control needle (both zeros above), then compares `orphans` against `--max-orphans`.
7. On FAIL prints the per-directory breakdown and the first 15 orphan paths, so the remedy is obvious.

## Related scripts

- `scripts/testing/doc_reachability_report.py` — the instrument.
- `scripts/gates/cm_doc_reachability_mutation_test.sh` — paired §1.1 mutation test (11 assertions).
- `scripts/gates/cm_docs_composite_sync.sh` — the sibling documentation gate (§11.4.60).

## Last verified

2026-11-26 — the gate reported `PASS` on this repository (1945 documents in scope, 1945 reached, 0
orphans, 4720 edges) and `FAIL — 8 orphan(s) out of 22 in scope` on the real consumer
`/mnt/DATA1TB/projects/llm_catalog`; the paired mutation test reported **11 passed / 0 failed**, and
fails **9 of 11** when the instrument-under-`--root` defect is reintroduced in the real gate.
