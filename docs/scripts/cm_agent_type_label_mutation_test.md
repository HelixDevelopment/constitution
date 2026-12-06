# cm_agent_type_label_mutation_test.sh — the §1.1 proof for `CM-AGENT-TYPE-LABEL`, with the widest mutant set in the tree

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:16:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Why this is not a tautology (§11.4.115(F))](#why-this-is-not-a-tautology-114115f)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_agent_type_label.sh` (§11.4.182 extension 8 / §11.4.231(F)). The
gate covers three cooperating pieces — the generator `scripts/multitrack/gen_agent_label_defs.sh`,
the installer `scripts/multitrack/install_agent_label_defs.sh`, and the PreToolUse hook — so the
mutant set is correspondingly large: `M0`–`M12`, `R1`–`R13`, `RV7`, `RM3`/`RM4`, `X1`–`X6`,
`S1`–`S11`, `E1`/`E2`, plus gate-level cases on the dispatch-log audit and removed-doc /
removed-script cases. Read the header before reading this guide; this file records the shape
and the contract, not all fifty-odd cases.

The cases fall into four families, and knowing which family a failure belongs to is most of the
diagnosis:

- **Generator** (`M0`–`M5`, `M11`) — idempotence (`$RANDOM` in a body must not change the
  output), never overwriting hand-made files, `--check` must not always exit 0 (a blind drift
  check), frontmatter effort must agree with the type name, colours outside the supported set
  must fail, `max` must not be silently dropped.
- **Installer** (`M10`, `R5`, `R6`, `R7`, `R8`, `R9`, `R10`, `R11`, `R12`, `R13`, `RM3`,
  `RM4`, `R23`–`R32`) — pruning discipline and root safety: never prune hand-made files, never
  prune a declared-but-unresolvable track, never prune with no usable config, never accept a
  user-level config dir (after symlink resolution), never allow an out-dir that contains one,
  never allow a project root equal to or above `HOME`, and honour `HOME`-empty passwd fallback.
- **Hook** (`M6`–`M9`, `M12`, `R1`, `R2`, `R3`, `R4`) — the agent-type check must run, must
  honour `AGENT_TYPE_LABEL_ENFORCE`, must not flag specialist/plugin types, must not count
  hand-made types, must record the audited bypass reason, must keep the reviewer text at
  `opus-xhigh`, must detect cross-track dispatch, must honour the call's own `model`/`effort`
  parameters, and must JSON-escape its WARN payload.
- **Hermeticity** (`E1`, `E2`) — an ambient `HP` in the caller's environment, or an ambient
  `AGENT_TYPE_LABEL_AGENTS_DIR`, must not change the verdict.

## Prerequisites

`bash`, the three components above, and a writable `${TMPDIR:-/tmp}`. Every case builds a
fresh tree with `fresh_tree`; the real scripts are only **copied**, never modified.

## Usage examples

```bash
bash scripts/gates/cm_agent_type_label_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case had the expected verdict |
| `1` | at least one case did not |
| `2` | environment error |

House convention. Each failing line prints `gate <verb>ed, wanted <want>` followed by the tail
of the last gate output, so a wrong-verdict case is diagnosable without re-running.

## What a FAIL means, and the top three causes

1. **`M3` — `--check` always exits 0.** The generator's drift check has become a no-op, so
  every `.claude/agents/` definition can drift from its track config with nothing noticing.
  This is the single most consequential mutant in the set.
2. **`R6`/`R7`/`R8`/`R10` — installer root safety.** The installer will write outside the
  project, or into a user-level agent config directory. Treat any of these as a §12-class
  host-safety defect, not a cosmetic one; `R10` in particular (project root equal to or above
  `HOME`) is how a generated file lands in the operator's home.
3. **`M6`/`R2`/`R3` — the hook stopped checking.** Dispatching on the wrong track then becomes
  invisible, and the §11.4.182 label stops being enforceable at the one seam where it is.

## Why this is not a tautology (§11.4.115(F))

Each `mutate` call applies a `sed` expression to a copy and the harness **refuses** if the copy
is byte-identical afterwards — a mutation whose diff changed nothing is a tautology and is
rejected as such. The mutations change what the generator emits or what the installer accepts,
never a literal the gate greps for.

## Related scripts

- `scripts/gates/cm_agent_type_label.sh` — the gate.
- `scripts/multitrack/gen_agent_label_defs.sh`, `install_agent_label_defs.sh`, `track_branch_label.sh` — the components under test.
- `Constitution.md` §1.1, §11.4.182 (extension 8), §11.4.231(F), §11.4.115(F).

## Last verified

2026-12-05T03:16:00Z — read directly from `scripts/gates/cm_agent_type_label_mutation_test.sh`
(lines 1–45 and the `mutate`/`check` helpers). Not executed here.
