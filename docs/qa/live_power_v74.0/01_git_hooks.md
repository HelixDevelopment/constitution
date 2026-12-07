# Step 1 — the post-install git hooks actually run

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:29:58Z |
| Status | active |

## Table of contents

- [What the installer actually installs — measured](#what-the-installer-actually-installs-measured)
- [1a — a plain `git commit` fires NO constitution hook](#1a-a-plain-git-commit-fires-no-constitution-hook)
- [1b — the installed `post-merge` hook is LIVE (control-needled fire test)](#1b-the-installed-post-merge-hook-is-live-control-needled-fire-test)
- [Verdict](#verdict)
- [NOT wired in a consumer (step-1 scope)](#not-wired-in-a-consumer-step-1-scope)

Consumer: `/mnt/DATA1TB/projects/llm_catalog` (constitution at `submodules/constitution`, HEAD `52248269f22d`).
All commands run in the consumer. Raw captures: `raw/01*.log`.

## What the installer actually installs — measured

The constitution installs **exactly two** hooks into a consumer, and the set is decided by
`cl_is_git_hook_name` (a filter to the closed set of githooks(5) event names) over
`scripts/hooks/*`. Measured live in the consumer:

| Location | Live hook | Matches tracked source (sha256) |
| --- | --- | --- |
| parent `.git/hooks/` | `post-merge` | identical — `589ec102…584e18` both sides |
| `.git/modules/submodules/constitution/hooks/` | `post-checkout` | (pending-update consumer) |

`core.hooksPath` is **unset**, so git resolves `.git/hooks` per githooks(5). No `pre-commit`,
`commit-msg`, `prepare-commit-msg`, `post-commit` or `pre-push` is installed — by design, not by
omission: only `post-merge` is a real hook-event name in `scripts/hooks/`.

## 1a — a plain `git commit` fires NO constitution hook

```text
ABSENT:  pre-commit / prepare-commit-msg / commit-msg / post-commit
git commit --only docs/README.md -m "test(probe): …"   ->  [main b124096] 1 file changed
commit exit: 0
```

The commit succeeded with **zero hook output** and **zero hook executions**. This is the honest
consequence of the two-hook install set, not a broken hook: there is no commit-time hook to fire.
A consumer that wants a commit-time gate must wire one itself (`pre-commit-submodule-pin-not-downgraded`
is shipped as a *callable*, deliberately not as a `pre-commit`).

Revert: `git reset --soft HEAD~1` + `git restore --staged --worktree --source=HEAD -- docs/README.md`.
Verified: `git status --porcelain` byte-identical to the pre-test baseline, `docs/README.md`
byte-identical to its backup, HEAD back at `c6f9223`.

## 1b — the installed `post-merge` hook is LIVE (control-needled fire test)

A merge that touches nothing the hook cares about exits silently at its own early-out
(`[ "${#CHANGED[@]}" -gt 0 ] || exit 0`), so silence alone proves nothing (§11.4.201(6)). The
merges therefore ran in a **linked worktree of the consumer** — which shares
`/mnt/DATA1TB/projects/llm_catalog/.git/hooks` — so the real installed hook is exercised without
touching the consumer's branch, index, or history.

Control needle: a commit that **moves the constitution gitlink** forces the hook past its early
exit, and the hook's own stderr is the proof git invoked it:

```text
[post-merge] WARNING: constitution gitlink submodules/constitution moved (2c0b3ad1..538bd365) but it
has no initialized checkout; propagation (§11.4.164) did NOT run. Run: cd -- /tmp/lpv74/wt &&
git submodule update --init -- submodules/constitution && PROJECT_ROOT=… CONSTITUTION_UPDATE_OLD_REF=…
… bash submodules/constitution/scripts/post_update_hook.sh
merge exit: 0
```

That is the hook **firing under real git**, naming the exact remediation command. The
"no initialized checkout" branch is what a linked worktree legitimately is; the *initialized*
propagation body (§11.4.164 hand-off into `post_update_hook.sh`) was **not** exercised in this pass
— the hook itself says so, which is the honest outcome, not a PASS.

Cleanup: `git worktree remove --force`, `git worktree prune`, `git branch -D probe/{a,b,c}`.
Re-verified the consumer's `git status --porcelain` is byte-identical to the baseline; `git worktree
list` shows only the main worktree.

## Verdict

| Check | Result |
| --- | --- |
| Hooks installed and content-identical to source | PASS |
| A commit fires a constitution hook | **NONE EXISTS** (by design — no commit-event hook installed) |
| `post-merge` invocable by git and reaching the constitution | PASS (control-needled, hook output captured) |
| `post-merge` → `post_update_hook.sh` propagation body | SKIP — `no initialized checkout` in the probe worktree (`topology`), hook states it |

## NOT wired in a consumer (step-1 scope)

- **No PreToolUse guards are registered in the consumer at all.** `~/.claude/settings.json`,
  `.claude/settings.json` and `.claude/settings.local.json` are all absent from the project
  (`.claude/` holds `skills/` only). `guard-destructive-paths.py`, `guard-forbidden-commands.sh` and
  `guard-track-branch-label.sh` are shipped in the submodule but **no settings file references any
  of them** — exactly the §11.4.287 "shipped, not registered" state. Until the operator registers
  them, they protect nothing. Evidence: `raw/09_guards_registration.log`.
