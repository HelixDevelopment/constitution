# cm_agent_type_label.sh

| Field | Value |
|---|---|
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
The `CM-AGENT-TYPE-LABEL` gate for **§11.4.182 (extension 8)** and **§11.4.231(F)**. Those anchors bake the
work-stream label into *generated* agent types named `T<N>-<branch>-<model>-<effort>`, because the agent
platform's agent list renders only `<subagent_type>` plus live progress — the label has to be in the type
name or it is invisible.

The gate proves the toolchain really does that **by behaviour**, not by inspecting source: it drives the real
generator, installer and hook inside a throwaway `mktemp -d` fixture and asserts eight groups:

1. **PRESENCE + PARSE** — generator, installer, hook, frontmatter checker, colour data file and the three
   convention docs exist; shell files pass `bash -n`; the Python checker compiles.
2. **GENERATION** — a fixture track/branch yields exactly `models × efforts` files, each named per the
   selected shape (`--model-names false` → `T<N>-<san>-<model>-<effort>`; `--model-names true` → the
   non-opus types drop the model segment, opus keeps it), each passing the strict independent frontmatter
   parser; the §11.4.209/§11.4.211 reviewer text appears in the `opus-xhigh` body **only**.
3. **IDEMPOTENCE** — a second run is byte-identical and reports `written=0`.
4. **CHECK** — `--check` is 0 on a clean tree, 1 on a deleted file, 1 on a hand-edited generated file.
5. **REFUSAL** — a hand-made file with a colliding name is never overwritten.
6. **INSTALLER** — installs into a fixture project's `.claude/agents`, keeps hand-made agents, prunes only
   stale *generated* files, keeps the other model's files on a partial `--models` run, and refuses a project
   whose `.claude` is the user-level `CLAUDE_CONFIG_DIR`.
7. **HOOK** — a `general-purpose` dispatch with generated types present warns under `AGENT_TYPE_LABEL_ENFORCE`
   off and blocks with it set; label types, specialist types and plugin types are never touched; an empty
   bypass reason does not bypass; a type of *another* track warns/blocks; a call whose `model` or `effort`
   parameter differs from the type name blocks under enforce while a matching one does not.
8. **DISPATCH-LOG** (optional) — audits a JSONL of `{subagent_type,description}` dispatches.

## Prerequisites
- `bash`, `sha256sum`, `python3`.
- The generator, installer, hook and frontmatter checker under their default paths, all shipped by the
  constitution. `--gen` / `--installer` / `--hook` / `--checker` / `--colors` / `--doc-dir` override them
  (this is how the mutation test isolates itself against a mutated copy).
- Writes only inside a `mktemp -d` fixture; the real repository is untouched.

## Usage examples
```bash
# the release-gating check, default paths
bash scripts/gates/cm_agent_type_label.sh

# the shape the current projects use: model segment dropped for non-opus types
bash scripts/gates/cm_agent_type_label.sh --model-names true

# audit a recorded dispatch log instead of driving the hook live
bash scripts/gates/cm_agent_type_label.sh \
  --dispatch-log docs/requests/agent_registry.jsonl --agents-dir .claude/agents --mode enforce

# quiet: only the verdict banner
bash scripts/gates/cm_agent_type_label.sh --quiet
```
Flags: `--gen`, `--installer`, `--hook`, `--checker`, `--colors`, `--doc-dir`, `--dispatch-log`,
`--agents-dir`, `--model-names false|true`, `--mode warn|enforce`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every assertion passed. |
| `1` | At least one assertion FAILed. |
| `2` | Usage error — unknown argument, a missing value, or `--model-names` / `--mode` outside its closed set. |

This gate has **no BLIND exit**. It does not read a shared instrument it could be blind *through*: it drives
the real tools and reads their exit codes and bytes. A missing or unparseable tool is a **FAIL (1)**, not a
BLIND, because the gate's own precondition (presence + parse) is assertion 1 — a first-class failure, not an
undecidable read. Do not read exit 1 as "the gate could not decide"; read the per-assertion `✅` / `❌` lines.

## Edge cases
- **`--dispatch-log` without `--agents-dir`** audits nothing useful: the track of a dispatch is derived from
  the generated types in the agents dir. Supply both.
- **`--model-names true` is not a weakening.** Both shapes are legal under §11.4.182; the gate asserts the
  *selected* shape consistently across the whole run, so a half-migrated set of files is caught either way.
- **Environment opt-in.** The hook's two switches (`AGENT_TYPE_LABEL_ENFORCE`, `AGENT_TYPE_LABEL_BYPASS`) are
  read from the hook process's own environment, so they are session-wide, not per-call.
- **Honest scope (§11.4.6, review 2026-11-03 F5).** The gate drives a fixed probe set. It does **not** prove
  that the agent platform actually loads the definitions — measured behaviour is about two minutes in a
  headless session and **unverified** in interactive sessions. Nor does it control row text beyond the type
  name. The gate's own header states both limits; do not read a PASS as "labels are live in every session".

## Internal behaviour
Each assertion increments a `fail` counter; the gate's fixtures live under a single `mktemp -d` workdir with
sub-directories per group (`$W/hm` for the hand-made collision, `$R7` for the `sha256sum`-absent probe, `$UC`
for the user-level config-dir refusal). Stub `getent` / `realpath` / `readlink` shims are injected on `PATH`
to exercise the fallback branches. The final banner prints `PASS` when `fail = 0` and quotes the resolved
`--model-names` shape. No `/proc` access and no root requirement: those cases SKIP-with-reason.

## Related scripts
- `scripts/multitrack/gen_agent_label_defs.sh` — the generator under test.
- `scripts/multitrack/install_agent_label_defs.sh` — the installer under test.
- `scripts/multitrack/label_hook.sh` (and its frontmatter checker) — the hook under test.
- `scripts/gates/cm_agent_type_label_mutation_test.sh` — the paired §1.1 mutation test. It points the gate
  at a mutated copy via `--gen` / `--hook` and proves the gate can refuse.

## Last verified
2026-12-04 — in-source documentation block, flag set and exit-code contract read from
`scripts/gates/cm_agent_type_label.sh` (454 lines) in this worktree.
