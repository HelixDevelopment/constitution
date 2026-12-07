# pointer_carrier.sh — the fence-aware §11.4.35 pointer-inheritance predicate

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:42:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [It exists to close a measured divergence](#it-exists-to-close-a-measured-divergence)
- [The predicate — fence-aware, not substring (§11.4.201(7)(a))](#the-predicate-fence-aware-not-substring-1142017a)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A shared predicate for the `CM-COVENANT-114-NNN-PROPAGATION` gate family — both the legacy bare-literal
gates and the newer fence-aware §11.4.227(B) block-integrity gates.

A §11.4.35 **pointer-inheritance consumer** is a governance carrier whose **first real, non-fenced,
line-anchored heading** is `## INHERITED FROM ...`. It is an engine-rules-only mirror that legitimately
inherits every universal anchor **by pointer** and deliberately does not restate every full anchor block
verbatim. A propagation gate that FAILs such a carrier for "lacking" an anchor literal is a **§11.4.201(1)
false-positive refusal** — a FAIL-bluff exactly as serious as a false pass.

## It exists to close a measured divergence

The header records the provenance: the fence-aware gates (§11.4.230–235) carried this predicate **inline**;
the ~12 older bare-literal gates never did. The consequence was measured — the four
`constitution/submodules/helix_perf_cache/{CLAUDE,AGENTS,QWEN,GEMINI}.md` pointer consumers produced **48
false MISSING lines** across the family.

Extracting the predicate here and sourcing it from **both** families removes every copy. It is inherited
**by reference** (§11.4.28 / §11.4.177), never copied.

## The predicate — fence-aware, not substring (§11.4.201(7)(a))

A bare `grep -qE` for the heading **false-matches** the "How inheritance works" **example** that the
canonical constitution mirrors quote **inside a fenced ` ```markdown ` code block**
(`constitution/CLAUDE.md`, `GEMINI.md`). That fenced text is a **carrier quoting the heading**, never a real
pointer heading.

So the predicate tracks fence state (` ``` ` / `~~~` toggles) and recognises a `## INHERITED FROM` heading only
**outside** any fence as a genuine pointer. This is the same class as
`cm_canonical_root_clarity_mutation_test.sh`'s `M3`, which moves a pointer from live text **into** a fence and
requires the gate to refuse it.

## Consumed by

- `scripts/gates/lib/covenant_propagation_engine.sh` — the shared engine for all 111 propagation gates;
- `scripts/gates/lib/covenant_propagation_mutation_engine.sh` — the fixture set (fixture 6, `POINTER-OK`);
- every legacy bare-literal `cm_covenant_114_<N>_propagation.sh` wrapper that previously duplicated it.

## What a wrong result means

1. **A pointer consumer reported as `MISSING`** — a compliant consumer is refused, and the finding is false
   for every anchor at once (the 48-line measurement). This is the failure the file was extracted to fix.
2. **The fenced example treated as a pointer** — the canonical mirrors' own documentation satisfies the
   predicate, so a carrier with no real pointer is skipped and its MISSING result disappears.
3. **A third copy of the predicate appearing** — the divergence returns, and the two families drift again.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh`, `covenant_propagation_mutation_engine.sh` — the engine and harness that source it.
- `scripts/gates/cm_canonical_root_clarity_mutation_test.sh` — the inheritance-direction proof that pins the fence rule from the other side.
- `Constitution.md` §11.4.35, §11.4.201(1)(7)(a), §11.4.28, §11.4.177, §11.4.227(B).

## Last verified

2026-12-05T05:42:00Z — read directly from `scripts/gates/lib/pointer_carrier.sh` (lines 1–30). Not executed here.
