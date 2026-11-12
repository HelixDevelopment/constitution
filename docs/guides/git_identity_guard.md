# Git identity guard — keep placeholder identities out of commits

| Field | Value |
|---|---|
| Revision | 3 |
| Created | 2026-11-12 |
| Last modified | 2026-11-12T16:40:00Z |
| Status | active |
| Status summary | Round 3 after a second NO-GO review: the PreToolUse mode resolves the identity itself, in Python, and no longer runs `git var` or `git log` with the command's configuration; every guard-time git call has a fixed environment and fixed safety options; a working directory, repository or identity value the guard cannot resolve is refused; the reference-transaction hook reads the rules and starts python3 only when an update adds new commits. |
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
| `--reference-transaction STATE` | checks only `prepared`; 0 ok, 1 forbidden, 3 git error, an unreadable commit record or python3 missing, 4 rules invalid (0 in any other state) |
| `--check NAME EMAIL` | 0 ok, 1 forbidden, 4 rules invalid |
| `--check-range REV` | 0 ok, 1 offending author or committer, 3 git error or malformed records (count printed), 4 rules invalid |
| `--install-global-hint` | 0 |
| wrong mode or arity | 64 |

In PreToolUse mode the rules file is read only when a commit-class command is found, so an unreadable list blocks those commands and nothing else.

The reference-transaction mode decides in shell, without starting python3 or reading the rules, every state other than `prepared` and every `prepared` update that adds no new commit: a branch deletion, a tag, `refs/remotes/*`, a fetch, a branch created at an existing commit. Only when an update of HEAD or `refs/heads/*` points at a commit that no ref reaches yet does it start python3 (once per transaction) and read the rules. Then it fails closed: an unreadable or invalid rules file exits 4 and python3 missing exits 3, and git refuses the update.

## 4. Install

```bash
# pre-commit: commit only
printf '#!/bin/sh\nexec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook\n' > .git/hooks/pre-commit
# reference-transaction (git 2.28 or newer): every command that moves HEAD or refs/heads/*,
# including cherry-pick, merge, revert, am, rebase and commit-tree + update-ref
printf '#!/bin/sh\ng=<constitution>/scripts/hooks/guard-git-identity.sh\nif [ -x "$g" ]; then exec "$g" --reference-transaction "$@"; fi\n[ "$1" = prepared ] && echo "git identity guard: $g not found; this ref update was NOT checked" >&2\ncat >/dev/null; exit 0\n' > .git/hooks/reference-transaction
chmod +x .git/hooks/pre-commit .git/hooks/reference-transaction
# Claude Code PreToolUse (Bash): register the script with no argument, in the user
# settings.json, with the operator's consent.
scripts/hooks/guard-git-identity.sh --install-global-hint   # prints the same, with an identity template
```

The reference-transaction hook checks, in the `prepared` state, every commit that a HEAD or `refs/heads/*` update would make reachable and that no ref reaches yet (`git log <new> --not --all`). A fetch into `refs/remotes/*` is not checked, so a clone of an old history with placeholder commits keeps working.

The installed hook script decides what happens when the guard itself is gone (the constitution checkout moved or was deleted): it warns on `prepared` and lets the update through. This is a deliberate fail-open: blocking every branch deletion, tag and fetch in every repository because a path moved would leave those repositories unusable, while the PreToolUse mode still checks commits made through Claude Code. The warning names the update as not checked; reinstall the hook to restore the check.

## 5. How the PreToolUse mode resolves identity

The guard does not run the git command, `git var`, `git log` or anything the text names. It works out the identity the commit would get the way git does (`ident.c`, `config.c`), in Python:

- environment first: `GIT_AUTHOR_NAME` / `EMAIL`, `GIT_COMMITTER_NAME` / `EMAIL`, from the command (prefix assignments, `export`, bare assignments, `unset`, `env -i`) over the hook's own environment;
- then config, in git's order: system (unless `GIT_CONFIG_NOSYSTEM`), global (`GIT_CONFIG_GLOBAL`, else `$XDG_CONFIG_HOME/git/config` or `~/.config/git/config`, and `~/.gitconfig`), the repository's `config`, `config.worktree` when `extensions.worktreeConfig` is on, then the command line (`GIT_CONFIG_COUNT` / `KEY` / `VALUE`, `GIT_CONFIG_PARAMETERS`, `-c`, `--config-env`), with `git config` writes earlier in the same command applied to their scope (`--global`, `--system`, `--local`, `--worktree`, `--unset`, `unset`); `author.*` and `committer.*` beat `user.*`; `EMAIL` is used only when no config gives an email; `user.useConfigOnly` makes git refuse instead of guessing; git's own guess is asked of `git var` with no configuration at all, and when git cannot guess, git would refuse the commit, so nothing is checked;
- `--author="Name <email>"` is checked as given; `--author=<search>` is looked up among existing authors (`git rev-list --all -i --author=`, then `.mailmap` through `git check-mailmap`); `--amend` keeps the author of HEAD, read with `git cat-file commit HEAD` (an unreadable HEAD commit is refused).

