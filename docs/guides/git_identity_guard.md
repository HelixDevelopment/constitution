# Git identity guard — keep placeholder identities out of commits

| Field | Value |
|---|---|
| Revision | 5 |
| Created | 2026-11-12 |
| Last modified | 2026-11-13T00:00:00Z |
| Status | active |
| Status summary | Round 5 (after the fourth NO-GO review; operator decision 2026-11-12: keep the stated-identity model): options are read with git's own option semantics (last one wins, a value option takes the next word, `tag -d/-l/-v` are command modes) from a table generated from git and drift-checked, and anything the model cannot decide is refused. Round 4, structural replacement after a third NO-GO review (operator decision 2026-11-12): the PreToolUse mode no longer models git's identity rules; it allows a commit-class command only when the command states the identity it will use and runs in a literal existing directory, and refuses everything it cannot resolve. The reference-transaction hook checks commits reaching HEAD, branches, `refs/stash` and `refs/notes/*` that no branch or remote-tracking ref reached before, and refuses when the commit list cannot be computed. |
| Authority | A guard, not a new rule: it enforces correct attribution under §11.4.104 and the commit-hygiene duties of §11.4.113 and §2.1. The canonical text in `Constitution.md` wins. |
| Scope | Universal (§11.4.17). The forbidden list is data the consumer may extend. |
| Issues | none |
| Fixed | none |

## 1. Why

Agent scratch clones committed as `x <x@x>`. The hosting platform linked that address to an unrelated 2013 account, so 24 commits on `main` across four repositories were mis-attributed. A commit made with a placeholder identity cannot be fixed without rewriting history, which §11.4.113 forbids, so it must be prevented.

## 2. What it refuses

An author or committer (name or email) that a commit-class command states, or that a hook finds on a commit (PreToolUse mode also refuses a commit-class command whose identity is not stated, section 5): `commit`, `merge`, `cherry-pick`, `revert`, `am`, `rebase`, `pull`, `commit-tree`, an annotated `tag` (committer only), `stash` (not `list`, `show`, `drop`, `pop`, `apply`, `clear`, `branch`) and `notes` (not `list`, `show`, `get-ref`). Recovery and preview forms are not commit-class, read as git reads them (section 5a): `--abort`, `--quit`, `--dry-run`, `--ff-only`, `--squash`, `--no-commit` / `-n`, `--edit-todo`, `--show-current-patch`, `-h`, `--help`, and `tag -l` / `-d` / `-v` or a `tag` with no name. `am --skip` and `rebase --continue` stay commit-class on purpose: they go on applying commits.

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

The reference-transaction mode decides in shell, without starting python3 or reading the rules, every state other than `prepared` and every `prepared` update that adds no new commit: a branch deletion, a tag, `refs/remotes/*`, a fetch, a branch created at an existing commit. Only when an update of HEAD, `refs/heads/*`, `refs/stash` or `refs/notes/*` points at a commit that no branch, remote-tracking ref, old value of an updated ref or the current HEAD reaches yet does it start python3 (once per transaction) and read the rules. Then it fails closed: an unreadable or invalid rules file exits 4, python3 missing exits 3, a `git rev-list` that fails exits 3, and git refuses the update.

## 4. Install

```bash
# pre-commit: commit only
printf '#!/bin/sh\nexec <constitution>/scripts/hooks/guard-git-identity.sh --git-hook\n' > .git/hooks/pre-commit
# reference-transaction (git 2.28 or newer): every command that moves HEAD, refs/heads/*, refs/stash or refs/notes/*,
# including cherry-pick, merge, revert, am, rebase and commit-tree + update-ref
printf '#!/bin/sh\ng=<constitution>/scripts/hooks/guard-git-identity.sh\nif [ -x "$g" ]; then exec "$g" --reference-transaction "$@"; fi\n[ "$1" = prepared ] && echo "git identity guard: $g not found; this ref update was NOT checked" >&2\ncat >/dev/null; exit 0\n' > .git/hooks/reference-transaction
chmod +x .git/hooks/pre-commit .git/hooks/reference-transaction
# Claude Code PreToolUse (Bash): register the script with no argument, in the user
# settings.json, with the operator's consent.
scripts/hooks/guard-git-identity.sh --install-global-hint   # prints the same, with an identity template
```

