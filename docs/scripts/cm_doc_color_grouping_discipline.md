# cm_doc_color_grouping_discipline — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.23 |
| Script | `scripts/gates/cm_doc_color_grouping_discipline` |

## Overview

Asserts that the tracked-item documents carry §11.4.23 type/status visual-cue colouring and status grouping in their HTML + PDF exports, with print fidelity preserved.

## Checks

- **C1** the class source carries EVERY required type + status class literal\n- **C2** the post-processor exists\n- **C3** it is RUNNABLE (an `executable` kind is +x; an `engine-module` kind has a present, executable engine binary)\n- **C4** the declared doc-sync wrapper actually invokes it\n- **C5** the class source declares `print-color-adjust`, or a PDF export silently strips the backgrounds\n- **C6** the RENDERED export uses the classes as HTML CLASS tokens (the captured-evidence proof §11.4.23 demands, because without it a stub post-processor passes every static check)

## Edge cases

- The class must be a CLASS TOKEN of a `class="…"` attribute, compared on `-` segment boundaries: a project prefixing its classes (`type-bug`, `status-fixed`) is honoured, while the plain word "bug" in an ordinary cell counts for nothing. A naive `grep -F bug` would pass a completely uncoloured page.\n- C6 is not evaluated when no `rendered_html` is declared, and is reported UNMET when the declared export is absent — never silently PASSed.

## Honest boundary

Proves the mechanism is wired and that one real export carries the classes. It does not prove the colours are the RIGHT colours, nor that every cell is coloured — that is a visual-regression job (§11.4.162 / §11.4.190).

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_doc_color_grouping_discipline [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_doc_color_grouping_discipline_mutation_test.sh`
- §11.4.23 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)

