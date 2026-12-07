# cm_full_suite_manifest_complete.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:33:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Proves the **full-suite manifest** (`config/full_suite_manifest.tsv`) of a repository's **COMMITTED tree (`HEAD`)**
still matches its test census: every census file has exactly one row, no row is stale, the runner guide's census block
is current, and the excluded set is the reviewed one.

It does this by running the repository's **own** runner — `scripts/run_full_suite.sh --verify-manifest` — never a
second census of its own (§11.4.227: one detector, not two that can drift apart). Anchor: **§11.4.40** (full-suite
retest before a release tag) — a manifest that does not match its census makes the full suite un-runnable, and nothing
in the commit path refused it.

**Forensic basis (measured 2026-11-13):** commit `ff539dc8` added three census files without running
`--generate-manifest --write`; five later commits edited them and `main` ended with
`RESULT: MANIFEST-MISMATCH (3 problem(s); nothing was run)`. The runner already refused a full run; nothing refused
the commit or the pull. This gate is that seam, invoked by `scripts/post_update_hook.sh` (step 5b) on every pull.

## Prerequisites
- `bash`, `git`.
- `--root` — repository directory (default: the constitution directory holding this script); it must be the **top of
  a git work tree** (a submodule checkout or a linked worktree is fine).
- The repository's `scripts/run_full_suite.sh` (run with `bash`, so its executable bit does not matter).
- A trap-cleaned temp directory; the gate clears caller-supplied repository-locating git variables (`GIT_DIR`,
  `GIT_INDEX_FILE`, …) before it runs any git command, because round 1 was measured writing into the caller's
  repository under an ambient `GIT_INDEX_FILE`.

## Usage examples
```bash
# the release-gating check against the default root
bash scripts/gates/cm_full_suite_manifest_complete.sh

# terse
bash scripts/gates/cm_full_suite_manifest_complete.sh --quiet

# a different repository
bash scripts/gates/cm_full_suite_manifest_complete.sh --root /path/to/repo --quiet

# print the header
bash scripts/gates/cm_full_suite_manifest_complete.sh --help
```
Flags: `--root <dir>`, `--quiet`, `--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — HEAD's manifest verified (`RESULT: MANIFEST-OK`, census total above zero) **and** every control-needle member was seen. |
| `1` | FAIL — the committed tree is wrong: a `MANIFEST:` problem from the runner, a refusal of HEAD's manifest, or HEAD carrying the runner but no manifest. The fix command is printed. |
| `2` | BLIND — the instrument cannot be trusted or HEAD cannot be judged (manifest without runner at HEAD, not the top of a work tree, no commit, export failed, unexpected exit code or missing `RESULT:`, zero census total, or a control-needle member not seen). |
| `3` | SKIP — nothing inspected: HEAD (or the directory) has neither the runner nor a manifest. |
| `64` | Usage error. |

A zero-problem answer is **never** reported from a blind instrument (§11.4.201(6), §11.4.273).

## Edge cases
- **What is judged is HEAD, never the working tree.** The gate exports HEAD into a private temporary repository
  (objects borrowed read-only via an alternates file, index from `git read-tree`, files from `git checkout-index`) and
  runs the runner HEAD carries against that export. Uncommitted, staged and untracked changes are **not** judged; when
  any exist the gate says so in a `NOTE` line without changing the verdict. Judge a change by committing it first.
- **Control needle (§11.4.273(f) — every member of the FAIL set).** Before HEAD is judged, the SAME runner is pointed
  at two throwaway repositories: one with a tracked census file without a row, a row whose file does not exist, an
  excluded row without an accepted lock and a stale guide census block (the runner MUST report all four
  `MANIFEST:` lines and exit 3); one with a duplicated manifest row (the runner MUST refuse it and this gate's own
  classifier MUST read that as a committed-manifest defect). A runner or classifier that would miss any member makes
  the gate end BLIND, never PASS.
- **Excluded-set roster drift** is a FAIL: when the runner answers exit 0 with a
  `NOTE: excluded set last accepted by …` whose acceptor is not on the committed operator roster, the gate refuses it.
- **Runner present at HEAD but manifest absent** → BLIND (`2`) — an unrunnable-but-declared state is not a SKIP.
- **Honest boundary (§11.4.6):** it proves HEAD's manifest matches the census **as HEAD's runner computes it**. It
  runs no test, does not validate a row's class beyond the runner's own rules, does not judge uncommitted work, and
  does not stop a commit by itself — it reports at the pull seam. The export follows HEAD's `.gitattributes` but not
  the caller's global/system git configuration.

## Internal behaviour
1. Parses `--root`/`--quiet`; a usage error is `64`.
2. Clears caller repository-locating git variables; verifies the root is the top of a work tree with a commit.
3. Exports HEAD into a private temp repo via an alternates file + `read-tree` + `checkout-index`.
4. Runs the control needles against two throwaway repositories; any missed member ⇒ BLIND.
5. Runs `bash scripts/run_full_suite.sh --verify-manifest` against the export and classifies the result:
   `MANIFEST-OK` + non-zero census total ⇒ PASS; a `MANIFEST:` problem or refusal ⇒ FAIL; anything unrecognised ⇒ BLIND.
6. Prints `NOTE` lines for uncommitted work plus the verdict, and removes the temp dir via its trap.

## Paired mutation
`scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It plants a census file with no manifest row and a stale row in a fixture repository, requiring FAIL;
and it removes a control-needle member's expectation, requiring BLIND — proving the needle catches a runner that
silently stopped reporting a class.

## Related scripts
- `scripts/run_full_suite.sh --verify-manifest` / `--generate-manifest --write` — the authoritative census/manifest pair
  this gate delegates to.
- `config/full_suite_manifest.tsv`, `config/full_suite_excluded.lock`, `config/full_suite_operators.roster` — the
  manifest, the reviewed excluded set and its acceptor roster.
- `scripts/post_update_hook.sh` — invokes this gate (step 5b) on every constitution pull.
- `Constitution.md` §11.4.40, §11.4.227, §11.4.273, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:33:30Z — `bash scripts/gates/cm_full_suite_manifest_complete.sh --quiet` → exit `0`:

```text
CM-FULL-SUITE-MANIFEST-COMPLETE: PASS — .../pi-agent-9e4be5da-d339-45c-258e3def (HEAD dda4e5a39019): manifest matches the census (1155 census file(s))
```
