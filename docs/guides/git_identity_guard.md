# Git identity guard — keep placeholder identities out of commits

| Field | Value |
|---|---|
| Revision | 2 |
| Created | 2026-11-12 |
| Last modified | 2026-11-12T14:26:06Z |
| Status | active |
| Status summary | Round 2 after a NO-GO review: the hook runs git by absolute path in a clean environment, the command parser reuses the destructive-path guard's splitter, a reference-transaction hook covers every commit-making command, the placeholder class is widened, and the modes have distinct exit codes. |
| Authority | A guard, not a new rule: it enforces correct attribution under §11.4.104 and the commit-hygiene duties of §11.4.113 and §2.1. The canonical text in `Constitution.md` wins. |
| Scope | Universal (§11.4.17). The forbidden list is data the consumer may extend. |
| Issues | none |
| Fixed | none |

## 1. Why

Agent scratch clones committed as `x <x@x>`. The hosting platform linked that address to an unrelated 2013 account, so 24 commits on `main` across four repositories were mis-attributed. A commit made with a placeholder identity cannot be fixed without rewriting history, which §11.4.113 forbids, so it must be prevented.

## 2. What it refuses

The resolved author or committer (name or email) of a commit-class command: `commit`, `merge`, `cherry-pick`, `revert`, `am`, `rebase`, `pull`, `commit-tree`, an annotated `tag` (committer only), `stash` (not `list`, `show`, `drop`, `pop`, `apply`, `clear`, `branch`) and `notes` (not `list`, `show`, `get-ref`). Recovery and preview forms are not commit-class: `--abort`, `--quit`, `--dry-run`, `--ff-only`, `--squash`, `--no-commit` / `-n`, `--edit-todo`, `--show-current-patch`, `-h`, `--help`. `am --skip` and `rebase --continue` stay commit-class on purpose: they go on applying commits.

Structural rules, in code:

