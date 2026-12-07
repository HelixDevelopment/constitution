# cm_installer_snippets_consistent.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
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
`CM-INSTALLER-SNIPPETS-CONSISTENT`.

`install_constitution.sh --print-snippets` is the **single source** of the copy-paste install commands. This
gate **runs** it and compares the output against an oracle written **here**, independently of the installer's
own table — the §11.4.245 oracle-independence discipline: a test that reads its expectation from the code under
test can only ever agree with it.

The oracle asserts the output is exactly the five upstream raw URLs, each line of the form

```text
curl -fsSL '<https url>' | bash
```

with **no duplicates** and **nothing else**.

With `--docs-root DIR` it additionally requires that **every installer raw URL appearing in any `DIR/**/*.md`**
is one of the five. A doc pointing at a stale or invented install URL is the failure this half catches — the
snippet is correct and the documentation tells users to run something else.

## Prerequisites
- `bash`, `python3`.
- The installer at `scripts/install_constitution.sh`, or `--installer` pointing at it. It must support
  `--print-snippets`.
- Optional: a docs root to cross-check.

## Usage examples
```bash
# verify the snippet output against the independent oracle
bash scripts/gates/cm_installer_snippets_consistent.sh

# also require every doc's install URL to be one of the five
bash scripts/gates/cm_installer_snippets_consistent.sh --docs-root docs

# check a mutated installer copy (how the mutation test isolates itself)
bash scripts/gates/cm_installer_snippets_consistent.sh --installer /tmp/mutant/install_constitution.sh
```
Flags: `--installer <path>`, `--docs-root <dir>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — the snippet set matches the oracle exactly, and (with `--docs-root`) every doc URL is one of the five. |
| `1` | **FAIL** — a missing/extra/duplicate/wrongly-shaped snippet, or a doc URL outside the five. |
| `2` | **BLIND** — the installer or docs root is not found, or `--print-snippets` printed **nothing**. |
| `64` | Usage error — a flag without a value, or an unknown argument. |

The BLIND path is stated as a **control needle**: *the oracle's own first URL must be found in the output; a run
that prints nothing is BLIND.* That is the correct shape — an installer whose `--print-snippets` silently emits
zero lines would otherwise "pass" an equality check against an empty set, and the user would ship an install
page with no commands on it. **Exit 2 means the gate could not obtain an output to compare**; treat it as a
broken instrument to fix, not as "the snippets are fine".

## Edge cases
- **Exactness is the point.** An *extra* correct-looking URL is a FAIL: a sixth mirror appearing silently is a
  drift nobody reviewed.
- **Line shape is asserted**, not just the URL — `curl -fsSL '<url>' | bash`. A doc suggesting
  `curl <url> | sudo bash` fails the shape check even though the URL is right.
- **`--docs-root` scans `DIR/**/*.md`**, so a stale URL in a changelog or an old guide is caught too. If your
  project legitimately documents a historical URL, that is a deliberate exemption decision, not something this
  gate should silently tolerate.
- **The oracle lives in the gate.** When the intended snippet set changes, the gate must change in the same
  commit — that coupling is the feature (§11.4.245), not an inconvenience.
- **Honest scope (§11.4.6).** A PASS proves the printed snippets and documented URLs agree with a fixed oracle.
  It does not prove the URLs resolve, that the remote serves the expected content, or that `bash` on the user's
  machine can run the script — fetchability and install success are separate gates.

## Internal behaviour
Resolves the installer and optional docs root (BLIND 2 on either missing), creates a `mktemp -d` with an EXIT
trap, runs `--print-snippets` and captures stdout. An empty capture is BLIND (2). The embedded Python step then
regex-extracts each snippet line, asserts the closed five-URL set with the required shape and no duplicates, and
— when a docs root is given — greps every `*.md` for installer raw URLs and checks membership. Read-only.

## Related scripts
- `scripts/install_constitution.sh` — the snippet source under test (`--print-snippets`).
- `scripts/gates/cm_installer_snippets_consistent_mutation_test.sh` — the paired §1.1 mutation test; it mutates
  the installer's snippet table and a doc URL, and proves the gate flips to exit 1.
- `scripts/gates/cm_installer_no_push_no_force.sh`, `cm_installer_script_modes.sh`,
  `cm_installer_truncation_safe.sh` — the other installer-family gates.

## Last verified
2026-12-04 — oracle shape, control needle, flags and the four-value exit contract read from
`scripts/gates/cm_installer_snippets_consistent.sh` (80 lines) in this worktree.
