# gen_agent_label_defs.sh — agent-type label definition generator

| Field | Value |
| --- | --- |
| Revision | 11 |
| Created | 2026-10-15 |
| Last modified | 2026-12-04T14:04:06Z |
| Status | active |

## Table of contents

- [Why](#why)
- [The model segment in the type name (Rev 3, CON-618)](#the-model-segment-in-the-type-name-rev-3-con-618)
- [Usage](#usage)
- [Generated file form](#generated-file-form)
- [Safety](#safety)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Tests / gates](#tests-gates)

**Authority:** constitution submodule §11.4.182 (work-stream label, agent-type extension) · §11.4.231(F) (effort tiering) · §11.4.209 / §11.4.211 (reviewer / merge-conflict pins) · §11.4.18 (script docs)
**Classification:** universal (§11.4.17)

## Why

The Claude Code agents list renders `<subagent_type>  <live progress>`. The only
caller-controlled text in that row is the **type name**, so the §11.4.182 label
is baked into it: `T<N>-<sanitised-branch>-<model>-<effort>` (for example
`T1-main-sonnet-medium`). A custom agent definition also **sets** its
`model:` and `effort:` frontmatter. It does not enforce them: an Agent call's
own `model` and `effort` parameters override the frontmatter (Rev 2, review
finding F2; observed in Claude Code 2.1.317, the `model` override is documented,
the `effort` override is UNCONFIRMED and treated as one). A label type runs at
its named model and effort only when the call leaves those parameters unset or
equal to the type name; `guard-track-branch-label.sh` warns (blocks under
`AGENT_TYPE_LABEL_ENFORCE=1`) when they differ. `T<N>-<branch>-opus-xhigh` is
the §11.4.209 reviewer / §11.4.211 merge-conflict-resolution substrate when
dispatched that way.

Track numbers are decimal: `--track 007` writes `T7-...` files (Rev 2, F9), and
more than 9 digits is a usage error.

## The model segment in the type name (Rev 3, CON-618)

The canon shape `T<N>-<sanitised-branch>-<model>-<effort>` carries the model
**twice**: in the frontmatter (`model:`) and in the type name. The second copy is
what a long type name costs on every line of the agents list, so the generator
gained ONE switch that decides whether the **type NAME** carries it:

| `AGENT_LABEL_MODEL_NAMES` | type name of a non-opus type | type name of an opus type |
| --- | --- | --- |
| `false` — **THE DEFAULT** (`config/agent_label.conf`) | `T1-main-sonnet-medium.md` | `T1-main-opus-xhigh.md` |
| `true` | `T1-main-medium.md` | `T1-main-opus-xhigh.md` |

`opus` **keeps** its model segment in both modes, because
`T<N>-<branch>-opus-xhigh` is the §11.4.209 reviewer / §11.4.211
merge-conflict substrate and must stay recognisable in the agents list.

Unchanged in both modes: the `model:` / `effort:` frontmatter, the file body, and
the description label `(T<N>/<branch> - <alias> - <model> - <effort>)` — the
label is the §11.4.182 extension (8) **text**; the type name is only its handle.
So a model-less type still records which model it sets, and
`agent_label_frontmatter_check.py` reads it from the frontmatter.

- The default output is **byte-identical** to the pre-switch generator
  (test cases G40a–G40c pin the exact ten names and compare the explicit
  `false` tree to the unset-default tree).
- An unrecognised value (`AGENT_LABEL_MODEL_NAMES=yes`) is **refused** with exit 2
  and writes nothing (G44a/G44b): a bad switch is never a silently ignored one.
- `true` is deterministic and idempotent (G41–G43), and its output passes the
  independent strict parser (G42).

**Do not flip the default on your own.** Canon §11.4.182 extension (8) states the
type name as `T<N>-<sanitised-branch>-<model>-<effort>`; the model-less shape is
lawful only after that sentence is amended (§11.4.26 workflow, an operator
decision). The exact sentence, the one-line flip and the tests that already
cover the flipped behaviour are in
[`docs/proposals/1814-182-model-name-optional.md`](../proposals/1814-182-model-name-optional.md).
Four consumers understand BOTH shapes today: the generator, this checker, the
`agent-type` arm of `scripts/hooks/guard-track-branch-label.sh` (the model of a
model-less type is read back from its definition, so the override check never
goes silent) and the prune step of `install_agent_label_defs.sh`.

## Usage

```bash
bash constitution/scripts/multitrack/gen_agent_label_defs.sh \
  --track 1 --branch main --out-dir .claude/agents          # 2 models x 5 efforts = 10 files
bash ... --track 2 --branch feature/x --out-dir .claude/agents --models opus --efforts xhigh
bash ... --track 1 --branch main --out-dir .claude/agents --check     # drift report, writes nothing
bash ... --track 1 --branch main --out-dir .claude/agents --dry-run   # plan, writes nothing
bash ... --classify some.md          # absent | handmade | edited | genuine
```

| Flag | Meaning |
| --- | --- |
| `--track N` | decimal track number (required) |
| `--branch NAME` | git branch; sanitised for the name: lowercase, `/` -> `-`, only `[a-z0-9-]` |
| `--out-dir DIR` | target directory (created on write) |
| `--models` / `--efforts` | comma lists, closed sets `{sonnet,opus}` / `{low,medium,high,xhigh,max}` |
| `--colors-file F` | track -> colour data (default `agent_label_colors.tsv`: T1 blue, T2 green, T3 orange, T4 purple, T5 cyan, `*` yellow) |

Environment: `AGENT_LABEL_MODEL_NAMES=false|true` (the model segment in the type
name; see above). Any other value is a usage error (exit 2).

Exit codes: `0` ok - `1` drift (`--check`) - `2` usage - `3` a target is a
**hand-made** file (no generated marker): refused, nothing written - `4` a target
is a generated file that was **hand-edited** (hash mismatch): refused, nothing
written - `5` internal error.

## Generated file form

```
---
name: T1-main-sonnet-medium
description: "(T1/main - <alias> - sonnet - medium) T1/main worker on Sonnet at medium effort. ..."
model: sonnet
effort: medium
color: blue
---
<!-- generated-by: gen_agent_label_defs.sh v1 (...); content-sha256: <hex>; regenerate with the generator, do not edit -->
<short project-agnostic worker preamble>
```

The marker follows the closing `---`, so it cannot affect frontmatter parsing.
`content-sha256` covers the frontmatter block plus the body. Output has no
timestamps; reruns are byte-identical. `<alias>` in the description is a literal
placeholder - the live alias stays in the Agent `description` the dispatcher
writes (the alias is not part of the type name).

## Safety

- A target without the marker (hand-made) is **never** overwritten (exit 3); a
  generated file whose hash no longer matches (hand-edited) is not overwritten
  either (exit 4). The check is all-or-nothing: nothing is written if any target
  is refused. Writes are atomic (temp + rename) and stay inside `--out-dir`. A relative `--out-dir` is used as `./<dir>`, so a name such as `-`, `--` or `-x` is a directory, never an option or `$OLDPWD`, and `CDPATH` is ignored (review round 6; test G30). `--classify` and `--colors-file` read a relative name as `./<name>`, so `-y.md` is a file, never an option (review round 7, R7-4; test G31). A failing sha256 tool stops the run with exit 5 and writes nothing (G32). The script's own directory is resolved byte-exactly; a path holding a newline is refused with exit 5 (G33).
- `--check` reports missing, stale, hand-edited and *extra* generated files for
  the same `T<N>-<branch>-` prefix; hand-made files are never "extra".
- The strict, generator-independent validator is
  `agent_label_frontmatter_check.py` (name regex, file name == name, closed
  model/effort/colour sets, label text in the description consistent with the
  name, no duplicate/unknown keys, PyYAML cross-parse when available).

## Honest boundary (§11.4.6)

Agent definitions are loaded by the agent platform. In one headless session a
file created mid-session became dispatchable after about 2 minutes; whether an
interactive session hot-loads is UNVERIFIED, so assume the next session start.
The row text beyond the type name (live progress, elapsed time, tokens) is not
controllable. Whether `xhigh`/`max` are honoured for every model is a platform
property and is UNVERIFIED here.

## Tests / gates

`test_gen_agent_label_defs.sh` (89 cases before CON-618, 105 after: G40–G46 cover
the switch, its refusal, its determinism, its byte-identity to the pre-switch
default and the paired §1.1 mutation that flips the default in a copy and proves
the default case then FAILS), gate `CM-AGENT-TYPE-LABEL`
(`scripts/gates/cm_agent_type_label.sh`, run in both `--model-names` shapes) with
its paired §1.1 mutation test.

**Last verified:** 2026-12-03.
