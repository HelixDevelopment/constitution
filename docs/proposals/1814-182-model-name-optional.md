# Proposal — make the model segment optional in the agent-type NAME (§11.4.182 extension (8))

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T00:00:00Z |
| Status | active |

## Table of contents

- [Why the default stays OFF](#why-the-default-stays-off)
- [The exact canon sentence that must change to flip the default](#the-exact-canon-sentence-that-must-change-to-flip-the-default)
- [The one-line flip](#the-one-line-flip)
- [What is already covered by tests (so the flip is safe in one commit)](#what-is-already-covered-by-tests-so-the-flip-is-safe-in-one-commit)
- [Consumers and how each handles both shapes](#consumers-and-how-each-handles-both-shapes)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)

**Authority:** §11.4.182 extension (8) · §11.4.231(F) · §11.4.209 / §11.4.211 (opus-xhigh substrate) · §11.4.26 (governance change workflow) · §11.4.17 (classification) · §11.4.6 (honest boundary)
**Status:** the SWITCH is implemented and both shapes are fully supported; the DEFAULT is unchanged. Flipping the default is an OPERATOR decision that needs the canon sentence below amended first.
**Classification:** universal (§11.4.17)

## Why the default stays OFF

Canon §11.4.182 extension (8) fixes the generated type name as

> `T<N>-<sanitised-branch>-<model>-<effort>` (branch lowercased, `/` to `-`, only `[a-z0-9-]`; model in {sonnet,opus}; effort in {low,medium,high,xhigh,max}), GENERATED, never hand-typed, by `scripts/multitrack/gen_agent_label_defs.sh` into `<project>/.claude/agents/`

A model-less type name (`T1-main-medium`) does not match that sentence. Generating
one by default would therefore put every repository that pulls this constitution
into a state its own canon forbids — a rule violation produced by the toolchain
itself. The switch exists so the behaviour is READY, both shapes are exercised by
tests and gates, and the flip costs one line and one canon edit instead of a
re-implementation.

The measured cost of the model segment is real (it is the only caller-controlled
text in the agents-list row, and it duplicates `model:`), but it is a cosmetic
saving; a canon that contradicts its own generator is not.

## The exact canon sentence that must change to flip the default

`Constitution.md` line 11306, §11.4.182 extension (8), the sentence quoted above.
It appears in all three governance files (§11.4.182 is a compact summary in
`CLAUDE.md` / `AGENTS.md`; the full text is `Constitution.md`). Amend the NAME
grammar in that sentence from

    `T<N>-<sanitised-branch>-<model>-<effort>`

to a grammar that admits both shapes, for example

    `T<N>-<sanitised-branch>[-<model>]-<effort>` (the model segment is REQUIRED for
    the opus types and OPTIONAL for the others)

and, in the same commit, state which shape is the default. Nothing else in that
paragraph needs changing: "the alias is NOT in the type name and stays in the
description" is unaffected, and the description label keeps `- <model> - <effort>`
in both shapes.

## The one-line flip

`config/agent_label.conf` — the single DEFAULT owner of the switch:

    AGENT_LABEL_MODEL_NAMES=true

(equivalent, for a constitution-level experiment only:
`AGENT_LABEL_MODEL_NAMES=true bash scripts/multitrack/gen_agent_label_defs.sh ...`)

The generator's built-in fallback (used when the file or the key is missing) is
`false`; the gate cross-checks the declaration against that fallback, so the two
cannot drift. A one-line change of BOTH is still one commit.

## What is already covered by tests (so the flip is safe in one commit)

| Behaviour | Covered by |
| --- | --- |
| the model segment is present in every name (today's shape, byte-identical to the pre-switch generator) | `test_gen_agent_label_defs.sh` G03a/G03b, G40a (exact captured ten names), G40c (explicit `false` tree == unset-default tree) |
| `true` omits it for the non-opus types and KEEPS it for opus | G41a/G41b/G41c |
| frontmatter and the description label are unchanged in the model-less shape | G41d/G41e |
| the strict independent frontmatter checker accepts BOTH shapes | G14, G24, G42 |
| `true` is deterministic and idempotent | G43a/G43b |
| an unrecognised switch value is refused (exit 2) and writes nothing | G44a/G44b |
| the paired §1.1 mutation: flipping the built-in default in a copy makes the default case FAIL | G45a/G45b/G46 |
| the gate runs in both shapes (`--model-names false|true`) | `scripts/gates/cm_agent_type_label.sh` |
| the hook still checks model/effort for a model-less type (model read back from the definition; it never goes silent) | `test_guard_agent_type_label.sh`, gate HOOK section |
| prune keeps stale model-less files eligible | `test_install_agent_label_defs.sh` I13 series, gate INSTALLER section |

## Consumers and how each handles both shapes

| Consumer | Behaviour |
| --- | --- |
| `scripts/multitrack/gen_agent_label_defs.sh` | the switch itself; `opus` always keeps the model segment |
| `scripts/multitrack/agent_label_frontmatter_check.py` | accepts `T<N>-<branch>-<model>-<effort>` and `T<N>-<branch>-<effort>`; still enforces name == file name, closed model/effort/colour sets, the label text and its consistency (model from the name when present, otherwise from the frontmatter) |
| `scripts/hooks/guard-track-branch-label.sh` | a model-less type takes the same track/model/effort consistency path; the model is read from the definition's frontmatter, so an overriding `model` parameter is still flagged (advisory WARN, BLOCK under `AGENT_TYPE_LABEL_ENFORCE=1`) |
| `scripts/multitrack/install_agent_label_defs.sh` | prune matches BOTH shapes, so a stale model-less file is always eligible (a model-less name has no model, so its `--models` filter key is the effort alone) |
| `scripts/gates/cm_agent_type_label.sh` | `--model-names false|true` selects the expected shape (an explicit flag, never an ambient variable); both shapes are legal names, anything else FAILs |

## Honest boundary (§11.4.6)

- The name is a HANDLE for the agents list; the model and effort a type really
  sets live in its frontmatter in both shapes. A model-less name therefore does
  not lose information, but it also does not GAIN enforcement: an Agent call that
  passes its own `model` / `effort` still overrides the definition (unchanged,
  §11.4.231(F)), and only the hook's warning makes that visible.
- A branch whose slug itself ends in `-sonnet` / `-opus` plus an effort word is
  ambiguous (`T1-hotfix-sonnet-low`): the model-bearing parse wins. Both the
  checker and the hook state this and behave the same way; a repository that hits
  it must rename the branch (a sanitisation prerequisite, not a switch defect).
- `T<N>-<branch>-opus-xhigh` is a HARD requirement in both shapes (§11.4.209 /
  §11.4.211 substrate); the tests assert it explicitly (G41c, gate GENERATION).
