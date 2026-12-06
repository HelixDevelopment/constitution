# Independent review: `scripts/update.sh` (2026-12-04)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:19:30Z |
| Status | active |

## Table of contents

- [Findings](#findings)
- [What I verified and how](#what-i-verified-and-how)
- [UNCONFIRMED](#unconfirmed)

VERDICT: GO

Scope reviewed: `scripts/update.sh` (1842 lines) — the rebase-based, recursive constitution/submodule updater. Read in full (header + 9 slices). Strictly read-only; all git-behaviour claims verified against throwaway `mktemp -d` fixtures under `/tmp`, never against this repository. git version 2.53.0.

## Findings

| id | severity | finding_layer | file:line | finding | reproduction |
|----|----------|---------------|-----------|---------|--------------|
| F1 | minor | source-defect | scripts/update.sh:1210 | `ap_drop` is a check-then-drop TOCTOU: `rev-parse --verify refs/stash` and `stash drop` are two separate git processes. A concurrent `git stash` (the user, or a second update.sh on a different root that shares this submodule — the flock is per-root only) that pushes an entry between them makes `stash drop` remove *that* entry, and `ap_drop` still returns 0 as if ours was dropped (ours silently stays in the list). The source documents this as "G2, not closed"; it is a real cross-process stash-entry loss, recoverable only via `git fsck --unreachable` until `git gc`. | In a scratch repo: `s=$(git stash create)`, then from a second shell `git stash push -m other` in the same milliseconds, then `git stash drop` — the other entry vanishes; compare with the two-step shape at :1210. |
| F2 | nit | source-defect | scripts/update.sh:345,358,920 | The `rm -rf -- "${t:?}"` guards sit inside `case "$t" in "${TMPDIR:-/tmp}"/update-sh-*.*)` patterns. A TMPDIR whose *resolved* name contains a glob metacharacter (`*`, `?`, `[`) breaks the prefix match, so a run/worktree dir is never reaped (leak). `${t:?}` + the literal-prefix shape mean it can never delete the wrong directory — this is a cleanup miss, not a wrongful delete. | `mkdir '/tmp/upd[1]'; TMPDIR='/tmp/upd[1]' bash update.sh --dry-run --root <scratch>` then observe `update-sh-run.*`/`update-sh-wt.*` survive after exit. |
| F3 | nit | source-defect | scripts/update.sh:1040,1078 | `expect=$(g "$d" merge-tree --write-tree "$TARGET" "$pre")` falls back to `expect=""` on *any* non-zero exit, and the later refusal at :1078 says "would drop manual changes made inside a local merge commit". If `merge-tree` failed for a non-conflict reason (e.g. unreadable object) while `rebase --rebase-merges` succeeded, the message attributes the wrong cause. Conservative (the update is refused, no data loss) — a wording-honesty nit, not a correctness defect. | Corrupt/missing object in a repo holding a local merge commit; or instrument `merge-tree` to exit 2. |

## What I verified and how

- **Fail-closed read of an unreadable `.gitmodules` (the round-3 fix) holds.** Fixture: `chmod 000 .gitmodules` → `git config -f .gitmodules --get-regexp '^submodule\..*\.path$'` exits 1 *and* prints `warning: unable to access '.gitmodules'` to stderr; a valid-but-empty `.gitmodules` exits 1 with empty stderr. `gitcfg_v` keys the distinction on stderr emptiness, so the unreadable case returns 2 → FAILED, never "no submodules". Correct on git 2.53.0.
- **Assume-unchanged detection tag is correct.** `git ls-files -v` reports lowercase `h` for an assume-unchanged file; `hidden_edits` keys on `[a-z]` and compares via `hash-object` (clean filters) rather than `status`/`diff`/`stash`, which honour the bit. The `read-tree --reset -u` destruction the earlier round fixed is re-checked both before the publish step and again inside `ap_publish` before the reset — the `@final-check`/`@write` split and the in-step `hidden_edits` re-check close that path.
- **`XGUARD` does not leak.** Verified in bash: `VAR=val func` restores the variable after the function returns (temporary environment), so `XGUARD=1 XKEEP9=1 apply_result …` cannot poison later `xrun` calls with a stale "refuse the write" flag.
- **Exit-code honesty** matches the header: FAILED → 1, CONFLICT → 3, interrupt → 130, lock → 4, otherwise 0 (SKIPPED does not fail, per the documented contract); `tally()` runs before the hook decision, so the hook is suppressed on conflict.
- **No unguarded destructive call.** Every `rm -rf`/`rm -f` of a variable path is bounded by `${var:?}` plus a case-pattern/literal prefix; `kill_group` enforces pid>1 and pgid==pid (§11.4.263).

## UNCONFIRMED

- Cross-root interference: `rt_reap_stale` (main, after the per-root lock) reaps `update-sh-run.<pid>.*` dirs by dead pid. A run on root A could reap the private dir of a `kill -9`-ed run on root B while B's publish child (own process group, holds B's lock fd) is still alive; the child's `ap_publish` completes the repo update correctly but its result-file write then fails. Impact bounded (B's parent is already dead, its snapshot survives), but I did not reproduce the full timing window under the loaded host.
- The `kill -9` state table in the header (cases a–d) is asserted, not re-driven here.
- `git config -f .gitmodules` unreadable-file behaviour was confirmed only on git 2.53.0; `gitcfg_v` keys on stderr emptiness, so it is robust across versions *provided* any git emits stderr text on the failure (the `warning:` vs `fatal:` classification does not matter to the check).

SUBSTRATE: deepseek/deepseek-v4-pro (not Opus; recorded per D28)