The reference-transaction hook checks, in the `prepared` state, every commit that an update of HEAD, `refs/heads/*`, `refs/stash` or `refs/notes/*` would make reachable and that is not reached by a branch, a remote-tracking ref, the old value of an updated ref or the current HEAD (`git rev-list <new> --not --branches --remotes <old values> HEAD`). Tags do not count as reached: a commit made with `commit-tree`, tagged and then branched is checked when it reaches the branch. A fetch into `refs/remotes/*` is not checked, so a clone of an old history with placeholder commits keeps working; that exemption is also a way around the hook (section 8).

The installed hook script decides what happens when the guard itself is gone (the constitution checkout moved or was deleted): it warns on `prepared` and lets the update through. This is a deliberate fail-open: blocking every branch deletion, tag and fetch in every repository because a path moved would leave those repositories unusable, while the PreToolUse mode still checks commits made through Claude Code. The warning names the update as not checked; reinstall the hook to restore the check.

## 5. How the PreToolUse mode decides (stated-identity model)

Round 4 replaced the guard's own re-implementation of git's identity rules with a simpler rule: a commit-class command is allowed only when **the command states the identity it will use** and the guard can see where it runs. The guard no longer works out what identity git would pick from the user's config; three review rounds showed that every model of git's rules lagged git somewhere.

A command is allowed when all of these hold:

- every identity part the command needs (author name and email, committer name and email; see "who" below) is stated in the command itself, from one of these sources, highest precedence first:
  1. `--author="Name <email>"` (commit only; the search form `--author=<pattern>` is refused);
  2. a `GIT_AUTHOR_NAME` / `GIT_AUTHOR_EMAIL` / `GIT_COMMITTER_NAME` / `GIT_COMMITTER_EMAIL` assignment with a literal value: a prefix assignment, or `export` earlier in the text (a bare assignment counts only when the variable is already exported or `set -a` is on);
  3. `-c author.name=` / `-c author.email=` / `-c committer.name=` / `-c committer.email=`;
  4. `-c user.name=` / `-c user.email=`, but only after a read of the config files confirms that no file sets `author.*` or `committer.*` for that part (a file `author.*` beats a command-line `user.*` in git);
- every stated value passes the structural and list rules of section 2;
- the hook's own environment does not set a `GIT_AUTHOR_*` / `GIT_COMMITTER_*` value for a part the command states only through `-c` (it would win over the `-c` and is not stated by the command, so it is refused);
- the directory the command runs in is the payload's `cwd` or a literal existing path reached by `cd <literal>` or `-C <literal>` (`~` allowed), and only when the whole text is flat: if the text contains any compound command (`if`, a loop, `case`, a function, a subshell or a brace group), every `cd` in it makes the directory unknown, as does a `cd` in a pipe or a background job, as do `pushd`, `popd`, `cd -`, a relative `cd` when `CDPATH` is set anywhere, and a directory that does not exist yet (made by `git clone`, `git worktree add` or `mkdir` earlier in the same text).

"Who": `commit`, `merge`, `revert`, `stash`, `notes`, `commit-tree`, `pull` (merge) need author and committer; `cherry-pick`, `rebase`, `am`, `replay`, `pull --rebase`, `commit --amend` (and `-C`, `-c`, `--reuse-message`, `--reedit-message`) without `--reset-author` or `--author`, and an annotated `tag` need the committer only, because they keep the author of the existing commit. The body of `rebase --exec` is analysed as its own command.

Refused with the reason, whatever identity is stated:

