# cm_submodule_pin_not_downgraded.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:43:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.288(D) / §11.4.233(G) / §11.4.201** (CON-046, re-minted CON-146 → CON-194 → CON-280): a **staged**
gitlink change must not move a submodule pin **backwards**. A snapshot-style commit (`git add -A` / `commit -a`)
records the HEAD of each submodule **worktree**, not the pin the superproject last recorded; when a pin was advanced
in the index without moving the checkout, such a commit silently moves the gitlink back to an ancestor.

**Forensic FACT (2026-11-05):** commit `724d818` moved containers `5ea870a` → `22b4970`, an ancestor; repaired by
`84084a2`. This gate refuses a staged gitlink change whose new commit is a **strict ancestor** of the pin in the base
commit (`HEAD` by default).

**Status of CON-046 — DEFENSIVE HARDENING ONLY.** The mechanism was reproduced as a **host fixture** (a snapshot
commit over a stale checkout); the tool that produced the real `Auto-commit <ms>` commits is **UNIDENTIFIED**
(`UNCONFIRMED`), so this change does **not** close CON-046 — the item stays OPEN and UNREPRODUCED for the real tool.

## Prerequisites
- `bash`, `git`.
- A git index and a base commit (`HEAD` by default, or `--base <ref>` / `--base HEAD^`).
- Optional waiver file `.submodule_pin_waivers` read **from the index** (TAB-separated, exactly 7 fields:
  `path  old_sha  new_sha  authoriser  expiry  tracked_item  base_sha`).
- Read-only git plumbing; no network.
- A hook wrapper `scripts/hooks/pre-commit-submodule-pin-not-downgraded` exists and is **shipped, not installed**
  (operator consent).

## Usage examples
```bash
# judge the index against HEAD (the pre-commit shape)
bash scripts/gates/cm_submodule_pin_not_downgraded.sh

# judge a specific base (e.g. to re-check an amend against its parent)
bash scripts/gates/cm_submodule_pin_not_downgraded.sh --base HEAD^

# judge a commit that landed by ff-only merge, which no hook ran on
bash scripts/gates/cm_submodule_pin_not_downgraded.sh --base <parent-of-that-commit>
```
The documented flags are `--base <ref>` (and the waiver/hook wiring above). **There is no `--quiet`** —
`unknown argument --quiet` exits `2` (verified).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — no staged gitlink change, a forward bump, a diverged move (`WARN`), a new/deleted gitlink, or a valid waiver. |
| `1` | FAIL — a staged gitlink's new commit is a strict ancestor of the base pin and no valid waiver covers the transition. |
| `2` | BLIND — the base, index or a submodule cannot be read; a commit is missing; ancestry cannot be decided (shallow/incomplete store where neither direction is proven). Never a pass. |

`WARN` is **exit `0`** and visible: a **diverged** move (neither ancestor nor descendant in a complete history) may
drop the old pin's commits and must be reviewed by hand. Reachability from upstream `main` is the owed
`CM-SUBMODULE-POINTER-ON-MAIN` (OWED-GATE-151).

## Edge cases
- **No staged gitlink change** → `PASS (0 staged gitlink change(s) inspected)`. Measured 2026-12-04: exit `0`.
- **Amends are not judged against the parent.** git tells a pre-commit hook nothing about `--amend`, so the hook always
  uses base `HEAD` (the commit being amended). Consequences, recorded honestly in the header: amending a waived
  rollback shows no gitlink change (PASS); an amend can strip or change the waiver row of an already-waived commit
  unchecked; and after a `WARN` (diverged) move an amend to an ancestor of the parent's pin is judged against the WARN
  commit and can land a downgrade unwaived. Run `--base HEAD^` to judge an amend against the parent.
- **Not guarded (measured on git 2.53):** `--no-verify`; plumbing (`commit-tree`, `update-ref`); and commits made
  without pre-commit — `git merge` (auto-commit and `--ff-only`), a **clean** `cherry-pick`/`revert`, and `rebase`
  (clean **and** after a conflict: `rebase --continue` runs no pre-commit). A downgrade made on a vehicle branch can
  therefore still land on `main` by ff-only merge; run this gate with `--base <parent>` on such a commit.
- **Partial commit** (`git commit -- <paths>`) builds a temporary index from HEAD plus `<paths>`, so a waiver file not
  among `<paths>` is not seen.
- **Shallow/incomplete stores** are handled deliberately: forward ancestry is checked **first**, so a bump proven
  forward in a shallow clone passes; submodule git calls run with `-c core.commitGraph=false` because with a
  commit-graph git 2.53 reports an unreadable commit as "not an ancestor" (rc 1) rather than dying (rc 128), which
  would turn an incomplete store into a `WARN` on a true downgrade (round-7 finding R7-1, measured).
- **Waiver scope is one transition.** A row waives one `(path, old pin, new pin)` in one commit whose parent is
  `base_sha`; it is **spent** by any other commit reachable from a ref (branches, tags, remote-tracking, notes, every
  worktree HEAD; `refs/stash` excluded) carrying the same row. A comment row or a row with the wrong field count
  waives nothing.
- **Honest boundary (§11.4.6):** an **accident** guard, not a guard against a producer who wants to bypass it (that
  producer controls the environment and can skip hooks). A `--range A..B` mode for a pre-push/landing seam is a
  follow-up (CON-147 → CON-195 → CON-281), not built.

## Internal behaviour
1. Parses `--base` (default `HEAD`).
2. Reads the index's gitlink shas and the base commit's pins; an unreadable base/index is BLIND (`2`).
3. For each changed gitlink: proves forward ancestry first; if forward, PASS.
4. Otherwise tests whether the new commit is a strict ancestor of the base pin → FAIL (unless a valid waiver covers
   it), or diverged → `WARN` (exit `0`); an undecidable walk → BLIND (`2`) naming the cause and the fix.
5. Prints one line per inspected gitlink and the verdict, e.g. `PASS (0 staged gitlink change(s) inspected)`.

## Paired mutation
`scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It stages an ancestor gitlink (must FAIL), a forward bump (must PASS), a diverged move (must `WARN`,
exit `0`), and a correctly scoped waiver row (must PASS) while an out-of-scope row does not waive — proving the
ancestry test and the waiver's single-transition scope.

## Related scripts
- `scripts/hooks/pre-commit-submodule-pin-not-downgraded` — the pre-commit wrapper (shipped, not installed).
- `.submodule_pin_waivers` — the single-transition waiver file, read from the index.
- `scripts/gates/cm_helix_deps_ref_matches_gitlink.sh` — whether the declared `ref:` equals the pinned gitlink.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — the seam that decides whether this gate is BOUND at all.
- `Constitution.md` §11.4.288, §11.4.233, §11.4.201, §11.4.115 — the anchors.

## Last verified
2026-12-04T19:43:00Z — `bash scripts/gates/cm_submodule_pin_not_downgraded.sh` → exit `0`:

```text
CM-SUBMODULE-PIN-NOT-DOWNGRADED: PASS (0 staged gitlink change(s) inspected)
```

(The run also emitted an unrelated git `advice.graftFileDeprecated` hint on stderr; it does not affect the verdict.)
