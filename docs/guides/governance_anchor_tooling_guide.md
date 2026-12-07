# Governance Anchor Tooling Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Audience | A maintainer of the constitution corpus, working on it for the first time. |
| Reference | [`../manuals/governance_anchor_tooling_manual.md`](../manuals/governance_anchor_tooling_manual.md) — arguments, exit codes, guarantees. |

## Table of contents

- [Task: regenerate the index after editing `Constitution.md`](#task-regenerate-the-index-after-editing-constitutionmd)
- [Task: tell staleness apart from tampering](#task-tell-staleness-apart-from-tampering)
- [Task: check that citations still resolve](#task-check-that-citations-still-resolve)
- [Task: find anchors no consumer implements](#task-find-anchors-no-consumer-implements)
- [Task: verify the instrumentation before believing a zero](#task-verify-the-instrumentation-before-believing-a-zero)
- [Task: diagnose "the index has anchors the constitution does not"](#task-diagnose-the-index-has-anchors-the-constitution-does-not)
- [Task: add a new anchor without breaking anything](#task-add-a-new-anchor-without-breaking-anything)


Prerequisite for every task: PyYAML importable.

```bash
python3 scripts/anchors/check_deps.sh
```

It prints `PyYAML OK: <version>` and exits 0, or explains the install and exits 4. Every task below
assumes it passed — the tools cannot parse the index without it.

Each task ends with **how to know it worked**.

---

## Task: regenerate the index after editing `Constitution.md`

You edited `Constitution.md` — added an anchor, changed a heading, retitled a block. The index and
the per-group files are generated from it, so they are now stale.

1. Generate:
   ```bash
   python3 scripts/anchors/constitution_generate.py generate \
       --source Constitution.md \
       --groups-dir groups \
       --index-out constitution_index.yaml
   echo "exit=$?"
   ```
2. Read the exit code before reading anything else:

   | Exit | What it means | Next |
   |---|---|---|
   | `0` | generated cleanly | go to step 3 |
   | `2` | a heading could not be attributed — the message names it | fix the heading, regenerate |
   | `3` | a duplicate anchor id — the message names both line numbers | one of the two is the mistake; §11.4.54 forbids reusing an id |
   | `5` | PyYAML is missing | install it |
   | `6` | an anchor matched no group rule | the anchor needs a group, or the rule needs extending |
   | `4` | (check mode only) the outputs were hand-edited | see the next task |

3. Prove the committed outputs now match a fresh generate:
   ```bash
   python3 scripts/anchors/constitution_generate.py check \
       --source Constitution.md --groups-dir groups --index-out constitution_index.yaml
   echo "exit=$?"
   ```

**It worked when** `generate` exited 0 and `check` exits 0.

If `generate` fails with 2, 3 or 6, **no output is written** — that is a guarantee, not luck. A
failed generate cannot leave a half-written index behind for a later `check` to misread as a hand
edit.

---

## Task: tell staleness apart from tampering

Both look the same at a glance: `check` exited non-zero and the index does not match.

1. Run `check` (above) and read the exit code.
2. Decide by the code:

   - **exit 1** — *you changed the source and did not regenerate*. The index is stale. Run
     `generate`. Nothing is wrong with anyone's intent.
   - **exit 4** — *the source is byte-identical to what produced the committed index, yet the
     outputs differ*. Somebody edited the generated artifact by hand.

3. For exit 4, find out what changed and why before "fixing" it:
   ```bash
   git diff -- constitution_index.yaml groups/
   ```
   A hand edit to a generated artifact is either a mistake to revert, or a change that belongs in
   `Constitution.md` — in which case make it there and regenerate.

**It worked when** `check` exits 0 and `git diff` shows either no change or a regenerated diff whose
content traces back to a real source edit.

The distinction is not cosmetic. Exit 1 is routine; exit 4 means a generated file stopped being
generated. Treating 4 as 1 hides the second case permanently.

---

## Task: check that citations still resolve

After adding, removing or renumbering anchors, citations elsewhere may now point at nothing.

1. Run the checker against the documents that cite anchors:
   ```bash
   python3 scripts/anchors/constitution_link_check.py \
       --index constitution_index.yaml \
       --corpus CLAUDE.md AGENTS.md QWEN.md GEMINI.md docs/
   echo "exit=$?"
   ```
   `--corpus` accepts files and directories; a directory is expanded recursively to its `*.md`.

2. Read the findings. Each is one line:
   ```
   UNRESOLVED: §11.4.999 in docs/manuals/example.md:42
   1 unresolved citation(s)
   ```
   The path and line number are what you act on.

**It worked when** it prints `all citations resolved` and exits 0.

Remember its scope: it checks the **`§11.4.M` family only**, because that is the family the index
describes. A `§1.1` or `§12.6` citation is not checked and its absence from the output means
nothing about it.

---

## Task: find anchors no consumer implements

An anchor whose propagation gate appears nowhere in the consumer tree is an obligation nobody
carries.

1. Run the audit:
   ```bash
   python3 scripts/anchors/constitution_wiring_audit.py \
       --index constitution_index.yaml \
       --consumer-root . \
       --report docs/findings/wiring-gap.md
   echo "exit=$?"
   ```
2. **Read the report.** The exit code is 0 whenever the report was written — the gaps are the file's
   content, not the exit code.

The report has two sections:

- anchors whose propagation gate was **found**, with the path of the first hit as evidence
- anchors **expected but absent**, with the gate name and the expectation

**It worked when** the report exists, has both sections, and every "absent" row is either a real
missing implementation you can name, or a gate you can explain.

Do not read "exit 0" as "no gaps". A sweep that exited non-zero on gaps could not run routinely; a
sweep that exited 0 silently would be worse than no sweep.

---

## Task: verify the instrumentation before believing a zero

Any of these tools can return a clean-looking result from an instrument that cannot see. Check the
instrument first, whenever a zero matters.

1. Link checker — negative control:
   ```bash
   python3 scripts/anchors/constitution_link_check.py \
       --index constitution_index.yaml --corpus CLAUDE.md --selftest
   echo "exit=$?"
   ```
   It plants `99999`, an id guaranteed absent from any real index. Exit 2 means the checker could
   not distinguish fabricated from real — its "all resolved" cannot be trusted.

2. Wiring audit — both controls, against real measured findings:
   ```bash
   python3 scripts/anchors/constitution_wiring_audit.py \
       --index constitution_index.yaml --consumer-root . \
       --report /tmp/wiring-selftest.md --selftest
   echo "exit=$?"
   ```
   Positive control is `§11.4.230` (must be found); negative control is `§11.4.108`
   cross-referenced by `ATM-1036` (must not be resolved the way the fabricated case would).

**It worked when** both selftests exit 0. Only then does a zero from the corresponding tool mean
something.

---

## Task: diagnose "the index has anchors the constitution does not"

This is the symptom of a stale or hand-edited index, not of a parser bug — but check the order.

1. `check` first, and read the exit code (`1` = stale, `4` = hand-edited).
2. If exit 1, run `generate` and diff. The diff tells you what changed.
3. If exit 4, `git log -p constitution_index.yaml` to find the hand edit and decide: revert it, or
   make the same change in `Constitution.md` and regenerate.

**It worked when** `check` exits 0 and `groups/` plus the index contain exactly what a fresh
generate produces.

If a *fresh* generate itself produces an anchor you did not expect, the cause is upstream: a heading
in `Constitution.md` is being parsed as an anchor. The parser accepts three opener forms plus the
two sub-anchor suffixes; check your heading against those before assuming the parser is wrong.

---

## Task: add a new anchor without breaking anything

1. Add the anchor block to `Constitution.md`, in id order, using one of the recognised opener forms.
2. Pick an id that has **never** been used. A retired number is not reusable (§11.4.54).
3. If the anchor needs a propagation gate, make sure the gate name is one the group rules and the
   wiring audit will see.
4. Regenerate (first task), then re-run the link check and the wiring audit.
5. Update the badge inputs — `Anchors`, `Groups` and `Progressive` are computed from the index and
   the catalog, so the README row changes:
   ```bash
   bash scripts/badges/compute_badges.sh --check
   ```

**It worked when** `generate` and `check` exit 0, the link check resolves, the wiring report shows
the new anchor in the right section, and `compute_badges.sh --check` exits 0.

A new anchor that leaves the badge row stale is a rebuild that is not finished: the README claims a
count the index no longer supports.
