# cm_mermaid_renders.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [The oracle, and why it is needled first](#the-oracle-and-why-it-is-needled-first)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MERMAID-RENDERS` for **§11.4.258** — a diagram must be "rendered non-blank and non-degenerate".

This gate **extracts every Mermaid block and renders it with a real renderer** (`mmdc`, i.e.
`@mermaid-js/mermaid-cli`), then FAILs on any block that does not parse into a non-degenerate image.

**Why it exists — the gap was measured, not theorised.** §11.4.258 was covered by two gates,
`CM-DOC-REACHABILITY` and `CM-DIAGRAM-EMBEDDED-NOT-ORPHAN`, and **both read links**. Neither renders
anything. The latter says so in its own honest boundary: it proves "reachability … not diagram accuracy or
render-correctness". So a document could carry a Mermaid block that does not parse — an image nobody can
see — and pass every check, because the file existed and something linked to it. A picture nobody can see
is the same failure as a document nobody can reach.

The gate was worth writing for a reason that was not predicted: on its first run against this repository it
found **four blocks that had never rendered** and had passed every previous check (see *Edge cases*). That
is the §11.4.205 test answered in the affirmative — nothing else would have caught them.

## Prerequisites
- `bash`, `python3`, `find`, `xargs`.
- A Mermaid renderer: **`mmdc`** (`npm i -g @mermaid-js/mermaid-cli`), which needs a headless Chromium.
- Without a renderer the gate exits **2 (BLIND)** — never 0. It does not silently degrade to "syntax looks
  fine", because that is exactly the false-null this gate exists to remove.

## Usage
```bash
# whole repository, default roots (docs/)
scripts/gates/cm_mermaid_renders.sh

# a specific project root
scripts/gates/cm_mermaid_renders.sh --root /path/to/project

# only the files a change touched (incremental / pre-build use)
scripts/gates/cm_mermaid_renders.sh --files docs/diagrams/release_pipeline.md

# scan more than docs/, and allow more parallel renders
MERMAID_ROOTS="docs:guides:manuals" scripts/gates/cm_mermaid_renders.sh --jobs 8

# always print the control-needle result, even when quiet
scripts/gates/cm_mermaid_renders.sh --report-control-needle --quiet
```

Output ends with a machine-readable verdict line. **Parse the VERDICT line, not the exit code** — the house
convention makes 0 cover both PASS and SKIP:

```text
VERDICT: PASS     # every block rendered
VERDICT: FAIL     # at least one block did not render (each offender named on a FAIL: line)
VERDICT: BLIND    # no renderer, or the control needle did not render — no judgement is possible
VERDICT: SKIP     # nothing to check (no Markdown files, or no mermaid blocks)
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | every block rendered, **or** there was nothing to check (SKIP — the VERDICT line distinguishes them) |
| 1 | at least one block failed to render |
| 2 | BLIND — no renderer on this host, or the control needle itself did not render |

## The oracle, and why it is needled first
The verdict comes from the renderer's **exit status** plus a minimum SVG size (`MERMAID_MIN_SVG`, default
600 bytes), and that oracle is **control-needled before any document is judged** (§11.4.273): a built-in
known-good block is rendered first. If *it* does not render, the **instrument** is broken and the gate
reports BLIND — it never converts a broken renderer into a list of "broken documents". This is the
§11.4.201(6) false-null guard: an unrenderable check and a clean check must never return the same quiet
zero.

Two measured traps are designed out, both found while building the gate:

- **A "broken" fixture that is actually valid.** A fixture used during development
  (`A --> B: unclosed [[[`) is *legal* Mermaid — it renders and exits 0, printing the bracket text as a
  label. The gate therefore trusts the exit status, never a regex over the block text.
- **A carrier false-match in the SVG.** The emitted SVG contains a stylesheet that **defines** an
  `.error-icon` class even for a perfectly clean diagram, so grepping the output for `error-icon` reports an
  error on a good render (§11.4.201(7)(a)). The gate never greps the SVG for error markers.

## Internal behaviour
1. Resolves the renderer; absent ⇒ `VERDICT: BLIND`, exit 2.
2. Renders a built-in **control needle**; failure ⇒ `VERDICT: BLIND`, exit 2.
3. Collects Markdown files: `--files` if given, else every `*.md` under `MERMAID_ROOTS` (default `docs`) —
   and if none of those roots exist, the whole root is scanned, because a false SKIP would be the very bluff
   this gate removes. `.git`, `node_modules`, `.pi`, `vendor`, `_build` are excluded.
4. Extracts every fenced `mermaid` block with `python3` (a shell/awk splitter mangles a block whose label
   contains a bare fence), recording file, line and the block's **opening keyword**.
5. Renders blocks with bounded parallelism (`--jobs`, default 4).
6. Judges: an **unrecognised opening keyword** fails (so a block that accidentally holds two diagrams, or
   prose, cannot pass), then the render result.

## Edge cases
- **A bare `;` inside a `sequenceDiagram` message breaks the lexer** ("Lexical error on line N. Unrecognized
  text."). This is not a style preference — the block simply will not render. Found in
  `docs/jev/diagrams.md`, `docs/guides/action_prefix_system/DIAGRAMS.md` and
  `docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md`; fix by using a comma or an em dash.
- **`--` inside a flowchart edge label is Mermaid's own edge delimiter**, so `C -- no, no --init-git --> X`
  is ambiguous and fails. Quote the label: `C -- "no, no --init-git" --> X`. Found in
  `docs/guides/setup_script.md`.
- A block holding **two diagrams** fails on the keyword check rather than rendering something surprising.
- A Mermaid block in a **non-Markdown** file (e.g. a `.mdx` or a template) is out of scope — the gate scans
  `*.md`.
- A very large/expensive diagram can be slow; `--jobs` bounds concurrency, and `--files` bounds the set.
- **Chromium sandbox**: the renderer is invoked with `--no-sandbox` through a generated puppeteer config,
  because the harness runs in a container where Chromium's unprivileged sandbox is unavailable. Only local
  repository content is rendered.

## Related scripts
- [cm_mermaid_renders_mutation_test.sh](cm_mermaid_renders_mutation_test.sh) — its paired §1.1 mutation test
  (7 sub-cases: golden-good, broken block, restore, named offender, nothing-to-check, BLIND-is-not-a-pass,
  control-needle reported).
- [cm_doc_reachability.sh](cm_doc_reachability.md) — the LINK-reading sibling: every doc reachable from the
  README (§11.4.212).
- [cm_diagram_embedded_not_orphan.sh](cm_diagram_embedded_not_orphan.md) — the other LINK-reading sibling:
  no orphan diagram galleries.

## Last verified
2026-12-05 — mutation test 7/7 PASS; repository sweep `VERDICT: PASS`, 84/84 blocks rendered across 1067
Markdown files (35 of them under `docs/diagrams/`).