- an unresolved command word or subcommand (`$G commit`, `git $SUB`), a git shell function defined in the text, a sourced file, `xargs` or `find` running a commit, `git fast-import`, a `!` alias, aliases nested more than 4 deep;
- `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`, `GIT_INDEX_FILE` and the other repository variables, `--git-dir`, `--work-tree`, `--bare`;
- any `GIT_CONFIG_*` in the command or the hook's environment, an unresolved `-c` value, `-c include.*` / `-c includeIf.*` (git 2.53 honours a command-line `include.path`, measured);
- wrappers that change who runs git or what it sees (`sudo`, `doas`, `run0`, `pkexec`, `runuser`, `su`, `sg`, `gosu`, `su-exec`, `setpriv`, `chroot`, `unshare`, `nsenter`, `systemd-run`, `machinectl`, `flatpak-spawn`) and `env` options other than `-i`;
- a config read that the command could have changed: an earlier statement that writes config (`git config` without `--get`, a redirection or a writer such as `tee`, `sed -i` or `cp` aimed at a config-like path, `git branch -m`), runs a program the guard does not know, or sets `HOME`, `XDG_CONFIG_HOME` or `GIT_CONFIG_*` blocks the config read, so a command relying on `-c user.*` is refused; stating `author.*` / `committer.*` or the `GIT_*` variables avoids the read. A text with a loop is analysed twice, so a write or export later in the loop reaches an earlier commit.

Subcommands: git builtins come from `git --list-cmds=builtins` (with an embedded fallback list). A name that is not a builtin is resolved as a `-c alias.*` first, then as an external `git-<name>` on the hook's `PATH` (allowed, but it taints the rest of the text, and refused when the command changed `PATH`, `GIT_EXEC_PATH` or `--exec-path`), then as an alias in the config files.

The only git calls the guard makes are `git --list-cmds=builtins`, `git --exec-path` and one `git config -z --includes --get-regexp '^(alias\..*|author\.(name|email)|committer\.(name|email))$'` per directory. None of them can run a program named by configuration. Every call runs the git found by absolute path on the hook's own `PATH`, gets an environment built from nothing (`PATH`, `LC_ALL=C`, `GIT_NO_LAZY_FETCH=1`, `GIT_TERMINAL_PROMPT=0`, a `cat` pager; for the config read, the hook's own `HOME`, `XDG_CONFIG_HOME` and `GIT_CONFIG_*`), and ends its options with `-c core.fsmonitor=false -c log.showSignature=false -c protocol.allow=never -c safe.directory=* -c core.hooksPath=/dev/null`. The config read returning 1 with no output means "no such key"; any other failure (an unreadable or invalid config) refuses the command, it is never read as empty. `scripts/hooks/test_guard_git_identity_probes.py` proves with marker files and controls that no guard-time call runs a program from the command's or the repository's config.

The command text is split with the destructive-path guard's splitter (`scripts/hooks/guard-destructive-paths.py`): `;`, `&&`, `||`, pipes, `$(...)` bodies, `bash -c`, `eval`, literal text piped into a shell, heredocs and here-strings fed to a shell, wrappers and shell aliases. When the splitter cannot be loaded, a text containing `git` and a commit-class word is refused. Identity text that is only quoted, echoed, grepped or commented is a carrier and does not trigger (§11.4.201).

