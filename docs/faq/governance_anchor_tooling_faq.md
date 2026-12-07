# Governance Anchor Tooling FAQ — real questions about `scripts/anchors/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:17:37Z |
| Status | active |
Questions maintainers actually ask about `scripts/anchors/`. Reference detail is in
[`../manuals/governance_anchor_tooling_manual.md`](../manuals/governance_anchor_tooling_manual.md);
walkthroughs in
[`../guides/governance_anchor_tooling_guide.md`](../guides/governance_anchor_tooling_guide.md).

---

**`check` exited 1. Did someone tamper with the index?**

Almost certainly not. Exit 1 means the committed outputs do not match a fresh generate **because the
source changed** — you edited `Constitution.md` and did not regenerate. That is ordinary staleness;
run `generate`.

Tampering is exit **4**, and it is a much narrower claim: the source is byte-identical to what
produced the committed index, yet the outputs differ. Only then were the generated files edited by
hand. The comparison uses the `generated_from.source_sha256` recorded in the index, which is why the
two cases can be told apart at all.

---

**How can the same "the index diverges" condition have two exit codes?**

Because the causes are opposite and so are the remedies. `1` says *the artifact is behind its
source* — regenerate. `4` says *the artifact stopped being generated* — find the hand edit and
decide whether to revert it or move the change into the source. Collapsing them would hide the
second case behind the first, and the second case is the one that matters.

A committed index from before `source_sha256` existed has no hash to compare, so it is treated as
"source changed" (`1`, the conservative default). It is never silently assumed unchanged.

---

**`generate` exited 2, 3 or 6 and I have no new index. Is it half-written?**

No. Codes `2`, `3` and `6` are raised while building records, before anything is written. A run
that fails leaves the previous outputs untouched.

That ordering is deliberate: a half-written index would look, to the next `check`, like a hand edit
— turning a parse error into a false tamper alarm.

`1` (in `check`) means the index does not exist at all; run `generate` first.

---

**What produces exit 6 — and why isn't it in the documented 0–5 table?**

An anchor whose id matches no group rule. The original contract's table (`G-001` to `G-005`) has no
row for it — the condition is orthogonal to every clause: it is not a malformed heading (`G-002`), a
duplicate id (`G-003`), a hand-edit divergence (`G-004`) or a missing dependency (`G-005`). Reusing
the dependency code would have collided with a genuine `G-005` in the same run, so the lowest free
integer was taken.

If you hit 6, the anchor needs a group, or the group rules need extending. Editing the anchor's
heading to dodge the classifier is the wrong fix.

---

**`check` says the contract files are missing. Do I need them?**

No, but be aware of what that means. The scripts cite
`specs/003-reorganize-constitution-yaml/contracts/*.md` as their design contract; those files live in
the consumer project that commissioned the tooling and are **not** present in the constitution tree.
The exit codes are read off the code, which is the authority that exists here.

Do not invent the contract. If you need the ruling, the code and the error messages are the record.

---

**The link checker reports thousands of unresolved citations. Is the corpus broken?**

Check what you asked it to check. The checker is deliberately restricted to the **`§11.4.M` family**
— the anchors the index describes. It is not a general `§N.N` link checker.

Widening it to every `§N.N` was tried and produced 3057 false findings against other families
(`§1.1`, `§2.1`, `§9.2`, `§12.6`, `§7.1`). Those have their own headings and their own meaning;
reporting them as unresolved was the instrument being wrong about the corpus, not the corpus being
broken.

If you *are* seeing thousands within the `§11.4` family, the likely cause is a truncated or
mismatched index — run `generate`, then re-check.

---

**A citation to `§11.4.184(I)` resolves, but one to `§11.4.4(b)` also "resolves". Are those the same case?**

No, and the order of resolution is what keeps them distinct.

1. The **full** captured id is tried first, suffix included. `§11.4.184(I)` is a real, separately
   headed sub-anchor, so it resolves directly — it is not treated as its parent.
