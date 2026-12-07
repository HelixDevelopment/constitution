# cm_opendesign_ui_system.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Graceful degradation (§11.4.3)](#graceful-degradation-1143)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The `--standalone-canon` SKIP rule](#the---standalone-canon-skip-rule)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-OPENDESIGN-UI-SYSTEM` for **§11.4.162** — the OpenDesign UI design-system mandate.

The gate mechanically enforces the mandate on a consuming project by asserting **four sub-invariants**, each
printing PASS/FAIL with the evidence backing it:

| Id | Asserts |
| --- | --- |
| (a) | **DECLARED DEPENDENCY** — OpenDesign is declared: `open-design-mcp` installed, **or** a project manifest / `.mcp.json` references it |
| (b) | **TOKEN ARTIFACT EXISTS AND IS CONSUMED** — a design-token artifact exists, and theme sources do **not** carry ad-hoc hardcoded hex colours when no token file exists |
| (c) | **BOTH THEMES** — light **and** dark variants are both present in the theme sources |
| (d) | **VISUAL REGRESSION** — visual-regression tests exist for the UI |

Sub-invariant (b) is the one that catches the ad-hoc pattern §11.4.162 forbids: a hardcoded `#RRGGBB` literal in
a theme source **with no token artifact** is a FAIL, because it means the palette is being carried in the source
rather than in the design-token system.

### Graceful degradation (§11.4.3)
A project with **no UI surface** (no theme sources, no UI dirs) **SKIPs with a reason** rather than faking a
PASS — an honest SKIP, never a green-by-absence bluff. The overall verdict is:

- **PASS** only when every *applicable* sub-check passed;
- **SKIP** when there is genuinely no UI surface;
- **FAIL** on any applicable sub-check failure.

## Prerequisites
- `bash`, `grep`, `find`.
- A project root (`--root`, default `$CONSUMER_ROOT`, or the gate-location default: the superproject if vendored
  as a submodule, else the canon repo itself).

## Usage examples
```bash
# audit a consuming project
bash scripts/gates/cm_opendesign_ui_system.sh --root /path/to/project

# declare that this root IS the canon repository (see the SKIP rule below)
bash scripts/gates/cm_opendesign_ui_system.sh --standalone-canon

# override the globs the gate uses to find theme / token / visreg / manifest files
bash scripts/gates/cm_opendesign_ui_system.sh --root . \
  --theme-globs 'src/**/*.css' --token-globs 'design/**/*.css' \
  --visreg-globs 'e2e/visual/**/*' --manifest-globs '**/package.json'
```
Flags: `--root <dir>`, `--standalone-canon`, `--theme-globs`, `--token-globs`, `--visreg-globs`,
`--manifest-globs`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every applicable sub-check passed. |
| `1` | At least one applicable sub-check FAILed. |
| `2` | Usage/environment error — unknown argument, or no resolvable scan root. |
| `3` | **SKIP** — `topology_unsupported`: the declared canon root has **no** token-bound UI system. |

### The `--standalone-canon` SKIP rule
Only when the flag is passed **and** the root has **no** token-bound UI system — no design-token artifact
matching `OD_TOKEN_GLOBS` **and** no manifest in `OD_MANIFEST_GLOBS` referencing `open-design` — does the gate
record an honest SKIP (exit 3) with `VERDICT line reason=topology_unsupported`. This exists because the canon's
own report styles are not a UI product and would otherwise FAIL.

**`PATH` is deliberately ignored** in that determination, so the verdict is host-independent. And if the root
**has** a token artifact or declares OpenDesign, the declaration changes nothing and the audit runs — **a consumer
that has the surface and violates it still FAILs.** There is **no environment opt-in**, by design: an ambient
variable would turn a real consumer FAIL into a SKIP (same precedent as `CM-CANONICAL-ROOT-CLARITY`).

## Edge cases
- **Exit 3 is a SKIP, not a pass.** Never report it as "OpenDesign is satisfied"; it means *there is no UI here to
  satisfy*. A project that later adds a UI will start failing this gate, correctly.
- **The `PATH` blindness is intentional.** Checking whether `open-design-mcp` happens to be installed on the host
  would make the verdict depend on the machine running the gate.
- **Glob overrides are the consumer seam.** Projects whose theme sources are not `.css` in the default locations
  supply their own `--theme-globs` / `--token-globs` rather than editing the gate (§11.4.35).
- **The SKIP is genuinely narrow.** It requires *both* absences; a root with a token artifact but no OpenDesign
  declaration is audited and normally fails (a).
- **Honest scope (§11.4.6).** A PASS proves a declared dependency, a consumed token artifact, both themes and the
  presence of visual-regression tests. It does **not** prove the tokens are good, that no element overlaps, or
  that fonts do not collide — those are §11.4.162's layout-regression and §11.4.170's host-rendered pixel
  proofs, which are separate gates.

## Internal behaviour
Parses the flag set (exit 2 on an unknown argument), resolves `root` (exit 2 if none), guards `-d "$root"` (exit
2), then runs (a)–(d) in order, printing PASS/FAIL with the evidence each sub-check read. If no UI surface is
found and `--standalone-canon` was declared, it emits the `reason=topology_unsupported` VERDICT and exits 3. Exit
1 on any applicable failure, else 0. Read-only.

## Related scripts
- `scripts/gates/cm_opendesign_ui_system_mutation_test.sh` — the paired §1.1 mutation test; it injects a
  hardcoded hex with no token artifact and proves sub-check (b) flips to FAIL.
- `scripts/gates/cm_diagram_embedded_not_orphan.sh` — the §11.4.258 diagram sibling in the design-doc family.
- `scripts/gates/cm_canonical_root_clarity.sh` — the precedent for "declared `--standalone-canon`, no environment
  opt-in".

## Last verified
2026-12-04 — the four sub-invariants, the graceful-SKIP rule, the `PATH`-blind and no-env-opt-in decisions, flags
and exit contract read from `scripts/gates/cm_opendesign_ui_system.sh` (289 lines) in this worktree.
