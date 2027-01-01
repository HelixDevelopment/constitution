# scan_engine.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-24T12:00:00Z |
| Status | PROVISIONAL (implemented and tested with the real scanner on planted repositories; no census of host repositories, see Scope outs) |

## Table of contents

- [Overview](#overview)
- [Front ends](#front-ends)
- [Finding classes](#finding-classes)
- [Exit codes](#exit-codes)
- [Behaviour changes against the old scanners](#behaviour-changes-against-the-old-scanners)
- [Trusted configuration and budgets](#trusted-configuration-and-budgets)
- [Tests](#tests)
- [Scope outs and PROVISIONAL list](#scope-outs-and-provisional-list)
- [Related scripts](#related-scripts)

Source: `scripts/security/lib/scan_engine.py` (with `scan_runner.py` and `safe_source_io.py` beside it). Design: `reviews/scanner_design_r2/` and the structural design rev 3 (section 0 change map).

## Overview

One engine reads a repository through a scanner-owned bare mirror. It enumerates EVERY object of the source (not only the objects reachable from a branch list), dumps commit and tag messages into the mirror as extra blobs, plants control needles in the same mirror so they cross the same path as the real history, runs the pinned real `gitleaks` once with a trusted configuration, and maps every finding back to a source object. A scanner that cannot be shown to see its needles yields INCONCLUSIVE, never PASS. The two historical front ends, `scripts/gitleaks/gitleaks_run_scan.sh` (S) and `scripts/security/history_secret_scan.sh` (H), are thin callers of this engine.

## Front ends

- `scan_engine.py history --front S|H ...` — a git repository; `scan_engine.py dir ...` — a plain directory (`--no-git`).
- `gitleaks_run_scan.sh` prints the findings summary and `[evidence: <dir>]`; `history_secret_scan.sh <url>...` also writes a value-free TSV (`rule`, `file:line`, `commit12`, `entropy`), `<OUT>.replace.tsv` and prints `replace refs: N`, `non-commit refs: N`.

## Finding classes

`src` (reachable object), `orphan` (present in the object store but reachable from no ref), `wrap` (inside a wrapper such as a tag chain), `meta` (commit or tag message; listed as `meta/commits-NNNN.txt:N`, `meta/tags-NNNN.txt:N`), `alternate` (found only through an alternates store; a separate class), `needle` (the engine's own control needles, never reported as findings).

Verdict precedence: ERROR > FAIL > INCONCLUSIVE > PASS. `FAIL` reasons: `findings`, `replace-refs`, `noncommit-refs`, `keys-found`.

## Exit codes

S: 0 PASS, 1 FAIL, 2 usage or configuration, 3 INCONCLUSIVE. H: 1 FAIL, 2 usage/config, 3 INCONCLUSIVE, 4 scanner missing, 5 prerequisites, 6 scanner or unmapped finding or needle failure, 7 internal (for example the mirror already holds a `refs/scan/` or `refs/fetched/` ref).

## Behaviour changes against the old scanners

- D1: own orphan, wrapper and message findings FAIL; suppressing one needs a reviewed entry that names the object id.
- D3: `--ignore-gitleaks-allow` is always on: a `gitleaks:allow` comment never hides a secret.
- D4: only an explicit reviewed `-i` ignore file is honoured.
- D14: the default path allowlist is stripped from the trusted configuration.
- D15: the whole-line `generic-api-key` allowlist entries are removed.
- A secret that is reachable only through a replace ref, a non-commit ref (blob or tree), an annotated tag chain or a dangling object is now FOUND (the old S scanner listed only commits reachable from the branch list).
- Shallow sources are refused as BLIND (exit 3), including in `--exact-only`.
- Keys files and `--exact-only` notes go to stdout with sorted names; no key value is printed anywhere.
- Fake-scanner and PATH-shim legs of the old tests cannot exist any more by design (the scanner is sha256-pinned, git is the absolute trusted git); the decision logic is covered by `tests/security/test_scan_engine_*.sh`.

## Trusted configuration and budgets

`config/security/gitleaks_history.toml` (+ `.sha256`, `gitleaks_release.sha256`, `gitleaks_history.kept_entries.tsv`) and `config/security/scan_budgets.tsv` (`name value unit evidence`). A budget breach is a refusal (INCONCLUSIVE or ERROR), never a clean verdict.

## Tests

`tests/security/test_scan_engine_{cli,h,reader,runner,transfer,wrap,...}.sh` (matrices; pass the absolute engine path, the runner matrix takes `scan_runner.py`), `test_scan_engine_real_gitleaks.sh`, `test_scan_engine_mutations.sh` (the killer map over those matrices), and the realigned S/H suites listed in `docs/design/scanner_test_ids.tsv`. Test-only switch `SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER` lets the cli matrix (case C8c) run a stand-in scanner; it is read only by the engine under test and exercised by that case. The history-scan tests `test_history_secret_scan_deadlock.sh` and `test_history_secret_scan_ref_collision.sh` set it only while the repository's fake gitleaks (which emulates `gitleaks git` only, not the stdin calibration mode) is the scanner; with the pinned real gitleaks (`SCAN_ENGINE_GITLEAKS`) they do not set it, and the scan-dependent cases exit 77 `SKIP reason=topology_unsupported` when no pinned scanner is available. KNOWN LIMIT (pending item `CON-PENDING-SCANNER-WAIVER-AMBIENT`): the engine reads the switch from the ambient environment in production use too, and any non-empty value, including `0`, waives the pin.

## Scope outs and PROVISIONAL list

- No census of host repositories (operator decision D7); only planted repositories and this repository.
- Owed coverage: forged commit-graph, swapped loose/idx/midx, grafts, promisor, concurrent update, SHA-256 repositories; the reasons `object-format-mismatch`, `tag-chain-limit` and `budget-run-total` are never raised in tests (a very deep tag chain is enumerated and its innermost secret found).
- Owed needle kinds: evil-merge, type-change, symlink, attribute files, mergetag, author/tagger fields, refname, notes, replace, special path classes.
- The scanner binary provenance is a same-origin checksum.
- H over a network URL is PROVISIONAL (tested with paths and `file://`).
- The keys-pass positive control is weak.

## Related scripts

`docs/scripts/gitleaks_run_scan.md`, `docs/scripts/history_secret_scan.md`, `docs/scripts/gitleaks_lib.md`.
