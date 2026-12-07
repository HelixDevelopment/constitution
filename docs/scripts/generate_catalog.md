# catalog-engine/generate_catalog.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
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
The universal TEST CATALOG engine entry point. It scans **injected** test roots, derives the §2 record schema per
source file, annotates git dates plus a taxonomy cluster/component, and emits:

- `<out>/catalog.json` — the machine record set;
- `<out>/Catalog.md` — a hierarchical human catalog (TYPE → CLUSTER → COMPONENT → record);
- `<out>/index.html` — a self-contained interactive page (inlined JSON + a vanilla-JS search/filter/sort layer,
  offline `file://`, no server and no CDN);
- `Catalog.html` / `Catalog.pdf` / `Catalog.docx` siblings **only** through the shared export pipeline when it is
  present.

The engine carries **zero consumer-project specifics** (§11.4.28): the roots and the taxonomy are passed at runtime,
so the same engine serves any project. Everything in a record is **derived** from source text or git history — never
authored — which is the anti-bluff contract the catalog exists to satisfy.

## Prerequisites
- `python3` (stdlib only for the engine itself).
- `git` on `PATH` for date derivation (an honest fallback when absent, not a crash).
- `pandoc` + `weasyprint` **optional** — absent exporters produce an honest SKIP, never a fabricated PDF.
- Two input files: a **roots** spec and a **taxonomy** config (both project-owned DATA).

## Usage examples
```bash
python3 scripts/catalog-engine/generate_catalog.py \
  --roots    config/catalog-roots.yaml \
  --taxonomy config/catalog-taxonomy.yaml \
  --git-repo . \
  --out      docs/catalog \
  --title    "Test Catalog"

# verify the emitted artifacts are current without rewriting them
python3 scripts/catalog-engine/generate_catalog.py \
  --roots … --taxonomy … --git-repo . --out docs/catalog --check-only

# print the deterministic fingerprint of what a run would produce
python3 scripts/catalog-engine/generate_catalog.py \
  --roots … --taxonomy … --git-repo . --out docs/catalog --print-fingerprint
```

Arguments (from `--help`, measured 2026-12-05): `--roots`, `--taxonomy`, `--git-repo`, `--out` are **required**;
`--title`, `--check-only`, `--print-fingerprint` are optional.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | the catalog was generated (or `--check-only` found it current), or a fingerprint was printed |
| non-zero | a required argument was missing/unreadable, or `--check-only` found the emitted artifacts stale |

`--help` exits `0`. The documented flags above are the complete set; this guide does not invent any others.

## Edge cases
- **`--check-only` is the CI shape and does not write.** Use it when you want "is the committed catalog stale?" and
  not a regeneration; a stale catalog is a non-zero exit, which is the only way a committed derived artifact stays
  honest.
- **A missing `pandoc`/`weasyprint` is an honest SKIP, not a PASS.** The JSON/Markdown/HTML trio is the engine's own
  output; the PDF/DOCX siblings ride the *shared* exporter, so the catalog's correctness does not depend on them and
  their absence must not be reported as success either.
- **A missing `git` degrades the date fields, not the run.** Dates come from a single `git log --name-status` pass
  over the whole repo (never one `git log --follow` per file — that is the iteration-speedup decision), and an
  unavailable or failing git is reported as `UNCONFIRMED` rather than invented.
- **The taxonomy is injected, not known.** The engine has no cluster vocabulary of its own; a record whose cluster
  cannot be derived lands in `uncategorised` rather than being guessed into a bucket. Expect `uncategorised` to be
  visible when the taxonomy is incomplete — that is a taxonomy finding, not an engine bug.
- **Only `<out>/` is written.** No side effects anywhere else in the tree.
- **Gate coverage is bounded by what the parsers can see.** A gate registered by a form the parsers do not recognise
  is a blind spot (§11.4.276(C)); `lib/parse_gate.py --unrecognised` exists to make that class visible rather than
  silently dropping it.

## Internal behaviour
1. Load the roots spec (`{root, type, glob}` entries) and the taxonomy config.
2. Build a date index from one `git log --name-status` pass (`lib/gitmeta.py`).
3. Walk each root (`lib/scan.py`), dispatching each file to its per-type parser:
   `lib/parse_shell.py` (shell tests), `lib/parse_gate.py` (pre-build gates), `lib/parse_mutation.py` (§1.1
   mutation blocks), `lib/parse_helixqa.py` (HelixQA banks).
4. Derive cluster/component per record (`lib/derive.py`) from the injected keyword map.
5. Render Markdown and HTML (`lib/render.py`) and write all outputs under `--out`.
6. Optionally hand `Catalog.md` to the shared export pipeline for PDF/DOCX.

## Related scripts
- `scripts/catalog-engine/lib/scan.py`, `parse_shell.py`, `parse_gate.py`, `parse_mutation.py`, `parse_helixqa.py`,
  `derive.py`, `gitmeta.py`, `render.py` — the per-stage modules (each has its own guide).
- `scripts/catalog-engine/validators/validate_catalog.py` — the §11.4.107(10) self-validation of the deriver.
- `scripts/catalog-engine/tests/test_parse_gate_wrappers.sh`, `scripts/catalog-engine/tests/test_parse_mutation.sh`.
- `docs/research/test_catalog/P0_design.md`, `P1_generator_report.md` — the design cross-references.
- `Constitution.md` §11.4.28, §11.4.82, §11.4.107(10), §11.4.276(C).

## Last verified
2026-12-05T09:00:00Z — `--help` exits `0` and prints exactly the four required plus three optional arguments listed
above. A full generation run was **not** performed in this pass (it needs a project roots spec and taxonomy config);
**UNCONFIRMED** for end-to-end output. The derivation stages it depends on were verified live:
`validators/validate_catalog.py` → `VERDICT: GREEN — deriver is not bluffing`;
`lib/parse_gate.py --selftest` → `VERDICT: GREEN`.