- name: empty, shorter than 2 characters, or containing `<` or `>`;
- email: no `@`, whitespace or `<>`, an empty local part, a domain without a dot, an empty domain label (`x@x.`, `x@.x`, `a..b`), a label that is not a host name (`host.(none)`, git's own fallback), a top-level domain that is not at least two letters (`x@x.y`, numeric).

Data rules, `scripts/hooks/forbidden_git_identities.list` (case-insensitive globs):

- `deny-email`: field placeholders (`x@x`, `a@b`, ...), reserved and special-use domains (`.invalid`, `.local`, `.localhost`, `.localdomain`, `.test`, `.example`, `example.com/net/org` and their subdomains, `.internal`, `.home.arpa`), private suffixes (`.lan`, `.home`, `.corp`, `.intranet`, `.private`) and documentation templates (`*.tld`, `*@your-domain.*`, `you@*`, `email@*`, `name@*`, ...);
- `deny-name`: placeholder names (`x`, `your name`, `user`, `test`, `root`, `admin`, `john doe`, ...);
- `allow-email`: overrides the EMAIL rules only (structural and `deny-email`), never a name rule, so `x <noreply@anthropic.com>` is still refused for its name.

An unknown kind or a kind with no glob makes the list invalid. A `Co-Authored-By:` trailer is message text, not the author, and is never checked. Point `GIT_IDENTITY_RULES` at your own list to extend it.

## 3. Modes and exit codes

| Mode | Exit codes |
|---|---|
| (no argument) Claude Code PreToolUse, JSON on stdin | 0 allow, 2 block (reason on stderr) |
| `--git-hook` (pre-commit) | 0 ok, 1 forbidden identity, 3 `git var` failed, 4 rules unreadable or invalid |
| `--reference-transaction STATE` | checks only `prepared`; 0 ok, 1 forbidden, 3 git error, 4 rules invalid (0 in any other state) |
| `--check NAME EMAIL` | 0 ok, 1 forbidden, 4 rules invalid |
| `--check-range REV` | 0 ok, 1 offending author or committer, 3 git error or malformed records (count printed), 4 rules invalid |
| `--install-global-hint` | 0 |
| wrong mode or arity | 64 |

In PreToolUse mode the rules file is read only when a commit-class command is found, so an unreadable list blocks those commands and nothing else.

## 4. Install

```bash
# pre-commit: commit only
printf '#!/bin/sh\nexec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook\n' > .git/hooks/pre-commit
# reference-transaction (git 2.28 or newer): every command that moves HEAD or refs/heads/*,
# including cherry-pick, merge, revert, am, rebase and commit-tree + update-ref
printf '#!/bin/sh\nexec <constitution>/scripts/hooks/guard-git-identity.sh --reference-transaction "$1"\n' > .git/hooks/reference-transaction
chmod +x .git/hooks/pre-commit .git/hooks/reference-transaction
# Claude Code PreToolUse (Bash): register the script with no argument, in the user
# settings.json, with the operator's consent.
scripts/hooks/guard-git-identity.sh --install-global-hint   # prints the same, with an identity template
```

The reference-transaction hook checks, in the `prepared` state, every commit that a HEAD or `refs/heads/*` update would make reachable and that no ref reaches yet (`git log <new> --not --all`). A fetch into `refs/remotes/*` is not checked, so a clone of an old history with placeholder commits keeps working.

## 5. How the PreToolUse mode resolves identity

It runs `git var GIT_AUTHOR_IDENT` / `GIT_COMMITTER_IDENT` the way the command would, and nothing from the command can run code inside the hook:

- git is found by absolute path from the hook's own `PATH` (relative entries skipped), never from the command's `PATH`, `GIT_EXEC_PATH` or `--exec-path`;
- the environment is rebuilt from the hook's own, plus only the identity variables (`GIT_AUTHOR_*`, `GIT_COMMITTER_*`, `EMAIL`) and the config-location variables (`HOME`, `XDG_CONFIG_HOME`, `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM`, `GIT_CONFIG_NOSYSTEM`, `GIT_DIR`, `GIT_COMMON_DIR`) the command sets; `LD_PRELOAD` and the like never reach git;
- `-c` keeps only identity keys (`user.*`, `author.*`, `committer.*` name and email) and `include.path` / `includeIf.*.path`; `--config-env`, `GIT_CONFIG_COUNT` / `KEY` / `VALUE` and `GIT_CONFIG_PARAMETERS` are reduced the same way;
- `core.fsmonitor=false` and `core.hooksPath=/dev/null` are always added, so a repository's own config cannot run a program either.

The command text is split with the destructive-path guard's splitter (`scripts/hooks/guard-destructive-paths.py`): `;`, `&&`, `||`, pipes, `$(...)` bodies, `bash -c`, `eval`, `printf ... | bash`, a heredoc fed to a shell, `xargs`, `find -exec`, wrappers (`env`, `nice`, `timeout`, `sudo`, ...), `env -i`, `unset`, `export`, bare assignments, `cd` / `pushd` / `popd`, `-C`, `--git-dir`, `git config user.*` earlier in the command, git aliases (resolved from the clean config), dashed `git-commit`-style commands, `--author` (both forms) and `--amend`. When the command word or the subcommand comes from an expansion it cannot resolve, or the text cannot be parsed and looks like a commit, or the working directory is lost, it checks every identity the command states (environment, `-c`, `--author`) and warns that the configured identity was not checked. Identity text that is only quoted, echoed, grepped or commented is a carrier and does not trigger (§11.4.201).

## 6. Fix a block

```bash
git config user.name "<your real name>"
git config user.email "<your real address>"
```

The angle-bracket text is a template the guard itself refuses: replace it. In every scratch clone or worktree an agent creates, set both before the first commit. Dispatch briefs for agents that may commit must say so (see `docs/guides/destructive_path_safeguard.md` §5, rule 6, for the sibling brief rule).

## 7. Test it

```bash
bash scripts/hooks/test_guard_git_identity.sh            # 275 cases
bash scripts/hooks/test_guard_git_identity_mutation.sh   # control plus 69 mutants (17 author, 10 reviewer, 3 C1 reverts, 36 own, 3 list data), all must be killed; 1 expected equivalent reported
```

The suite runs in a `mktemp -d` sandbox under `TMPDIR`, never reassigns `HOME`, and uses `GIT_CONFIG_GLOBAL=/dev/null`. It covers the structural and list rules, the hint templates, the parser shapes, the unresolvable and lost-directory cases, the commit-class and recovery lists, carriers, hook-time safety probes (a fake `git` first on the command's `PATH`, `GIT_EXEC_PATH`, `--exec-path`, `core.fsmonitor` from `-c`, `GIT_CONFIG_COUNT` and the repository config, a shell alias, `core.hooksPath`, a relative hook `PATH` entry and an `LD_PRELOAD` library, each proven by a marker file that must not appear, with a control that does), the rules file, a real pre-commit hook, a real reference-transaction hook and the range scan.

## 8. Honest limits

A text scan plus git hooks: a tripwire, not a security boundary.

- PreToolUse mode cannot see an identity set by a script run later or by a sourced file, a command built at run time from data it cannot read, a tool other than Bash, or a commit made through a library. `cd` inside a subshell is applied to the rest of the command, not scoped. `env -u` and `ssh` to another host are not modelled; `sudo -u` runs git as another user whose config the hook does not read. A command that names neither `git` (any case) nor a commit-class word is not inspected at all, and text that cannot be parsed gets the conservative check only when it contains the word `git`.
- The reference-transaction hook covers what moves HEAD or `refs/heads/*`. It does not cover `filter-branch`, `replace` or notes refs, and a fetch straight into `refs/heads/*` checks other people's commits too.
- A non-JSON hook payload is allowed with a warning on stderr.
- The hooks protect nothing until they are registered or installed. No pre-build gate wrapper and no owed-gate ledger row ships with them: a gate name would be minted before its seam exists (§11.4.227(A)).
