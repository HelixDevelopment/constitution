# Step 3 — the gate suite runs in the consumer

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:29:59Z |
| Status | active |

## Table of contents

- [3a — default invocation (no `--root`): the gates measure the CONSTITUTION, not the consumer](#3a-default-invocation-no---root-the-gates-measure-the-constitution-not-the-consumer)
- [3b — pointed at the consumer with `--root`: two work, two fail, one is BROKEN](#3b-pointed-at-the-consumer-with---root-two-work-two-fail-one-is-broken)
  - [BROKEN — `cm_doc_reachability --root <consumer>` refuses on a consumer](#broken-cm_doc_reachability---root-consumer-refuses-on-a-consumer)
- [Verdict](#verdict)
- [NOT wired in a consumer (step-3 scope)](#not-wired-in-a-consumer-step-3-scope)

Raw captures: `raw/03*.log`. Every gate was invoked from the consumer's own constitution copy
(`submodules/constitution/scripts/gates/`), with cwd = the consumer root.

## 3a — default invocation (no `--root`): the gates measure the CONSTITUTION, not the consumer

| Gate | Exit | What it actually measured |
| --- | --- | --- |
| `cm_doc_reachability.sh` | 0 PASS | `root=/mnt/DATA1TB/projects/llm_catalog/submodules/constitution` — 1937 docs, 0 orphans, **constitution's docs** |
| `cm_script_docs_ratchet.sh` | 0 PASS | `TOTAL live=19 <= ceiling=19` — **constitution's** `scripts/` |
| `cm_docs_composite_sync.sh` | 2 SKIPPED (UNVERIFIED) | formats-export switch OFF (`constitution-default`); names the consumer's policy path |
| `cm_gate_ledger_ratchet.sh` | 0 PASS | `unimplemented=0 baseline=0 fails=0` — constitution's own corpus |
| `cm_python_lint_ratchet.sh` | 0 PASS | `TOTAL 2755 <= ceiling 2980 (312 files)` — constitution's Python |

Four green verdicts that say **nothing about the consumer**: each gate's default root is the tree it
lives in. Run from a consumer they are self-tests of the constitution — honest, but not evidence
about the consumer. `cm_gate_ledger_ratchet` is the only one whose `--root` is documented as a
*constitution-submodule root*, so consumer use is by design out of scope.

## 3b — pointed at the consumer with `--root`: two work, two fail, one is BROKEN

| Gate | Exit | Verdict |
| --- | --- | --- |
| `cm_script_docs_ratchet.sh --root <consumer>` | 1 | **FAIL** `RATCHET_BASELINE_MISSING` — no `docs/findings/script_docs_ratchet.tsv` in the consumer |
| `cm_python_lint_ratchet.sh --root <consumer>` | 1 | **FAIL** `RATCHET_BASELINE_MISSING` — no `docs/findings/python_lint_ratchet.tsv`; correctly fenced `submodules/` as third-party (§11.4.79(6)) |
| `cm_docs_composite_sync.sh --root <consumer>` | 2 | SKIPPED (UNVERIFIED) — export switch OFF |
| `cm_doc_reachability.sh --root <consumer>` | **3** | **BROKEN SEAM** (below) |

The two ratchets behaved correctly. A missing baseline is "the absence of the mechanism, not
compliance" (their own words) — an honest FAIL naming the exact seed command, not a fabricated PASS.

### BROKEN — `cm_doc_reachability --root <consumer>` refuses on a consumer

```text
❌ CM-DOC-REACHABILITY: USAGE — instrument missing:
   /mnt/DATA1TB/projects/llm_catalog/scripts/testing/doc_reachability_report.py
   (this gate consumes it by reference; it does not re-implement the walk).
exit: 3
```

The gate consumes a Python instrument, but it looks for it **under `--root`** instead of under the
constitution. Pointed at a consumer it therefore cannot run at all unless the consumer vendors a
copy of the instrument — which contradicts the "consumes it by reference, does not re-implement"
design (§11.4.177). The two behaviours combine badly:

- **no `--root`** → PASS, measuring the constitution (a green that means nothing about the consumer);
- **`--root <consumer>`** → exit 3 USAGE, measuring nothing at all.

There is no invocation in which this gate validates a consumer's document reachability. Exit code
`3` is also undocumented — the gate's own header documents `0` PASS / `1` FAIL / `2` REFUSE only.

## Verdict

| Check | Command | Exit | Verdict |
| --- | --- | --- | --- |
| doc reachability, constitution scope | `bash cm_doc_reachability.sh` | 0 | PASS (not consumer-relevant) |
| doc reachability, consumer scope | `bash cm_doc_reachability.sh --root <consumer>` | 3 | **BROKEN** — instrument resolved under `--root` |
| script-docs ratchet, constitution | `bash cm_script_docs_ratchet.sh` | 0 | PASS (not consumer-relevant) |
| script-docs ratchet, consumer | `--root <consumer>` | 1 | FAIL — baseline absent (consumer config gap) |
| docs composite sync | `bash cm_docs_composite_sync.sh [--root …]` | 2 | SKIP (UNVERIFIED) — export switch OFF |
| gate-ledger ratchet | `bash cm_gate_ledger_ratchet.sh` | 0 | PASS (constitution corpus, by design) |
| python lint ratchet, constitution | `bash cm_python_lint_ratchet.sh` | 0 | PASS |
| python lint ratchet, consumer | `--root <consumer>` | 1 | FAIL — baseline absent (consumer config gap) |

## NOT wired in a consumer (step-3 scope)

- No ratchet baselines: `docs/findings/script_docs_ratchet.tsv`, `docs/findings/python_lint_ratchet.tsv`.
- No `docs/context/doc_export.policy`, so composite sync is permanently `SKIPPED (UNVERIFIED)`.
- No `scripts/testing/` at all — which is exactly why `cm_doc_reachability --root` refuses.
- Setup seeds none of the above; there is no `--baseline`/`--seed` flag in `scripts/setup.sh`.