2. Only if that fails is the suffix stripped, which is the clause-reference case: `§11.4.4(b)` means
   clause (b) of `§11.4.4`.

Stripping first was tried and silently resolved a genuine distinct anchor against the wrong parent.
A silent mis-resolve is exactly the defect this corpus forbids, so the order is load-bearing, not
stylistic.

---

**Why is only the first 50 findings shown? Some are missing.**

They are not, in current versions. An earlier version capped the printout at 50 and silently hid
240 of 288 real findings, and carried no line number so a finding could not be located. Both are
fixed: every unresolved citation is printed as `UNRESOLVED: §<id> in <path>:<line>`, followed by a
total.

If you see a cap, you are running an older copy — invoke the tool from the constitution submodule by
reference rather than a vendored copy.

---

**`--selftest` plants `99999`. Why that number?**

Because no real index can contain it. A checker that reported `§11.4.99999` as resolved would be
proving that it resolves everything — including things that do not exist. It is a fabricated
negative control, and it is the only way to demonstrate the checker distinguishes real from
imaginary rather than merely failing to fail.

---

**The wiring audit exits 0 but the report is full of gaps. Is the exit code lying?**

No — it means the report was written. The gaps are the file's content, not the exit code.

This is deliberate. A sweep that exited non-zero on gaps could not run routinely, because gaps are
the expected state it exists to measure. A sweep that exited 0 *and* said nothing would be worse
than no sweep. Read the report; the exit code only tells you the report exists.

---

**The wiring audit is slow on my checkout. Why?**

Because the consumer tree is large. The naive design issues one full recursive grep **per anchor** —
283+ times. On a full AOSP-size checkout a single such pass was measured taking several minutes and
not completing in a reasonable budget; hundreds of sequential passes is not tractable, and the cost
is genuinely I/O-bound, not a slow grep engine.

The tool therefore builds **one** alternation regex covering every gate name and scans once, with an
explicit exclusion of top-level directories that could never contain a gate (vendor and build
source, build output, ephemeral artifacts). If it is still slow, check that your tree does not put
gate-like files inside a directory the exclusion does not cover.

---

**How do I know the wiring audit's zero is real?**

Run `--selftest`. It uses two **real, already-measured** findings as controls rather than fabricated
ones: positive `§11.4.230` (must be found) and negative `§11.4.108` cross-referenced by `ATM-1036`
in `GEMINI.md`, which is excluded from mirror scanning. If the positive is not found, the scan
cannot see and its silence means nothing.

---

**`check_deps.sh` exits 4 but the generator exits 5 for the same missing PyYAML. Which is right?**

Both are as shipped, and they genuinely disagree — `check_deps.sh` uses 4, the generator uses 5 (the
contract's `G-005`). This is a real divergence in the tools, not a documentation gap, and it is
stated rather than smoothed over.

A caller that must handle both should treat "non-zero with a PyYAML message" as the condition, not
either code alone. If you are scripting against it, prefer `python3 -c 'import yaml'` as the probe
and let the tools' codes be informational.

---

**Can I edit `groups/` or `constitution_index.yaml` directly? It would be quicker.**

Do not. Both are generated output; a hand edit is precisely what exit 4 exists to detect. Make the
change in `Constitution.md` and regenerate — that is shorter than the conversation you will have
with the next person whose `check` fails with a tamper signal they did not cause.

If a generated artifact genuinely needs different content, the generator or the group rules need
changing, and that is a code change with its own tests.

---

**I renumbered an anchor. Everything resolves again, but is that allowed?**

Renumbering is where this corpus's discipline is strictest: ids are monotonic, never reused, and a
retired number is not available again (§11.4.54). If you renumbered because two anchors collided,
the generator would have caught it as exit 3 with both line numbers — resolve it by giving the new
anchor the next free id, not by shifting an existing one.

A renumber also breaks every citation that used the old id, which the link checker will show you.
That is the instrument working: the cost of the renumber is visible before it is committed.
