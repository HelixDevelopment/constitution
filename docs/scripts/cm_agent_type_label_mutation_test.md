# cm_agent_type_label_mutation_test.sh — the §1.1 proof for `CM-AGENT-TYPE-LABEL`, with the widest mutant set in the tree

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T00:06:20Z |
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
- **R33** (`P33a`, `P33b`, `R33`): R33 is killed on every host by putting an emulated buggy `sha256sum` (error and no hash when run on stdin in a cwd holding a `-` directory; delegates to the host tool otherwise) first on PATH. `P33a` checks the emulation (known hash of `probe\n`, exit status, both with and without a `-` directory), `P33b` requires the clean tree to PASS under the same PATH. There is no SKIP and no skip reason code; the unit exit code stays 0 / 1 / 2 as documented.
- **Installer** (`M10`, `R5`, `R5c` (no-op control, must PASS), `R6`, `R7`, `R8`, `R9`, `R10`, `R11`, `R12`, `R13`, `RM3`,
  `RM4`, `R23`–`R32`) — pruning discipline and root safety: never prune hand-made files, never
  prune a declared-but-unresolvable track, never prune with no usable config, never accept a
  user-level config dir (after symlink resolution), never allow an out-dir that contains one,
  never allow a project root equal to or above `HOME`, and honour `HOME`-empty passwd fallback.
- **Hook** (`M6`–`M9`, `M12`, `R1`, `R2`, `R3`, `R4`) — the agent-type check must run, must
  honour `AGENT_TYPE_LABEL_ENFORCE`, must not flag specialist/plugin types, must not count
  hand-made types, must record the audited bypass reason, must keep the reviewer text at
  `opus-xhigh`, must detect cross-track dispatch, must honour the call's own `model`/`effort`
  parameters, and must JSON-escape its WARN payload. `M9` (the marker check) spent time as a
  **survivor**: the gate's golden-FALSE fixture was written without the `.md` suffix the hook
  globs, so the arm passed because the file was invisible, not because the marker worked. Both
  fixed 2026-12-07 — the fixture now carries `.md` and the gate asserts it exists, plus a control
  needle requires the same file WITH the marker to block. `M9` now fails the gate as intended.
- **Hermeticity** (`E1`, `E2`) — an ambient `HP` in the caller's environment, or an ambient
  `AGENT_TYPE_LABEL_AGENTS_DIR`, must not change the verdict.

## Prerequisites

`bash`, the three components above, and a writable `${TMPDIR:-/tmp}`. Every case builds a
fresh tree with `fresh_tree`; the real scripts are only **copied**, never modified.

## Usage examples

```bash
bash scripts/gates/cm_agent_type_label_mutation_test.sh
```

## Runtime and cost (measured, not guessed)

Every case runs the **whole** `CM-AGENT-TYPE-LABEL` gate against a fixture tree, so one case costs
one full gate run plus a fixture copy:

| Component | Measured 2026-12-07 on this host |
| --- | --- |
| `fresh_tree` (copy `scripts/multitrack` + `scripts/hooks` + gate + docs + config) | ~0.03 s |
| one full gate run (`--quiet`) | ~100–105 s (1 m 37 s – 1 m 45 s observed) |
| **one case** | **~1.7 min** |
| the whole suite (~80 gate invocations) | **~2.2 h** |

The gate's own time is spread across ~40 mid-sized probe operations (each installer invocation and
each canonicalisation probe is ~2 s; 42 operations over 0.5 s account for 75 s of an 81 s traced
span), not concentrated in one pathological step. Consequences worth knowing:

- a 900 s budget for this suite is **structurally impossible** at the measured cost — it needs a
  multi-hour budget, or a smaller case set run on every build with the full set on a cadence;
- each case therefore prints its own `(<elapsed>s)` and the run ends with a
  `TIMING: <n> cases, <t>s total, mean <m>s/case` line, so a budget can be set from evidence and a
gate that slows down is visible;
- do **not** shorten the suite by deleting mutants — that trades the only proof the gate is not a
  bluff for wall-clock, and survivors like `M9` are exactly what the long set exists to expose.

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

A non-tautological mutation can still **survive**, and that is a second, different defect: the
mutation really does change behaviour, but the gate's probe never reaches the changed code. `M9`
was precisely this — the mutant hook provably blocks a hand-made type (exit 2, reproduced by
driving it directly), yet the gate kept passing because its golden-FALSE fixture was named without
the `.md` suffix the hook globs. The fix is on the gate side (fixture named `.md`, existence
asserted, plus a control needle requiring the marked file to block); the mutation stays. Read a
survivor as "the gate cannot see this", never as "the mutation is harmless".

## Related scripts

- `scripts/gates/cm_agent_type_label.sh` — the gate.
- `scripts/multitrack/gen_agent_label_defs.sh`, `install_agent_label_defs.sh`, `track_branch_label.sh` — the components under test.
- `Constitution.md` §1.1, §11.4.182 (extension 8), §11.4.231(F), §11.4.115(F).

## Last verified

2026-12-07 — `M9` executed against the fixed gate (mutant → `❌ HOOK: hand-made T<N> type counted as
generated … exit 2` → gate exit 1; clean toolchain → `✅` on both the golden-FALSE and the control
needle → gate exit 0), and the per-case cost measured (1 m 37 s – 1 m 45 s per gate run; `fresh_tree`
0.03 s). The remaining mutants were not re-executed individually in this pass; the full suite was
launched after the fix (its `TIMING` line and per-case `OK` lines are the record). The 2026-12-05
entry below was a read-only verification and is kept as the text-accuracy record.
