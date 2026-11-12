# Git identity guard — keep placeholder identities out of commits

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-11-12 |
| Last modified | 2026-11-12T00:00:00Z |
| Status | active |
| Status summary | How to use `scripts/hooks/guard-git-identity.sh` as a git hook, a Claude Code PreToolUse Bash guard and a history scanner; what it refuses, what it cannot see. |
| Authority | A guard, not a new rule: it enforces correct attribution under §11.4.104 and the commit-hygiene duties of §11.4.113 and §2.1. The canonical text in `Constitution.md` wins. |
| Scope | Universal (§11.4.17). The forbidden list is data the consumer may extend. |
| Issues | none |
| Fixed | none |

## 1. Why

Agent scratch clones committed as `x <x@x>`. The hosting platform linked that address to an unrelated 2013 account, so 24 commits on `main` across four repositories were mis-attributed. A commit made with a placeholder identity cannot be fixed without rewriting history, which §11.4.113 forbids, so it must be prevented.

## 2. What it refuses

The resolved author or committer (name or email) of a commit-class command (`commit`, `merge`, `cherry-pick`, `revert`, `am`, `rebase`):

- an empty name; an email without `@`, with whitespace, or whose domain has no dot;
- anything in `scripts/hooks/forbidden_git_identities.list` (case-insensitive globs: `x@x`, `a@b`, `t@t`, `test@example.com`, `*@invalid`, `*.invalid`, `*@local`, `*.local`, `*@localhost`, `catalogizer-dev@*`, the name `x`, and the known placeholders seen so far);
- `allow-email` entries override every deny rule (noreply addresses). A `Co-Authored-By:` trailer is message text, not the author, and is never checked.

Edit the list (or point `GIT_IDENTITY_RULES` at your own) to extend it. If the list is unreadable the guard fails closed.

## 3. Use

```bash
# git hook (pre-commit): resolves GIT_AUTHOR_IDENT and GIT_COMMITTER_IDENT
printf '#!/bin/sh\nexec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook\n' > .git/hooks/pre-commit && chmod +x .git/hooks/pre-commit
# Claude Code PreToolUse (Bash): register the script with no argument, in the
# user settings.json, with the operator's consent (exit 2 blocks, reason on stderr).
# scan history (reports every offending author or committer, exit 1 if any)
scripts/hooks/guard-git-identity.sh --check-range origin/main..HEAD
scripts/hooks/guard-git-identity.sh --check "Name" "mail@host.tld"
scripts/hooks/guard-git-identity.sh --install-global-hint
```

The PreToolUse mode resolves identity the way git does: `git var` with the payload `cwd`, `-C`, `-c user.*`, `GIT_AUTHOR_*` / `GIT_COMMITTER_*` assignments and exports earlier in the same command, a preceding `git config user.*`, and `--author`. Identity text that is only quoted, echoed, grepped or commented is a carrier and does not trigger (§11.4.201).

## 4. Fix a block

```bash
git config user.name 'Your Name'
git config user.email 'you@your-domain.tld'
```

In every scratch clone or worktree an agent creates, set both before the first commit. Dispatch briefs for agents that may commit must say so (see `docs/guides/destructive_path_safeguard.md` §5, rule 5 for the sibling brief rule).

## 5. Test it

```bash
bash scripts/hooks/test_guard_git_identity.sh            # 52 cases: golden good, golden bad, carriers, real git hook, range scan
bash scripts/hooks/test_guard_git_identity_mutation.sh   # control plus 17 mutants, all must be killed
```

## 6. Honest limits

A text scan, a tripwire, not a security boundary. It cannot see an identity set by a script run later, a heredoc body, a command built at run time, a tool other than Bash, or a commit made through a library. A non-JSON hook payload and an unparseable command are allowed with a warning on stderr. The hook protects nothing until it is registered or installed. No pre-build gate wrapper and no owed-gate ledger row ships with it: a gate name would be minted before its seam exists (§11.4.227(A)).
