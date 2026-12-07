# Validation FAQ — questions real users ask about the verification harness

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:51:21Z |
| Status | active |
Questions users actually ask about `scripts/validation/`. Reference detail is in
[`../manuals/validation_harness_manual.md`](../manuals/validation_harness_manual.md); walkthroughs in
[`../guides/validation_guide.md`](../guides/validation_guide.md).

---

**It exited 1 and the framework checks never ran. Is the harness broken?**

No — that is the required-submodule gate doing its job. `run_verification.sh` checks the `REQUIRED_SUBMODULES` array
first and exits immediately if any entry is missing a directory, so the later sections are absent rather than failed.
Initialise the missing submodule and re-run; do not delete the entry from the array, which would weaken the gate.

---

**Why is a check "✗ FAIL (exit code: N)" when the submodule directory exists?**

Because each framework check is a presence contract on a specific artefact, not just the directory — for example
`README.md`, or `Cargo.toml` for the Rust tool and `package.json` for the Node tools. A directory that exists but lacks
its contract artefact fails. The message names the file the check looked for.

---

**The `SKIPPED` list is always empty. Is skipping broken?**

Nothing currently adds to `SKIPPED`; a check is either run or does not exist. That is deliberate: a skipped check
reported as anything other than absent would be a way for coverage to look better than it is. Absence is visible as a
missing line, never as a green one.

---

**`meta_test_verification.sh` exited 0. Does that mean the verification harness is correct?**

It means both mutations behaved as required: the real gate failed on a root lacking the `verification` submodule, and a
weakened copy passed on that same root, so the failure came from that check and nothing else. That proves the harness
*can* fail, not that it fails for every possible defect — it is a mutation pair, not a proof of completeness.

---

**Why does the meta-test have three steps instead of two?**

The two mutations alone are consistent with "the gate fails on every tree". The third step — the real gate on the real
tree, read-only — must PASS, and that control is what excludes the always-red reading. A run without the control
reported is not evidence.

---

**Why does the meta-test use a scratch root instead of just mutating the tree?**

Because the checked tree must never be changed (CON-158). Each mutation runs on a `mktemp -d` root under `$TMPDIR`
holding a copy of `run_verification.sh` and one symlink per real submodule, so a stop at any moment — TERM, KILL — cannot
leave a renamed submodule or an edited tracked gate behind.

---

**There is a leftover directory in `$TMPDIR` after a run.**

`SIGKILL` cannot run an `EXIT` trap, so a hard kill leaves the scratch root behind. Remove it with `rm -rf` on that path.
Do not run a link-following tool (`find -L`, `cp -rL`, `chmod -R` with `-L`) inside it: it holds symlinks to the real
submodules and following them reaches the checked tree. The checked tree itself was never changed.

---

**Does a green harness mean my feature works?**

No. The harness proves the repository's V&V **tooling is present and loadable**. Whether a feature works is decided by
the gates, runtime evidence on a clean target, and manual QA. A green harness with a missing behavioural check is still
a green harness.

---

**The PROVISIONAL-DONE checker flags an item that clearly has a verification line. Why?**

The line must parse against a **closed grammar**, not merely exist. A line naming a job whose shape the grammar cannot
read is a finding even when a human can read it. The report names the specific part the grammar rejected; fix the line
in the item rather than relaxing the grammar.

---

**Why pass `-I` to the Python checker?**

`-I` runs Python in isolated mode so the checker's result cannot be influenced by the environment it was launched from.
A verification verdict that changes with the caller's environment is not deterministic, and §11.4.50 requires identical
results across repeated runs.

---

**Can I just point the checker at a different DB to get a clean result?**

You can point it at another DB (`docs/workable_items.db` is only the default, overridable by positional argument), but
choosing a narrower corpus to make a finding disappear is narrowing the measurement to reach the gate — the same defect
as editing the required-submodule list. The honest use of the override is investigating a specific tracker, not
excluding the one that fails.
