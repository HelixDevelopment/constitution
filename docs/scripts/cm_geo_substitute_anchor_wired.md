# cm_geo_substitute_anchor_wired.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T20:50:15Z |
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
`CM-GEO-SUBSTITUTE-ANCHOR-WIRED` for **§11.4.295** — the *"Substitute app, same verdict"* rule.

That rule says: when a content API is geo-restricted, the refusal is recorded as `GEO_RESTRICTED`, the **same**
test runs with a **substitute app** under the **same** pass/fail criteria, and the restriction is never reported
as a failure and never lowers the bar. This gate proves the rule is **present exactly once, complete, and
cross-referenced in both directions** across the canon:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.295` block carrying the operator ruling, the seven clauses (A)–(G) — probe and record with a control probe; substitute chain declared in advance; same criteria with an equal criteria hash; the report line; the exhausted chain; the interaction with §11.4.293; what is not changed — the honest boundary, every gate token, every escape-hatch flag, and the citations to the anchors it composes |
| Composed anchors | §11.4.69 / §11.4.107 / §11.4.117 / §11.4.143 / §11.4.293 each carry a dated *"Refinement note (2026-11-03)"* pointing back at §11.4.295 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.295 block-start with the record label `GEO_RESTRICTED`, the reason code `geo_restricted`, the report line, and this gate's token |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding, the `OWED-GATE-180` deferral row (naming a gate the canon block names), and the post-update hook that runs this gate |

**Honest boundary (§11.4.6).** This gate proves the **rule** is present and wired. It does **not** prove that
any test probes first, that any substitute chain is declared, that the two criteria really match, or that any
`GEO_RESTRICTED` record is truthful. Those are §11.4.295's runtime obligations; this gate is the anchor's
custody seam, not its execution.

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full constitution canon at `--root`: `Constitution.md`, the four mirror files, the generated artefacts
  and the seam files listed above.

## Usage examples
```bash
# the pre-build invocation; root = the constitution checkout
bash scripts/gates/cm_geo_substitute_anchor_wired.sh

# explicit root
bash scripts/gates/cm_geo_substitute_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_geo_substitute_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a surface is missing the block, the clause set is incomplete, a back-reference is absent, or a seam row is missing. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

The BLIND case is the one worth internalising. This gate runs control needles: before it reports a missing
block, it proves the same instrument can *see* a known-present block through the same path. If the needle
fails, the result is **BLIND (2)**, never "the block is absent" — because a blind instrument and a genuinely
clean tree return the identical quiet zero (§11.4.201(6), §11.4.273). So exit 2 means **nobody has looked**,
and the remedy is the instrument or the environment, not the anchor text.

## Edge cases
- **Exactly one block-start per file.** A duplicated §11.4.295 block is a failure, not a redundancy — it is the
  §11.4.227(B) duplication shape.
- **Compact vs full form is legitimate.** The mirrors carry a compact block-start while `Constitution.md`
  carries the full block; the gate compares presence and required tokens, not byte equality across layers.
- **Mid-body citations never count as a block.** A mention of `§11.4.295` inside another anchor's prose is a
  carrier, not a block-start; the gate matches structural anchors, not substrings.
- **The deferral row must name a gate the canon names.** A row citing an invented gate name fails, because the
  deferral would then be tracking nothing.
- **Read-only** apart from its `mktemp` scratch directory.

## Internal behaviour
Parses `--root` / `--quiet`, guards `-d "$ROOT"` (BLIND 2) and `mktemp` (BLIND 2), defines a `blind()` helper
that emits the BLIND reason and exits 2, then runs the control needles before any verdict. It walks
`Constitution.md` for the single `### §11.4.295` block and asserts the clause markers (A)–(G), the gate token,
the flag list and the composed-anchor citations; then the four mirrors for one compact block-start each with the
required tokens; then the generated artefacts and the five seam files. Each surface prints an OK/FAIL line; a
FAIL count of zero exits 0, otherwise 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_geo_substitute_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it deletes a
  clause, a back-reference and a seam row in turn and proves the gate refuses (and that breaking the needle
  turns the verdict BLIND, never a silent PASS).
- `scripts/gates/covenant_propagation_anchors` and `scripts/gates/gate_ledger_deferrals` — the propagation
  data-pack row and the `OWED-GATE-180` row this gate asserts.
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 seam that runs the gate on every constitution pull.

## Last verified
2026-12-04 — asserted surfaces, the control-needle BLIND rule, flags and exit contract read from
`scripts/gates/cm_geo_substitute_anchor_wired.sh` (341 lines) in this worktree.
