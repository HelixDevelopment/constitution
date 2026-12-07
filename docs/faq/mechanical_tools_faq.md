# Mechanical Tools FAQ — real questions about `scripts/mechanical/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:17:37Z |
| Status | active |
Questions users actually ask about `scripts/mechanical/`. Reference detail is in
[`../manuals/mechanical_tools_manual.md`](../manuals/mechanical_tools_manual.md); the per-tool
task guide is [`../scripts/mechanical_tools.md`](../scripts/mechanical_tools.md).

---

**A tool exited 2. Is that a failure?**

Not of the thing you measured — it means the tool **could not run**: bad arguments, a missing
target, a missing dependency, output it could not parse, or an instrument that failed its own
control needle.

That distinction is the entire reason `2` is not `1`. Exit 1 says "I looked and found something".
Exit 2 says "I could not look". Treating them as the same code is how a broken instrument becomes a
clean bill of health: the caller sees non-zero, shrugs, and the zero that was never measured gets
quoted as a zero that was.

---

**`await_condition.sh` exited 3. Why not 0 or 1?**

Because a timeout is neither. `0` means the condition held. `1` would mean a substantive finding,
and there is none — nothing was found wrong. `3` means the ceiling expired with the condition still
false.

A wait that exits 0 both when the condition held and when time ran out silently turns "the build
never finished" into "the build finished", at exactly the moment a human stops watching. So the two
outcomes have different codes and different printed words.

---

**My condition became true just as the timeout fired. Which outcome do I get?**

Satisfied. The condition is re-evaluated one final time after the ceiling, before TIMEOUT is
declared. A wait that reports a timeout for a condition that is now true would send you hunting a
problem that no longer exists.

---

**`census_query.sh` refuses to print a count but the tree looks fine. Why?**

The count is only printed after both needles pass: a `--positive` needle it MUST find and a
`--negative` needle it MUST NOT. If the positive is missing, the instrument cannot see — so its zero
is not a zero. If the negative is found, the pattern is over-matching — so its count is not that
count.

No count is printed in either case, deliberately. A number printed next to a failed control would be
quoted without the control.

---

**Why do only `census_query.sh` and not the other tools demand a negative needle?**

Because the others were built to prove they can see, not to prove they are not over-matching. That
gap is exactly why the general census exists: the residue scanner and the anchor census each carry a
positive control only, so a pattern matching things it should not has no mechanical guard there.

The negative needle is the half that catches "your pattern also matches the thing you were trying to
exclude". When you need both halves, use `census_query.sh`.

---

**`anchor_census.sh` reports "all sets identical" but I can see an anchor missing from one file.**

Suspect the opener pattern before the corpus. The census counts **block-openers**, not mentions, and
matches three shapes by default: `^### §11.4.N`, `^**§11.4.N` and `^- §11.4.N`. A carrier that opens
blocks with some fourth shape is invisible to it.

That failure mode is a false green, which is why zero anchors in **any** carrier is exit 2 rather
than a pass — and why `--control-needle ID` exists: pick an anchor you are certain is in every
carrier and require it to be found. If the needle is missing, the pattern has drifted away from the
corpus and the result means nothing.

---

**`residue_scan.sh` flags my manual. I am documenting the markers, not planting them.**

Then the file belongs in the allowlist. A file can legitimately hold a marker for exactly two
reasons: it defines the marker (a rule, a manual, the scanner itself) or it plants one on purpose (a
mutation test's fixtures). Both are project facts, so they are supplied as data via `--allow GLOB` /
`--allow-from FILE` rather than hardcoded.

Do not widen the allowlist carelessly: patterns that match nothing are reported **stale**, and
`--strict-allow` turns a stale pattern into a finding. That audit exists so an allowlist cannot
quietly grow into a disabled scanner.

---

**It printed `examined=0` and no residue. That is good, right?**

No. `examined=0` means every file was excluded — the scan looked at nothing. The tool refuses to
report `residue=0` in that state, because a scan that examined no files has not established
anything. Fix the exclusion set (usually an over-broad `--allow` or `--include`).

---

**`mutation_harness.sh --env-knob` modified my real tree. Why?**

Because that is what `--env-knob` does, and it is documented as such. The knob's premise is that the
suite stays where it lives and is *pointed* elsewhere, so the suite process runs inside `--tree`. A
suite that writes an artifact beside itself — a regenerated proof file, a fixture, a cache — writes
into the **original** tree, not the scratch copy.

This was measured: an env-knob run rewrote a tracked proof file in a repository under independent
review. The harness now warns before the run, detects it afterwards, refuses to report a result, and
names the changed paths so you can restore them.

Prefer the default scratch-copy mode. Use `--env-knob` only when the suite genuinely cannot run from
a copy, and expect to restore afterwards.

---

**The harness exits 2 saying my mutation text was not found. Why refuse instead of reporting?**

Because a mutation that did not apply produces a meaningless result. If `--from` never matched, the
suite ran against an unmutated tree — the counts describe nothing, and reporting them as though the
mutation had been applied would be a fabricated finding in the direction of "the gate caught (or
missed) something".

Absent `--from`, unparseable suite output, a suite timeout, and a source tree that changed after the
run are all refusals for the same reason: the instrument failed, so it has no result to give.

---

**Does `mutation_harness.sh` prove my gate is genuine?**

No. It reports what happened when a named edit met a named suite. Whether the mutation is a *good*
mutation, whether the gate is genuine, and whether coverage is adequate are not questions it
answers, and it must never be cited as a verdict.

A green run means "this edit did not change the suite's outcome" — which is either a weak mutation,
a blind gate, or a genuinely unrelated edit. Reading which one is the reviewer's job.

---

**`suite_fanout.sh` exits 1 with "no deltas" printed somewhere. Which is it?**

Read the exit code, not the words. With a baseline, exit 1 means a row moved (or a baselined suite
was not run). Without a baseline, exit 1 means at least one suite reported failures. `no deltas` is
printed only when nothing moved.

A suite that could not be parsed or timed out is exit 2 — an instrument failure, never counted as a
pass. That rule is why a suite whose summary format changed shows up as exit 2 rather than as a
mysteriously clean row.

---

**Why does `suite_fanout.sh` write the full table even when I only wanted deltas?**

So the comparison never loses information. The console shows what moved; `--out` keeps everything,
which is what a later comparison needs as a baseline. A tool that printed only deltas would force
you to reconstruct the state from a transcript.

---

**Can I call these tools from another project?**

Yes, by reference — the library is inherited, not copied (§11.4.177 / §11.4.28). Invoke them from
wherever the constitution submodule lives and pass `--tree` explicitly. Copying a tool into a
consumer project is a fork: it will drift, and the copy will be the version that stops receiving
fixes.

---

**One tool's exit code contradicts another's for the same tree. Now what?**

They are answering different questions, and one of them may be measuring the wrong property. A
correctly-needled census of the wrong thing is still the wrong answer — needles prove an instrument
can tell present from absent, not that it measures what you meant. Establish which tool's *pattern*
matches the corpus's real shapes, and prefer the one that can prove it can see.
