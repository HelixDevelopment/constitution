# cm_multitrack_autoinstall_wired — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:40:00Z |
| Status | active |
| Anchor | §11.4.187(4) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Asserts that the multi-track auto-install is **wired into the constitution-pull seam**, not merely present: the installer exists, is executable and parses, `scripts/post_update_hook.sh` INVOKES it by repository path in live (non-comment) code, and the invocation carries the `AGENT_LABEL_DEFS_AUTOWIRE` consent switch so the bootstrap is idempotent and does not silently write agent config.

The verdict contract is the same in every branch: **0** PASS, **1** FAIL, **2**
BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3**
SKIP (the subject is genuinely absent — latent binding per §11.4.96, never PASS).
A control needle is consulted before any PASS or any empty-derived verdict, so a
blind instrument reports blindness rather than a clean zero (§11.4.201(7)(b),
§11.4.273).

## Prerequisites

- `bash` 4+ with `grep`, `sed`, `awk`.
- Read-only: the gate writes nothing and executes none of the commands it
  inspects.
- No network, no credentials, no database.

## Usage examples

```bash
# the default: judge the gate's own repository
bash scripts/gates/cm_multitrack_autoinstall_wired.sh

# judge another checkout
bash scripts/gates/cm_multitrack_autoinstall_wired.sh --root /path/to/project

# the paired §1.1 mutation test (proves the gate can FAIL)
bash scripts/gates/cm_multitrack_autoinstall_wired_mutation_test.sh
```

Reported on PASS: the installer path, the count of live call sites in the hook, and the consent switch name.

## Edge cases

- Commented-out or mentioned-only invocations do NOT satisfy the condition (comment lines are stripped before matching) — that is exactly the §11.4.196(F) configured-is-not-in-use state.
- A hook that cannot be read BLINDs the gate (exit 2); a repository with no `scripts/multitrack/` SKIPs (exit 3).
- A gate that cannot FAIL on an unwired installer would be decoration; the mutation test comments the invocation out and requires exit 1.

## Internal behaviour

Three conditions are evaluated in order: installer presence/executability/`bash -n` cleanliness, a live invocation in the pull hook, and the consent-switch presence. The first unmet condition names itself in the FAIL message.

## Related scripts

- `scripts/post_update_hook.sh` — the §11.4.164 pull seam whose STEP 4f runs the installer.
- `scripts/multitrack/install_agent_label_defs.sh` — the installer being wired.

- `scripts/gates/cm_multitrack_autoinstall_wired_mutation_test.sh` — the paired §1.1 mutation test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the
  gate together with its pair.

## Last verified

2026-12-07 — gate PASS against `main` of this repository; the paired mutation
test reports every sub-case GREEN.
