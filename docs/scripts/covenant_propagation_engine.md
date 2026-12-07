# covenant_propagation_engine.sh — the one engine behind all 111 `CM-COVENANT-114-N-PROPAGATION` gates

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:34:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The check](#the-check)
- [Exit-code contract](#exit-code-contract)
- [Measured state on this tree (2026-12-05)](#measured-state-on-this-tree-2026-12-05)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The shared §11.4.227(B) anchor-block-integrity engine for the `CM-COVENANT-114-<N>-PROPAGATION` gate
family. Every such gate performs the **identical** check and differs only in two role values: the gate
**NAME** and the anchor **NUMBER**.

Maintaining one 400-line script per gate would be exactly the near-identical fork §11.4.251 forbids —
*"copies drift as one is patched and the other is not, until the drift is a defect surface no one owns"*.
So per §11.4.251 the code lives **once here**, the role values live in the data pack
`scripts/gates/covenant_propagation_anchors.tsv`, and each `cm_covenant_114_<N>_propagation.sh` is a
**thin wrapper** carrying only its own gate name.

That wrapper is not merely cosmetic: §11.4.227(A)'s gate ledger uses a structural
`grep --include='*.sh'` instrument that requires a real executable gate site naming the gate.

The logic is a faithful **port** of the proven `cm_covenant_114_230_propagation.sh` template — same
block-start regex, same control needle plus citation negative-control, same exactly-once semantics, same
full-block `sha256` lockstep, same §11.4.35 pointer-inheritance skip, same exit codes. It is explicitly
**not** a re-derivation.

## The check

§11.4.NNN requires the anchor **BLOCK** — the anchor's own governance paragraph, not merely the bare literal
`11.4.NNN` (§11.4.227(B)) — to be present **exactly once** in every owned governance context-carrier
(`CLAUDE.md` / `AGENTS.md` / `QWEN.md` / `GEMINI.md`) across the consumer fleet, per §11.4.157 five-carrier
lockstep plus §11.4.35 inheritance, **and** to be **byte-identical** across every carrier that has it (no
F7-class divergent-duplicate drift).

Three properties follow, and each is a distinct FAIL:

| Property | Violation |
| --- | --- |
| exactly once per carrier | `MISSING` (0 block-starts, only citations) or `DUPLICATED` (>1 — the F7 class) |
| byte-identical across carriers | `DIVERGENT` (the §11.4.157 lockstep violation) |
| fence-aware pointer exemption | a §11.4.35 pointer consumer is a `POINTER-INHERITANCE-SKIP` **line**, never an exit status |

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every discovered owned carrier carries exactly ONE block, all byte-identical |
| `1` | MISSING, DUPLICATED or DIVERGENT in at least one owned carrier |
| `2` | environment error / BLIND — an unknown gate name is a **hard error**: the engine **never guesses** an anchor number |

There is **no SKIP exit code**. A pointer-inheritance skip is a per-carrier line inside an overall `0`/`1`
verdict, deliberately: an unrun check must not be readable as a pass.

## Measured state on this tree (2026-12-05)

Running all 111 wrappers: **110 exit `0`** with `4 PRESENT / 2 POINTER-INHERITANCE-SKIP / 0 MISSING`, and
**one exits `1`** — `cm_covenant_114_176_propagation.sh` reports `0 MISSING/DUPLICATED, 3 DIVERGENT`: the
§11.4.176 block in `CLAUDE.md`, `GEMINI.md` and `QWEN.md` differs from the `AGENTS.md` block. That is a real
defect in the corpus, recorded in that anchor's guide and reported to the conductor.

## What a wrong result means

1. **A block counted inside a fenced code block** — the corpus *documents* the anchor without carrying it,
   and the gate matched a carrier as content (§11.4.201(7)(a)).
2. **A heading-only comparison** — `DIVERGENT-BODY` is then invisible; only hashing the **full block**
   catches a body edit with an identical heading.
3. **Guessing an anchor number from an unknown gate name** — the engine exits `2` here on purpose. A guess
   would audit the wrong anchor and report confidently.

## Related scripts

- `scripts/gates/lib/covenant_propagation_mutation_engine.sh` — the §1.1 harness for these gates.
- `scripts/gates/lib/pointer_carrier.sh`, `scripts/gates/lib/seam_tier_table.sh` — the two predicates this engine composes with.
- `scripts/gates/covenant_propagation_anchors.tsv` — the data pack mapping gate name to anchor.
- `Constitution.md` §11.4.227(B), §11.4.157, §11.4.35, §11.4.251, §11.4.201(7)(a).

## Last verified

2026-12-05T05:34:00Z — read directly from `scripts/gates/lib/covenant_propagation_engine.sh`
(lines 1–30), and the 111-wrapper run recorded above was executed in this session.