The only git calls are `git rev-parse` (find the repository), `git config -z --file <one file> --includes --get-regexp` (read one config file; the `--file` form reads that file and its includes and nothing else), `git cat-file commit`, `git rev-list`, `git check-mailmap` and `git var` with no configuration. None of them can run a program named by configuration: no signature is verified, no pager, fsmonitor, hook or remote helper runs. Every call:

- runs the git found by absolute path on the hook's own `PATH` (relative entries skipped), never one from the command's `PATH`, `GIT_EXEC_PATH` or `--exec-path`;
- gets an environment built from nothing: `PATH` (git's directory, `/usr/bin`, `/bin`), `LC_ALL=C`, `HOME=/nonexistent`, `GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_SYSTEM=/dev/null`, `GIT_CONFIG_NOSYSTEM=1`, `GIT_NO_LAZY_FETCH=1`, `GIT_TERMINAL_PROMPT=0`, a `cat` pager; no variable of the command or of the hook process reaches git (`GIT_DIR`, `GIT_CONFIG_PARAMETERS`, `LD_PRELOAD` included);
- passes the repository it resolved as `--git-dir=<absolute path>`, never through `GIT_DIR`;
- ends its options with `-c core.fsmonitor=false -c log.showSignature=false -c protocol.allow=never -c safe.directory=* -c core.hooksPath=/dev/null`, after every other option; no `-c`, `--config-env` or `GIT_CONFIG_*` value of the command is ever passed to git.

One value of the command does reach a git call: `HOME`, given only to the config-file reads, because git expands `~` in an `include.path` or `includeIf` condition from it. Reading a config file cannot run a program. This is measured, not assumed: `scripts/hooks/test_guard_git_identity_probes.py` builds a signed HEAD commit (a `gpgsig` header), config files whose `log.showSignature`, `gpg.program`, `core.fsmonitor`, `core.sshCommand` and `core.pager` all run a program that writes a marker, and a partial clone whose missing HEAD commit makes git run `core.sshCommand` to fetch it; it points the guard at them through `HOME`, `XDG_CONFIG_HOME`, `GIT_CONFIG_GLOBAL`, `-c include.path`, `GIT_CONFIG_COUNT`, `GIT_CONFIG_PARAMETERS`, `--config-env`, `GIT_DIR`, `--git-dir`, the working directory and the repository's own config, and checks that no marker is written. Each class has a control: the same setup under a plain `git log` or `git cat-file` does write its marker. Run with `--report` against the round-2 guard, 16 of the 21 probes wrote their marker; against round 3, none. The probe set is the classes found so far, not every possible one.

When the guard cannot resolve something a commit-class command depends on, it refuses (fail closed, §11.4.201): a working directory or repository it cannot follow (`cd "$X"` with `$X` unknown, `cd -` with no earlier `cd`, `popd` with an empty stack), an identity or config-location variable set from an expansion (`GIT_AUTHOR_EMAIL=$(cat f)`, `HOME=$(mktemp -d)`), `GIT_COMMON_DIR`, a `--config-env` identity key whose variable it cannot read, or an unreadable config file. The refusal also names any identity the command itself states that is wrong. The one exception: with the directory lost, a command that states all four identity variables is checked on those alone.

The cost of failing closed was measured on real commands (2026-11-12): 1,267 distinct Bash commands that name `git` and a commit-class word, taken from this host's local Claude Code transcripts, were sent to the round-2 and the round-3 guard (8 skipped: their directory no longer exists). 1,245 were allowed by both, 10 refused by both, and 4 that round 2 allowed are refused by round 3. All 4 change directory to a path built at run time (`cd "$S"` with `S=$(mktemp -d ...)` or `$(cat file)`, or `cd $d` inside a `for` loop) and then commit, merge or cherry-pick: the new refusal is the intended fail-closed case. A first run of the survey also found 18 refusals caused by a defect (a config read failing inside a half-removed git worktree); it was fixed before this measurement and is covered by a test.

The command text is split with the destructive-path guard's splitter (`scripts/hooks/guard-destructive-paths.py`): `;`, `&&`, `||`, pipes, `$(...)` bodies, `bash -c`, `eval`, literal text piped into a shell that reads stdin (`printf 'git commit' | sh -s`), a here-string (`sh <<< 'git commit'`) or heredoc fed to such a shell, `xargs`, `find -exec`, wrappers (`env`, `nice`, `timeout`, `sudo`, ...), shell aliases defined earlier in the command (`alias g=git; g commit`), `cd` / `pushd` / `popd` / `cd -`, `-C`, `--git-dir`, `$PWD` and `$OLDPWD` from the directory the guard is tracking (not the hook's own), `$(pwd)` and `$(git rev-parse --show-toplevel)`, git aliases (read from the config files as above), dashed `git-commit`-style commands, `--author` (both forms) and `--amend`. When the command word or the subcommand comes from an expansion it cannot resolve, or the text cannot be parsed and contains `git` and a commit-class word, it checks the identity of the current directory. Identity text that is only quoted, echoed, grepped or commented is a carrier and does not trigger (§11.4.201).

