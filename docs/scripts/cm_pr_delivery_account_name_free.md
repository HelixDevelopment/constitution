# cm_pr_delivery_account_name_free.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The corpus](#the-corpus)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-PR-DELIVERY-ACCOUNT-NAME-FREE` for **§11.4.297(D)(1)** and **§11.4.297(H)(2)**.

§11.4.297 carries the pull-request reviewer rule into the constitution and keeps the reviewer and assignee
**names out of it**: account names are the consuming project's **DATA** (§11.4.17, §11.4.35). This gate proves
that for the accounts a consumer actually declares.

The crucial design property: it reads the consumer's reviewer and assignee accounts **at run time from the
consumer's own delivery configuration** — never from this repository. **This file and its mutation test store no
account name.** It then scans a declared corpus of the constitution for each one as a **whole account name**,
case-insensitively, in both the raw text **and a normalised form** of it (so homoglyph and look-alike spellings
are caught too).

### The corpus
The gate scans this corpus, **not** the whole tree — a PASS says nothing about files outside it:

- **the canon and its carriers:** `Constitution.md`, `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`,
  `README.md`, `CHANGELOG.md`, `constitution_index.yaml`;
- **the generated forms:** `groups/*.md`, `progressive/rules/*.md`, `progressive/catalog.json`,
  `progressive/rules_manifest.json`;
- **the gates, their tests and their registries:** `scripts/gates/cm_pr_delivery_*`,
  `scripts/gates/cm_release_gate_*`, the generated propagation gates `cm_covenant_114_297_*` and
  `cm_covenant_114_298_*`, `gate_ledger_deferrals.tsv`, `covenant_propagation_anchors.tsv`,
  `rule_seam_bindings.tsv`, `docs/owed_gate_implementations.md`, `tests/test_post_update_hub_gates.sh`,
  `scripts/post_update_hook.sh`, `config/full_suite_manifest.tsv`, `scripts/anchors/anchor_lib.py`,
  `scripts/anchors/tests/test_query_us2.py`;
- **the guides:** every `docs/guides/**/*.md`;
- **with `--changed-since REV`:** every file git reports changed since `REV` — committed, staged, unstaged and
  untracked-not-ignored, listed NUL-separated with `core.quotePath=false` so any file name is read exactly — plus
  the **staged** version of each such file when it differs from the working tree or the working file is gone
  (labelled `index:<path>`), plus the target text of a changed symbolic link (and the file it points to when that
  lies inside the root), plus the **names** of the changed paths. So a later pull request is scanned over exactly
  the files, versions and names it touches.

## Prerequisites
- `bash`, `awk`/`grep`, `git` (for `--changed-since`), `mktemp`.
- A **consumer delivery configuration** declaring the reviewer and assignee accounts.

## Usage examples
```bash
# scan using the consumer's declared reviewers/assignees
bash scripts/gates/cm_pr_delivery_account_name_free.sh \
  --root /path/to/constitution --consumer-config config/delivery.yaml

# scan a pull request's own change set too
bash scripts/gates/cm_pr_delivery_account_name_free.sh \
  --root . --consumer-config config/delivery.yaml --changed-since origin/main

# forbid an extra account without putting it in the constitution
bash scripts/gates/cm_pr_delivery_account_name_free.sh \
  --consumer-config config/delivery.yaml --forbid-login some-account
```
Flags: `--root <dir>`, `--consumer-config <file>` (repeatable), `--reviewers-key`, `--assignees-key`,
`--forbid-login` (repeatable), `--changed-since REV`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — no declared account name appears in the corpus; the PASS line names every configuration and database it checked. |
| `1` | At least one account name appears in the corpus. |
| `2` | **BLIND** — the root is not a directory, a required tool is missing, `mktemp` failed, a configuration is missing its key or has it present-and-empty, a value is malformed, a data file was passed as a configuration, an unreadable `REV`, a corrupt database header, an unreadable changed file, or any other condition under which a name could have been missed. |
| `3` | **SKIP** — the key is absent and no consumer list exists (nothing declared for that key). |

The BLIND set is deliberately exhaustive in one direction: **every condition under which an account name could
have slipped through unread** exits 2, not 0. That includes passing a *data file as a configuration* — a mistake
that would otherwise leave the real configuration unscanned. **Exit 3 means the consumer declared nothing for the
key**, so nothing was searched; that is honestly distinct from both PASS and FAIL and must not be quoted as
compliance.

## Edge cases
- **No account names live in this repository.** If you are tempted to add one to debug the gate, add it via
  `--forbid-login` on your command line instead — otherwise this gate will (correctly) flag its own source.
- **Normalisation catches look-alikes.** A Cyrillic or fullwidth spelling of a Latin account name is a hit,
  because the gate compares a normalised form as well as the raw text.
- **`--changed-since` also scans the INDEX version** when it differs from the working tree — so a staged-then-
  reverted line is still caught.
- **Changed file *names* are scanned**, not just contents: an account name in a filename is the same disclosure.
- **The corpus is bounded on purpose.** Adding a new carrier file means adding it to this gate's corpus in the
  same change; a green exit 0 does not cover files outside the list.
- **Honest scope (§11.4.6).** A PASS proves none of the **declared** accounts appear **in the scanned corpus**.
  It does not prove the consumer declared every account it actually uses, nor that no undisclosed spelling
  variant exists that the normalisation table does not cover — the gate's own header names four normalisation
  steps that no case discriminates yet, tracked as open follow-ups rather than claimed.

## Internal behaviour
Parses the flag set (`usage` on a missing value), guards `ROOT`, `mktemp` and each required tool as BLIND (2).
Reads each `--consumer-config` with `parse_conf FILE KEY`, which exits 3 when the key is absent, 4 when a value is
malformed and 5 when the key resolves to no accounts — all mapped to BLIND/SKIP, never to a silent empty set. It
builds the corpus (the fixed list plus `--changed-since` additions, including index versions and symlink targets),
then scans each file for each account as a whole word in both raw and normalised text. Hits print file:line; exit
1 on any hit, 3 when nothing was declared, else 0.

## Related scripts
- `scripts/gates/cm_pr_delivery_anchor_wired.sh` — the sibling proving the §11.4.297 rule itself is present and
  wired; this gate is one of its asserted seams.
- `scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh` — the paired §1.1 mutation test; it stores no
  account name and drives the gate through synthetic configurations.
- `scripts/gates/cm_release_gate_anchor_wired.sh` — the §11.4.298 release-gate sibling.

## Last verified
2026-12-04 — the corpus list, the run-time configuration read, the BLIND/SKIP contract, the normalisation design
and the open normalisation follow-ups read from `scripts/gates/cm_pr_delivery_account_name_free.sh` (576 lines)
in this worktree.