The cost of this strictness was measured on real commands (2026-11-12): the same 1,267 distinct Bash commands as in round 3 (commands that name `git` and a commit-class word, taken from this host's local Claude Code transcripts) were sent to the round-3 and the round-4 guard; 8 were skipped because their directory no longer exists. Of the remaining 1,259: 520 are allowed by both, 14 refused by both, none allowed by round 4 only, and **725 that round 3 allowed are refused by round 4** (58 %). Their reasons: 617 do not state the identity (552 the author, 65 the committer of a `cherry-pick`, `rebase`, `am` or annotated `tag`); 107 run in a directory the guard does not accept (80 change directory inside a text that has a compound command, 21 change to a scratch directory that has been deleted since the command ran, so they are an artefact of replaying old commands, 2 change to a directory from a variable, 4 other); 1 cannot be parsed. Only 15 of the 1,267 commands stated an identity at all: 6 are allowed, 7 are refused for a deleted scratch directory, 1 builds its `-c` value from `$(git config ...)` and is refused, and 1 is a carrier with a commit elsewhere in the text. Most of these refusals would have committed a correct identity: adopting the round-4 guard means that agents state the identity in every commit command (section 6) and keep `cd` out of compound texts. That is the price of not modelling git's identity rules.

## 5a. How options are read (round 5)

Round 4 looked for a no-commit flag anywhere in the words, so `git merge --ff-only --no-ff topic` (git: the last of the two wins, a merge commit is made), `git commit -m --dry-run` (git: `--dry-run` is the message) and `git tag -m x -d v1` (git: `-d` is a command mode, nothing is created) were all misread. The guard now parses the options of `commit`, `merge`, `cherry-pick`, `revert`, `rebase`, `am`, `pull` and `tag` the way git's parse-options does:

- the option table (long names, their `--no-` forms, short letters and whether each takes a value) is embedded in the guard between `# BEGIN GIT OPTION TABLE` and `# END GIT OPTION TABLE`. It is generated from `git <sub> -h` and `git <sub> --git-completion-helper-all` by `scripts/hooks/git_option_table.py --write`, and `--check` compares the embedded table with the git on `PATH` (exit 0 equal, 1 different, 3 another git version: not compared). The suite runs the check. The current table records git 2.53.0;
- a value option takes the next word even when it starts with `-`; short options are split when bundled (`-nm x`); `--` and `--end-of-options` end the options, so later words are never options;
- of two conflicting options the last one wins (`--ff-only` / `--no-ff` / `--ff`, `--squash` / `--no-squash`, `--commit` / `--no-commit`, `--dry-run` / `--no-dry-run`, `--amend` / `--no-amend`, `--reset-author` / `--no-reset-author`, `--author` / `--no-author`, `-a` / `--no-annotate`, `--sign` / `--no-sign`, `--rebase` / `--no-rebase`);
- `-h` or `--help` anywhere stops the command (git prints the usage and exits 129), so nothing is committed;
- an abbreviated long option (`--dry` for `--dry-run`), an unknown option, an option written as an expansion, or an unquoted word that may split into several words or become an option (`$X`, or a glob or brace at the start of the word; `t*` can only match names that start with `t` and is not counted) makes the guard refuse a `commit` or `rebase` ("the guard cannot tell what git will do"). For the other subcommands such a word only switches off the no-commit shortcut: the command is then checked as one that commits, and the message says which word did it. Writing `--end-of-options` before words that come from an expansion (`git merge --ff-only --end-of-options "$REF"`) makes them positional and lifts this.

Class model. The "does not commit" column lists what the guard reads as no-commit; each entry was measured against git 2.53.0 in a scratch repository (a ground-truth script kept with the round-5 review evidence, not in the repository): for each shape the table says whether git made a commit or tag object and which identity it carries.

| Subcommand | Does not commit (last option wins) | Identity the guard requires |
|---|---|---|
| `commit` | `--dry-run`, `-h` / `--help` (git also makes no commit for `--short`, `--porcelain`, `--long`, `-z`; the guard checks those as commits, a conservative refusal) | author and committer; committer only for `--amend`, `-C`, `-c`, `--reuse-message`, `--reedit-message` without `--reset-author` or `--author` |
| `merge` | `--abort`, `--quit`, `--squash`, `--no-commit`, `--ff-only` | author and committer |
| `cherry-pick` | `--abort`, `--quit`, `-n` / `--no-commit` | committer |
| `revert` | `--abort`, `--quit`, `-n` / `--no-commit` | author and committer |
| `rebase`, `am` | `--abort`, `--quit`, `--show-current-patch`, `--edit-todo` | committer |
| `pull` | `--ff-only`; a merge pull also `--squash`, `--no-commit` | committer for `--rebase` (or `pull.rebase` true), author and committer for a merge |
| `tag` | `-l`, `-d`, `-v`, no tag name (git also lists when `-n`, `--contains`, `--merged`, `--points-at` and their `--no-` forms are given; with `-m` or `-a` the guard checks those as annotated tags, a conservative refusal) | committer when annotated: `-a`, `-m`, `-F`, `--trailer`, `-e`, `-u`, `-s`, or `tag.gpgSign` true (from `-c` or the config files) |

`tag.gpgSign`: git signs, and so annotates, every tag when `tag.gpgSign` is true, even `git tag v1`. The guard reads `tag.gpgSign` from `-c` and from the config files; when the config read is not possible (section 5) a plain `git tag NAME` is refused, because the guard cannot tell whether it creates a tag object.

Measured cost of round 5 (2026-11-13): the 100-command sample the round-4 reviewer drew from the same corpus (seed 20261112, commands whose directory still exists, none from this repository) was sent to the round-4 and the round-5 guard. 63 are refused by both, 36 allowed by both, none allowed by round 5 only, and 1 that round 4 allowed is refused by round 5: `git merge --ff-only $R`, an unquoted command-substitution variable that may split into several words; the refusal says so and suggests `--end-of-options`. Before the tag-with-no-name fix a second command, `git tag --sort=-creatordate`, was also refused; it is allowed now. So round 4 refused 63 of 100 and round 5 refuses 64 of 100. Round 4 allowed several shapes that do commit (`--ff-only --no-ff`, `-m --dry-run`, `--no-commit --commit`); the sample happens to contain none of them.

## 5b. Where a command runs

A compound command (`if`, a loop, `case`, a function, a subshell or a brace group) makes a `cd` unknown only when it comes before the `cd` or in the same statement; one that comes after the commit no longer does. New shell processes (`bash -c`, `$(...)`, heredocs fed to a shell, `rebase --exec`) start with a clean state. The refusal names the reason (a pipeline, a compound command, an option or `cd -`, `CDPATH`, a non-literal path) and says to run `cd /abs/path && git ...` as its own flat command or to use `git -C /abs/path`.

## 5c. The hook environment (honest gap)

The guard reads the environment of the hook process, not the environment of the shell that will run the command. Claude Code runs the Bash tool in a shell that it initialises from the user's profile (a snapshot of shell functions, aliases and exported variables); a `GIT_AUTHOR_*`, `GIT_COMMITTER_*`, `GIT_CONFIG_*`, `HOME` or `PATH` value set only by that profile is invisible to the guard. UNCONFIRMED: how exactly Claude Code builds the tool shell's environment (which profile files it sources, in which order) was not measured in this round. A profile that exports a placeholder `GIT_COMMITTER_EMAIL` would therefore win over a `-c user.email` the guard accepted. The git hooks (pre-commit, reference-transaction) see the real environment and are the backstop.

## 6. Fix a block

State the identity in the command:

```bash
git -c user.name="<your real name>" -c user.email="<your real address>" commit -m "..."
# or, for a whole script:
export GIT_AUTHOR_NAME="<your real name>" GIT_AUTHOR_EMAIL="<your real address>"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
```

The angle-bracket text is a template the guard itself refuses: replace it with literal values (a value from `$(...)` or an unknown variable is not stated). Read the real identity with `git config user.name` and `git config user.email`, or ask the operator; never invent an identity and never commit as a placeholder. For `git tag` the tagger is the committer identity, so state `-c user.name` / `-c user.email` (or `GIT_COMMITTER_*`). Setting `git config user.name` / `user.email` in the repository is still right for the git hooks, but it does not satisfy the PreToolUse mode, which accepts only what the command states. If the block names the directory, use `cd <literal path>` or `git -C <literal path>` in flat text, and run the commit after the directory exists. Dispatch briefs for agents that may commit must say so (see `docs/guides/destructive_path_safeguard.md` §5, rule 6).

## 7. Test it

```bash
bash scripts/hooks/test_guard_git_identity.sh            # 450 checks, including the probe script and the option-table drift check
python3 scripts/hooks/test_guard_git_identity_probes.py scripts/hooks/guard-git-identity.sh   # 42 probe and trace checks
bash scripts/hooks/test_guard_git_identity_mutation.sh   # control plus 166 mutants (A 11, R 6, C 7, O 16, N 12, S 48, V 8, W 15, F 40, L 3), all must be killed; --only <regex> runs a subset
```

The suite runs in a `mktemp -d` sandbox under `TMPDIR`, never reassigns `HOME`, and uses `GIT_CONFIG_GLOBAL=/dev/null`. It covers the structural and list rules, the hint templates, the parser shapes, the unresolvable and lost-directory cases, the commit-class and recovery lists, carriers, hook-time safety probes (a fake `git` first on the command's `PATH`, `GIT_EXEC_PATH`, `--exec-path`, `core.fsmonitor` from `-c`, `GIT_CONFIG_COUNT` and the repository config, a shell alias, `core.hooksPath`, a relative hook `PATH` entry and an `LD_PRELOAD` library, each proven by a marker file that must not appear, with a control that does), the guard-time probes of section 5 and a trace of every guard-time git call (`GIG_TRACE_GIT`, a test seam read from the hook's own environment only: the safety options come last, no value of the command reaches argv or the environment, the environment is the fixed list), the rules file, a real pre-commit hook, a real reference-transaction hook and the range scan.

## 8. Honest limits

A text scan plus git hooks: a tripwire, not a security boundary. Fail-closed covers what the guard can see, not the hook's own failure.

- If `python3` is missing, the PreToolUse mode no longer exits 127 (which Claude Code does not treat as a block). A shell fallback reads the payload and exits 2 when the text contains `git` and a commit-class word (or a JSON `\u00..` escape it cannot decode), and 0 for any other text. It cannot check an identity, so every commit-class command is refused until python3 is back. The reference-transaction mode checks for `python3` and exits 3; the pre-commit mode fails with 127 from `exec`. Git treats both as a refusal.
- If `guard-destructive-paths.py` (the splitter) is missing or fails to load, a text containing `git` and a commit-class word is refused; any other text is allowed.
- A non-JSON hook payload is allowed with a warning on stderr.
- PreToolUse mode sees only the Bash text. It cannot see a commit made by a script run later, by a library or by a tool other than Bash; a commit inside a script file the text runs is not checked, although running an unknown program does taint the config read for the rest of the text. A command that names neither `git` nor a commit-class word is not inspected at all.
- It is strict on purpose and refuses commands that would commit correctly: every commit whose identity comes only from the user's config, every `cd` in a compound or piped text, every directory that does not exist yet. Section 5 gives the measured cost.
- The `-c user.*` path trusts the config read: a config file written between the hook and the commit (by another process) is not seen. The `author.*` / `committer.*` and `GIT_*` paths do not depend on the config read.
- An external `git-<name>` command, a program the guard does not know, or a writer aimed at a config-like path makes the rest of the text depend on stated `author.*` / `committer.*` or `GIT_*` values; it does not stop that program from committing with any identity it likes.
- The reference-transaction hook checks commits that reach HEAD, `refs/heads/*`, `refs/stash` or `refs/notes/*` and that no branch, remote-tracking ref, old value or current HEAD reached before. A commit that reaches only a tag is checked when it later reaches a branch; `refs/remotes/*` is exempt, so a commit fetched (or pushed into `refs/remotes/*` by hand) and then branched is not checked. `filter-branch` and `replace` refs are not covered, and a fetch straight into `refs/heads/*` checks other people's commits too.
- The reference-transaction install snippet fails open when the guard script is missing (section 4).
- The git the guard runs is the first `git` on the hook's own `PATH`; whoever controls that `PATH` controls the guard.
- The hooks protect nothing until they are registered or installed. No pre-build gate wrapper and no owed-gate ledger row ships with them: a gate name would be minted before its seam exists (§11.4.227(A)).
