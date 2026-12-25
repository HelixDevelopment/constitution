# cm_pr_delivery_anchor_wired.sh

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
  - [BLIND vs FAIL here](#blind-vs-fail-here)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-PR-DELIVERY-ANCHOR-WIRED` for **§11.4.297** (*"Pull-request delivery"*).

That anchor says: a project that declares pull-request delivery by a recorded operator decision delivers each
task on **one task branch** with **one pull request per task id**, assigned to its configured reviewers and read
back, self-reviewed on the platform and merged by its **author agent** unless the project configures a **human
merge gate**, only after its source-correctness GO and only in a form that keeps every reviewed commit on
`main`, read back and then retired. Evidence it cites resolves from its **head tree**; a submodule change lands as
its own pull request before the parent pin bump with **mirror parity** read back; enforcement claims carry
`ENFORCED`, `PROVISIONAL` or `UNCONFIRMED`.

This gate proves the rule is **present exactly once, carries its load-bearing phrases, matches its pinned text,
and is cross-referenced in both directions** across the canon:

| Surface | Asserted |
| --- | --- |
| Pinned text | the canon block, the mirror block and the **three refinement notes**, each note as its **whole paragraph**, each pinned by the **sha256 of its text without whitespace** |
| `Constitution.md` | one `### §11.4.297` block carrying the forensic order, the **nine** clauses (A)–(I) with the three amendment points (A.1)–(A.3) of §11.4.288, the honest boundary, every gate token, every escape-hatch flag and the citations to the anchors it composes |
| Composed anchors | §11.4.288 / .292 / .293 each carry a dated *"Refinement note (2026-11-07)"* pointing back — and the §11.4.288 note states the **three amendment points and nothing more** |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.297 block-start with the landing forms, the self-review, the human merge gate, the reviewer key, the parity words, the enforcement words and **both** gate tokens |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding, the `OWED-GATE-182..184` deferral rows (each naming a gate the canon block names), the account-name gate **with its mutation test**, and the post-update hook |

`--print-digests` is the maintenance affordance: it prints the sha256 pins so a legitimate edit to a refined
paragraph can be re-pinned deliberately, rather than the gate being loosened.

## Prerequisites
- `bash`, `grep`, `sha256sum`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the refinement-note paragraphs in the composed
  anchors, the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_pr_delivery_anchor_wired.sh

# explicit root
bash scripts/gates/cm_pr_delivery_anchor_wired.sh --root /path/to/constitution

# print the sha256 pins of the pinned blocks (for a deliberate re-pin)
bash scripts/gates/cm_pr_delivery_anchor_wired.sh --print-digests

# verdict lines only
bash scripts/gates/cm_pr_delivery_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `--print-digests`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, its pinned text matches, and every cross-reference and seam holds. |
| `1` | At least one assertion FAILed — a missing block, an incomplete clause set, a **pin mismatch**, an absent back-reference, or a missing seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |
| `3` | **SKIP** — no consumer list exists (the SKIP case the gate's own text records). |

### BLIND vs FAIL here
BLIND is reserved for "the instrument could not be trusted": a failed control needle, or a reading that came from
a blind instrument (§11.4.201(6), §11.4.273). In that case **nothing** about the anchor is established — no block
is "missing", the gate simply could not see. A **pin mismatch**, by contrast, is a genuine exit 1: the text on
disk is no longer the text that was pinned, which is exactly the drift the pin exists to detect.

## Edge cases
- **A pin mismatch is not automatically a defect to be silenced.** Either the paragraph was edited without
  re-pinning (a real drift the gate caught), or the edit was intended and the pin must be updated with
  `--print-digests`. Never widen the pin to "contains the phrase" to make it pass.
- **The §11.4.288 refinement note is bounded.** It must state the three amendment points and nothing more — a
  longer note means the amendment scope has crept beyond what §11.4.288 authorises.
- **Exactly one block-start per file**; a duplicate is the §11.4.227(B) duplication shape.
- **Whitespace-insensitive pinning.** The sha256 is taken over the text without whitespace, so reflowing a
  paragraph does not trip the pin — but changing a word does.
- **The account-name gate is a seam, and its mutation test is asserted too.** A gate present without a
  mutation test is unvalidated instrumentation (§11.4.115(F)).
- **Honest scope (§11.4.6).** A PASS proves the rule's **text** is present, pinned, and wired. It does not prove
  any pull request was actually opened, assigned, self-reviewed, merged by the right actor, or retired — those
  are §11.4.297's runtime obligations, and the account-name gate plus `OWED-GATE-182..184` track the rest.

## Internal behaviour
Parses `--root` / `--quiet` / `--print-digests`, guards the root and `mktemp` as BLIND (2), defines `blind()` to
exit 2 with a reason, and runs the control needles before any verdict. It then extracts the single
`### §11.4.297` block and asserts the clause markers and amendment points; computes whitespace-stripped sha256
digests over the pinned paragraphs and compares them to the recorded pins (printing them under
`--print-digests`); checks the three refinement notes as whole paragraphs; checks the four mirrors for one compact
block-start each; then the generated artefacts and the seam list including the account-name gate and its mutation
test. Failures print one line each; exit 0 when none, else 1 (or 3 for the no-consumer-list SKIP).

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_pr_delivery_account_name_free.sh` — the account-name seam this gate asserts is both present
  and mutation-tested.
- `scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it edits a pinned
  paragraph, drops a back-reference and removes a seam row in turn, and proves the gate refuses (and that
  breaking the needle yields BLIND, never a silent PASS).
- `scripts/gates/cm_release_gate_anchor_wired.sh` — the §11.4.298 sibling; `OWED-GATE-182..184` are the deferred
  item-level seams.

## Last verified
2026-12-04 — the asserted surfaces, the sha256 pinning discipline, the SKIP case, flags and exit contract read
from `scripts/gates/cm_pr_delivery_anchor_wired.sh` (537 lines) in this worktree.