## 6. Fix a block

```bash
git config user.name "<your real name>"
git config user.email "<your real address>"
```

The angle-bracket text is a template the guard itself refuses: replace it. In every scratch clone or worktree an agent creates, set both before the first commit. Dispatch briefs for agents that may commit must say so (see `docs/guides/destructive_path_safeguard.md` §5, rule 6, for the sibling brief rule).

## 7. Test it

```bash
bash scripts/hooks/test_guard_git_identity.sh            # 368 checks, including the probe script below
python3 scripts/hooks/test_guard_git_identity_probes.py scripts/hooks/guard-git-identity.sh   # 46 probe and trace checks
bash scripts/hooks/test_guard_git_identity_mutation.sh   # control plus 113 mutants (A 17, R 10, C 10, O 55, N 18, L 3), all must be killed; --only <regex> runs a subset
```

The suite runs in a `mktemp -d` sandbox under `TMPDIR`, never reassigns `HOME`, and uses `GIT_CONFIG_GLOBAL=/dev/null`. It covers the structural and list rules, the hint templates, the parser shapes, the unresolvable and lost-directory cases, the commit-class and recovery lists, carriers, hook-time safety probes (a fake `git` first on the command's `PATH`, `GIT_EXEC_PATH`, `--exec-path`, `core.fsmonitor` from `-c`, `GIT_CONFIG_COUNT` and the repository config, a shell alias, `core.hooksPath`, a relative hook `PATH` entry and an `LD_PRELOAD` library, each proven by a marker file that must not appear, with a control that does), the guard-time probes of section 5 and a trace of every guard-time git call (`GIG_TRACE_GIT`, a test seam read from the hook's own environment only: the safety options come last, no value of the command reaches argv or the environment, the environment is the fixed list), the rules file, a real pre-commit hook, a real reference-transaction hook and the range scan.

## 8. Honest limits

A text scan plus git hooks: a tripwire, not a security boundary.

- PreToolUse mode cannot see an identity set by a script run later or by a sourced file, a command built at run time from data it cannot read, a tool other than Bash, or a commit made through a library. `cd` inside a subshell is applied to the rest of the command, not scoped. `env -u` and `ssh` to another host are not modelled; `sudo -u` runs git as another user whose config the hook does not read. A command that names neither `git` (any case) nor a commit-class word is not inspected at all, and text that cannot be parsed gets the conservative check only when it contains the word `git`.
- The reference-transaction hook covers what moves HEAD or `refs/heads/*`. It does not cover `filter-branch`, `replace` or notes refs, and a fetch straight into `refs/heads/*` checks other people's commits too.
- A non-JSON hook payload is allowed with a warning on stderr.
- The model of git's identity rules is the guard's own and can lag git: a config key, environment variable or fallback that a later git version adds is not seen until the guard learns it. `includeIf` conditions are evaluated by git itself for the files it reads; an `include` given on the command line is read without its condition.
- The git the guard runs is the first `git` on the hook's own `PATH`; whoever controls that `PATH` controls the guard. The guard trusts the hook's environment, not the command's.
- Literal text piped into a shell is analysed only when the producer is `echo` or `printf`; any other producer (`cat file | sh -s`) is checked as a commit in the current directory only when the text names `git` and a commit-class word, and not at all otherwise. Shell aliases are honoured although a non-interactive shell expands them only with `shopt -s expand_aliases`: this can refuse a command that would not commit, never the reverse.
- The reference-transaction install snippet fails open when the guard script is missing (section 4).
- The hooks protect nothing until they are registered or installed. No pre-build gate wrapper and no owed-gate ledger row ships with them: a gate name would be minted before its seam exists (§11.4.227(A)).
