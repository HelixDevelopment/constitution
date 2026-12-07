# Governance Anchor Tooling Manual — `scripts/anchors/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Status summary | Reference for the four tools that turn `Constitution.md` into a queryable index and check it: the generator, the citation link checker, the wiring-gap auditor, and the shared parser. Exit codes, arguments, guarantees and honest limits. |
| Authority | The scripts govern. §11.4.227(B) (anchor-block integrity), §11.4.186 (cross-document consistency), §11.4.54 (ids never reused), §11.4.273 (a census must prove it can see), §11.4.201 (a missing source must not read as clean), §11.4.18 (script documentation), §11.4.259 (the Anchors / Groups / Progressive badges this feeds). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | The governance corpus of the constitution submodule: `Constitution.md` → `groups/*.md` + `constitution_index.yaml`, and the citations that point at them. |
| Measured | 2026-12-04, read off `constitution_generate.py`, `constitution_link_check.py`, `constitution_wiring_audit.py`, `anchor_lib.py` and `check_deps.sh`. |
| Twins | `.html` / `.pdf` not produced: the formats-export switch ships `false` (§11.4.106(E)). |

## Table of contents

- [Purpose](#purpose)
- [The pieces](#the-pieces)
- [`constitution_generate.py`](#constitution_generatepy)
  - [Exit codes — `generate` / `check`](#exit-codes-generate-check)
- [`constitution_link_check.py`](#constitution_link_checkpy)
  - [Scope, stated explicitly because it is easy to over-read](#scope-stated-explicitly-because-it-is-easy-to-over-read)
  - [Resolution order](#resolution-order)
  - [`--selftest`](#--selftest)
- [`constitution_wiring_audit.py`](#constitution_wiring_auditpy)
  - [Why one pass, not one per anchor](#why-one-pass-not-one-per-anchor)
  - [Control needles](#control-needles)
- [`check_deps.sh`](#check_depssh)
- [Companion documents](#companion-documents)


## Purpose

`Constitution.md` is a very large document written as numbered anchor blocks. Three things follow
from that, and each needs a tool:

1. it must be **navigable** — an anchor index and grouped views, regenerated from the source, never
   hand-maintained;
2. its citations must **resolve** — a `§11.4.N` that points at nothing is a dead reference in a
   governing document;
3. its obligations must be **reachable in the consumer** — an anchor whose propagation gate no
   consumer file mentions is an obligation nobody implements.

The four tools do exactly those, and they share one parser so they cannot disagree about what an
anchor is.

## The pieces

| File | Role |
| --- | --- |
| `anchor_lib.py` | The **single** parser: anchor extraction, group classification, metadata derivation. Every other tool imports it. |
| `constitution_generate.py` | `generate` writes `groups/*.md` + `constitution_index.yaml`; `check` proves the committed outputs match a fresh generate. |
| `constitution_link_check.py` | Verifies every `§11.4.M`-family citation in a corpus of files resolves against the index. |
| `constitution_wiring_audit.py` | Writes a per-anchor wiring-gap report: which anchors' propagation gates appear in the consumer tree, which appear nowhere. |
| `check_deps.sh` | Prints the PyYAML version or explains how to install it. |
| `tests/` | Per-tool tests. |

`anchor_lib.py` extends — never duplicates — the opener forms of
`scripts/mechanical/anchor_census.sh`. Two of those forms matter and both are recognised:

- `.LETTER` — e.g. `### §11.4.10.A — Pre-store credential leak audit`
- `(LETTER+)` — e.g. `**§11.4.184(I) — HawkScan (DAST) + …**`

Accepting `[A-Z]+` rather than a single letter is deliberate: it admits the Roman-numeral
continuation (`(II)`, `(III)`) the naming convention implies, even though only `(I)` exists in the
corpus today.

## `constitution_generate.py`

```bash
constitution_generate.py generate --source CONSTITUTION.md --groups-dir DIR --index-out INDEX.yaml
constitution_generate.py check    --source CONSTITUTION.md --groups-dir DIR --index-out INDEX.yaml
```

All three arguments are required for both subcommands.

`generate` parses the source, writes one file per group into `--groups-dir`, and writes the index.
`check` performs the same work into a throw-away location and compares the result with what is
committed.

### Exit codes — `generate` / `check`

| Code | Meaning |
| --- | --- |
| `0` | clean (for `check`: the committed outputs match a fresh generate) |
| `1` | `check` only: the outputs diverge **because the source changed** (ordinary staleness), or `--index-out` does not exist yet — run `generate` first |
| `2` | a **malformed anchor heading** — the parser found a heading it cannot attribute |
| `3` | a **duplicate anchor id** — the message names both line numbers |
| `4` | `check` only: a **hand-edit divergence**. The source is byte-identical to what produced the committed index, yet the outputs differ — so the outputs were edited by hand |
| `5` | a missing dependency (PyYAML) |
| `6` | an anchor that **matches no group rule** |

Codes `2`, `3` and `6` are raised from `build_records`, before any output is written. That ordering
is a guarantee: a failed run does not leave a half-written index behind for a later `check` to
mistake for a hand edit.

`4` versus `1` is the distinction that makes the tool useful. Both mean "the committed index does
not match a fresh generate", but the causes are opposite: `1` says *you changed the source and did
not regenerate*, `4` says *someone edited the generated artifact*. Only `4` is a tamper signal. The
comparison uses the `generated_from.source_sha256` recorded in the index; a committed index from
before that field existed has no hash, so it is treated as "source changed" (`1`, the conservative
default) rather than silently assumed unchanged.

`6` exists because the original contract's `G-001`–`G-005` table has no row for "anchor matches no
group rule". Reusing the missing-dependency code would collide with a genuine `G-005` in the same
run, so the lowest free integer was taken and the contract-side ruling added.

**Honest limit:** the contract documents these codes are designed against
(`specs/003-reorganize-constitution-yaml/contracts/*.md`) live in the consumer project that
commissioned the tooling. They are **not** present in the constitution tree. The codes above are
read off the code, which is the authority that exists here.

## `constitution_link_check.py`

```bash
constitution_link_check.py --index INDEX.yaml --corpus PATH [PATH ...] [--selftest]
```

`--corpus` accepts files **and** directories: a directory is expanded recursively to its `*.md`
files.

| Code | Meaning |
| --- | --- |
| `0` | every citation resolved (`all citations resolved`) |
| `1` | one or more citations did **not** resolve. Each is printed as `UNRESOLVED: §<id> in <path>:<line>`, followed by the count |
| `2` | `--selftest` failed |

### Scope, stated explicitly because it is easy to over-read

The checker is restricted to the **`§11.4.M` family** — the anchors this index describes. It is not
a link checker for the whole document. Widening it to every `§N.N` citation was tried and produced
3057 false findings against other numbering families (`§1.1`, `§2.1`, `§9.2`, `§12.6`, `§7.1`),
none of which the contract asked it to verify. Those families have their own headings and their own
meaning; flagging them as unresolved would have been the instrument being wrong about the corpus.

### Resolution order

1. the **full** captured id, including a `.LETTER` or `(LETTER+)` suffix — so a genuine distinct
   sub-anchor such as `§11.4.184(I)` resolves directly rather than being mistaken for its parent;
2. only then, the parent id with the suffix stripped — the clause-reference case (`§11.4.4(b)`
   means clause (b) of `§11.4.4`).

The order matters. Stripping first silently resolved a real, separately-headed sub-anchor against
the wrong parent — a silent mis-resolve, which is the defect class the corpus explicitly forbids.

### `--selftest`

Uses `99999` as a fabricated negative-control id — guaranteed absent from any real index. A checker
that "resolved" it would be proving it resolves everything.

Every unresolved finding is printed. An earlier version capped the printout at 50 and silently hid
83 % (240 of 288) of the corpus's real findings; the line number was also missing, so a finding
could not be located. Both are fixed; the count line exists so a truncated terminal cannot hide the
total.

## `constitution_wiring_audit.py`

```bash
constitution_wiring_audit.py --index INDEX.yaml --consumer-root DIR --report OUT.md [--selftest]
```

Reads the **already-generated** index (it does not re-parse the constitution), builds a single
combined index of every anchor's propagation gate, and writes a Markdown report splitting anchors
into implemented and expected-but-absent.

| Code | Meaning |
| --- | --- |
| `0` | the report was written |
| `1` | `--selftest` failed |

**Exit 0 does not mean "no gaps".** The gaps are the report's content, not the exit code. Read the
file. A tool that exited non-zero on gaps would be unusable in a sweep where gaps are the expected
state; a tool that exited 0 *and* said nothing would be worse.

### Why one pass, not one per anchor

The naive design issues one full recursive grep of the consumer tree **per anchor** — 283+ times. On
a real consumer tree (a full AOSP checkout) a single such pass was measured taking several minutes
and not completing in a reasonable budget; 283 sequential passes is not tractable at all, and the
cost was confirmed I/O-bound (the host's `ugrep` sat in uninterruptible disk-wait state). The tool
therefore builds **one** alternation regex covering every gate name and scans once, with an
explicit, evidence-based exclusion of top-level directories that could never contain a gate (vendor
and build source, build output, ephemeral artifacts).

### Control needles

`--selftest` uses two standing fixtures rather than fabricated ones:

- **positive** `11.4.230` — must be found
- **negative** `11.4.108` cross-referenced by `ATM-1036` — the known-absent mirror case (`GEMINI.md`
  is excluded from mirror scanning)

Both are real, already-measured findings, so the self-test proves the instrument against the corpus
it actually runs on.

## `check_deps.sh`

```bash
check_deps.sh
```

Prints `PyYAML OK: <version>` and exits 0, or explains the install and exits **4**.

**Known inconsistency, stated rather than smoothed over:** for the same condition (PyYAML missing)
`check_deps.sh` exits `4` while `constitution_generate.py` exits `5` (the contract's `G-005`). A
caller that must handle both should test for "non-zero with a PyYAML message" rather than either
code alone. This is a real divergence in the shipped tools, not a documentation gap.

## Companion documents

Task-oriented walkthrough: [`../guides/governance_anchor_tooling_guide.md`](../guides/governance_anchor_tooling_guide.md).
Real questions: [`../faq/governance_anchor_tooling_faq.md`](../faq/governance_anchor_tooling_faq.md).
Anchor counting across carriers: [`mechanical_tools_manual.md`](mechanical_tools_manual.md) §`anchor_census.sh`.
