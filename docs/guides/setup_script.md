# Setup Script Guide - one-line bootstrap with scripts/setup.sh

| Field | Value |
| --- | --- |
| Revision | 13 |
| Created | 2026-12-01 |
| Last modified | 2026-12-20T22:50:00Z |
| Status | draft |
| Status summary | Revision 13 (merge of main 95d3cd4c; the exported-document gate rows are on-demand only, matching the recorded 2026-12-18 operator decision). Revision 11 (g6 round-2 follow-up N2): the P2-9 and R3-C bullets now describe the gate as it is after the merge of task/triage-g6-ledger-v2 (no `PDF-TOOL`, R3-C closed). Revision 10 (review r3, round 4): the probe's no-`timeout` branch reads the tool's exit status, kills the child's whole process group and accepts a fractional `SD_PROBE_TIMEOUT`; an invalid `SD_PROBE_TIMEOUT` or an unusable `TMPDIR` is refused with its own message (never "install poppler"); the setup.sh step-1b stop is proved by its message and a before/after fingerprint; suite 259 assertions, fallback and configuration cases added. Revision 9 (review r2, round 3): content-verified probe in all entry paths incl. the installer, 190 assertions, open decisions listed. Revision 8 (review r1 F1): bootstrap mode and `install.sh` check poppler's `pdftotext` before any write, covered by `tests/deps/test_pdftotext_setup_dependency.sh` (63 assertions, every entry path, as recorded at that revision). How to bind a project to the Helix Constitution with `curl ... \| bash` (`scripts/setup.sh`, bootstrap mode) or `scripts/install.sh`. Written from the script's `--help` output and source and checked by `tests/install/test_setup_script.sh` (gate-logic fixtures, §11.4.289); the real network mirrors, the real codegraph and the real lumen were NOT exercised by those tests. Revision 4 (review of `scripts/setup.sh`, residual 1 + residual 2): a provably empty `submodules/constitution` is no longer refused (it is removed with `rmdir` and used for the submodule), the codegraph writer's `--wait` support is probed from its own usage instead of assumed, and the enumerated writer exit codes now match the writer's own documented set (2 and 4 were missing). |
| Authority | Tool documentation for `scripts/setup.sh` (bootstrap mode) and `scripts/install.sh`; no new anchor. §11.4.18, §11.4.257, §11.4.212 govern. |
| Scope | Any git project that wants to inherit the Helix Constitution. |
| Issues | none |
| Generated twins | .html / .pdf / .docx not generated (Markdown-only policy). |

## Table of contents

- [What it does](#what-it-does)
- [Quick start](#quick-start)
- [Flags](#flags)
- [Exit codes](#exit-codes)
- [Setup dependency: poppler (`pdftotext`)](#setup-dependency-poppler-pdftotext)
- [Files it creates or changes](#files-it-creates-or-changes)
- [Flow](#flow)
- [Safety and rollback](#safety-and-rollback)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Unconfirmed](#unconfirmed)

## What it does

`scripts/setup.sh` has two modes. Piped from `curl`, run as a standalone file, or given `--bootstrap`, it is the **bootstrap**: it binds the git project you are standing in to the Constitution. Run from inside a constitution checkout (the hook installer that `install_constitution.sh` and the git hooks call), it keeps its old behaviour unchanged. The mode is chosen only by `--bootstrap`, by where the file lives, or by the private variable `HELIX_SETUP_INTERNAL_MODE` that `install.sh` and setup's own hook call set; an ambient `HELIX_SETUP_MODE` in your environment is **ignored** on purpose, so it cannot hijack either mode.

The bootstrap, in order:

1. Finds the project root (the git top level of `--dir` or the current directory). A directory that is not a git repository is refused unless you pass `--init-git`.
2. Finds a constitution already in the project: at `submodules/constitution` or the legacy `constitution/`, or at a path registered in `.gitmodules` whose path name or URL **last segment** is exactly `constitution` / `HelixConstitution` and that carries the Helix identity header in its first lines. A URL that merely contains the word (for example `us-constitution-notes.git`) is never taken, and no other submodule is touched. Otherwise it adds the submodule `submodules/constitution`, trying the mirror list in order (HTTPS first). It **never adds over an existing path**: if `submodules/constitution` already exists (a repository, a directory, a file or a link) and is not the Helix Constitution, setup refuses (exit 3) and does not touch it, because `git submodule add` would silently adopt it and a later rollback could then delete data setup never created. The ONE exception is a **provably empty directory** — a directory and not a link, whose listing succeeds and shows no entry at all, hidden ones included. Such a path carries no data to protect and refusing it was a false refusal (§11.4.201), so setup removes it with `rmdir` (which cannot delete anything but an empty directory, so a directory that gained an entry since the check makes the `rmdir` fail and the add is refused with nothing touched) and uses the path for the submodule. A directory holding **any** entry — a file, a hidden file, a subdirectory, a `.git` file — keeps the refusal above and is left byte-for-byte untouched. Everything setup brings in (an initialised declared submodule, a fresh clone, a checked-out `--ref`, an update) is checked to be the Helix Constitution (the Helix header in the first lines of `CLAUDE.md` or `Constitution.md`) **before any script of it runs**; a foreign repository is refused (exit 3) and the install that run made is undone. A fresh install is the upstream default-branch (`main`) **tip**, whereas `install_constitution.sh` installs the newest release **tag** by default; the run prints which one it installed, and `--ref <tag>` matches the installer.
3. If the constitution is behind its upstream (measured against the upstream main tip, or against `--ref`), updates it and then **verifies** that the checkout really contains that target; only then does it say "updated" (otherwise exit 3). Three update paths, in this order: `scripts/update.sh --root <submodule> --no-init --no-hook` when the script's own `--help` lists those flags (**update.sh REBASES local commits onto the target**; it is not fast-forward-only), else `scripts/update_constitution.sh --project-root <project> --ref <explicit target>` (fast-forward / tag only; its own default would be the newest tag, which is why setup always passes the target), else a built-in `git merge --ff-only`. Setup always passes `--no-hook` to the update script, so the hooks are handled once, in step 5, on every path. A checkout that has **diverged** from, or is **ahead** of, the upstream, or whose upstream target cannot be determined, is never touched (a warning, exit 0): resolve it by hand; `--force-update` does **not** override these guards. A `--ref` that names an upstream branch resolves to the remote branch (`origin/<ref>`), never to a stale local branch of the same name. The updated commit's gitlink is staged only when `.gitmodules` declares the path as a registered submodule **and** the commit is contained in a remote branch or in a tag the remote really serves (a local-only tag does not count); a standalone nested clone is updated but its gitlink is never staged (it would break every fresh clone), and a commit that is on no remote is reported as NOT staged. A **vendored copy** (a plain directory at the submodule path that is not a git repository of its own) is never updated, never fetched into and never given nested submodules; setup says so and carries on. If it is current, nothing is fetched into the work tree.
4. Initialises the mandatory nested submodules listed in the constitution's `helix-deps.yaml` (own-org entries; third-party ones only with `--with-third-party`), one level, never `--recursive`.
5. Runs the constitution's own hook installer (git hooks, skills, MCP config) and creates `helix-deps.yaml` when it is missing.
6. Creates the agent carrier files in the project root when missing. The list is the constitution's `agent_carriers.list` when it ships one (one `NAME.md` per line; entries that are not a plain `*.md` file name are ignored with a warning); otherwise the built-in default `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`, and the run says so. Each carries at the top an inheritance block that includes its parent file from the submodule. A file counts as inheriting only when a **pointer in it resolves to the real checkout**: a line that is exactly `@<path>/NAME`, or, inside setup's own block (BEGIN line followed later by the END line), that `@` line or the `> Base agent rules: <path>/NAME` line, whose directory resolves to the checkout. A block is looked *inside*: an empty marker pair, or a block whose pointer dangles (for example the legacy `constitution/` layout) is **stale**, does not count, and is replaced by a correct block at the top (everything outside the stale block is kept byte for byte); a heading, free text or a negation does not count either. An existing file without inheritance gets the block added at the **top** (after a leading UTF-8 BOM, which stays the first bytes); its original bytes, mixed CRLF/LF included, are kept. A file that already inherits is not touched. A carrier that is a **symlink** is judged by its own path: when it points to a carrier of this project that inherits it is SKIPPED with a warning (never rewritten, never replaced by a regular file); any other link is a failure (exit 5).
7. Validates and verifies the result and prints a verdict.
8. Only after a successful verdict: the constitution's `codegraph_safe.sh` (the single writer entry; never a bare `codegraph init .`) if `codegraph` is installed, then `lumen index .` if `lumen` is installed. The writer entry runs a bulk `init`/`index` **detached**, so setup first **probes the writer's own usage** (`bash <writer> --help`) for `--wait` — never assumed from its name or version — and passes the flag only when that usage lists it. With `--wait` the writer's exit code is the result of the run (its `run_<id>.result` file: 0 success, 1 failed or verification failed, 2 usage error or unknown op, 3 another writer active (live lock holder or wrapper flock), 4 stale lock present and not reaped, 5 safe runner unavailable, 6 host preflight refused, 7 stall, 8 disk tripwire) and "finished" is printed only when the writer reported success. A writer whose usage has **no** `--wait` is run **without** it: setup then says exactly that, records that the run was not observed and its result `NOT verified`, and never calls it finished (an older writer that detaches silently can no longer be reported as finished). With `--index-timeout SEC` setup stops *waiting* after SEC seconds and says so (a warning: the detached indexer may still be running and its result was not verified); the detached run is never signalled. `lumen index .` is **not started** while a detached codegraph indexer is still running (two heavy indexers at once is a host-safety problem). A failing indexer is a warning, not a failure.

It never pushes, never commits and never forces anything. It deletes nothing that was already there and never adds a submodule over an existing path; only when a fresh install it just started fails half-way (for example a `--ref` that does not exist in the constitution, or a clone that is not the Helix Constitution) does it remove exactly what that run created, so a retry starts clean. Every undo step is conditional on this run having created the thing; if that cannot be shown, the rollback refuses and leaves everything as it is. A value of `--repo-url` or `--ref` that starts with `-` is refused. A second run changes nothing. The helix-deps.yaml line shows a check mark only when the manifest was created or validated; an existing manifest that was not validated is reported as "present, not verified".

## Quick start

```bash
cd your-project            # must be a git repository (or add --init-git)
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash
```

The same with flags (everything after `--` goes to the script):

```bash
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash -s -- --dry-run
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash -s -- --yes --no-index
```

`scripts/install.sh` is a tiny forwarder for people who expect that name; it runs the `setup.sh` next to it, or downloads `setup.sh` from the same base URL (override with `HELIX_SETUP_BASE_URL`), checks that the download is complete and parses, verifies its sha256 against a pin (`HELIX_SETUP_SHA256`, else the constant `HI_SETUP_SHA256` that the release engine sets at tag time; no pin or a mismatch exits 68 and runs nothing, CON-650), and then runs that verified file:

```bash
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts/install.sh \
  | HELIX_SETUP_BASE_URL=https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/<TAG>/scripts HELIX_SETUP_SHA256=<DIGEST> bash
```

`<TAG>` is a release tag cut after CON-650 landed (none exists yet) and `<DIGEST>` the sha256 of that tag's `scripts/setup.sh`, published with the release (none is published yet). The base URL must name the same tag: it defaults to `main`, whose `setup.sh` differs, so the digest alone would exit 68. Every older tag's `install.sh` has no check: it ignores `HELIX_SETUP_SHA256` and runs `main`'s `setup.sh` unverified, so until a tag with the check and a published digest exists there is no verified one-liner; use a checkout (`bash scripts/install.sh`) or the inspect-first form below. The same URL with `main` is UNPINNED and exits 68 (nothing downloaded or run). The pin is only as strong as the channel `install.sh` arrives by (same raw host = no protection against that host's compromise), `HELIX_SETUP_SHA256`, `HELIX_SETUP_BASE_URL`, `PATH` and `BASH_ENV` are trusted inputs, and a `setup.sh` next to `install.sh` is run unpinned; CON-650 stays open until the release engine writes the digest at tag time (CON-PENDING-INSTALLSH-RELEASE-PIN, placeholder id). Details: `docs/scripts/install.md`.

Inspect before you run (recommended on a machine you care about):

```bash
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh -o setup.sh
less setup.sh
bash setup.sh --dry-run
bash setup.sh
```

The setup never asks a question, so `--yes` and `--non-interactive` are accepted only for compatibility.

## Flags

Flags also accept the `--flag=value` form. `bash scripts/setup.sh --bootstrap --help` prints the authoritative list.

| Flag | Meaning |
| --- | --- |
| `--dir DIR`, `--project-root DIR` | Project to bind (default: current directory; its git root is used). |
| `--ref REF` | Tag, branch or commit to install or update to (default: the upstream main tip). |
| `--repo-url URL` | Clone URL to try, repeatable, tried in order; replaces the built-in mirror list. A URL that carries credentials (`https://TOKEN@host`, `user:pass@`, or a query string) is **refused** (exit 2) and never written or printed; use ssh keys or a credential helper. |
| `--ssh` | Use the SSH URLs of the built-in list instead of HTTPS. |
| `--allow-insecure-url` | Accept `http://` and `git://` URLs given with `--repo-url`. |
| `--init-git` | Run `git init` when DIR is not inside a git repository (default: refuse, exit 3). |
| `--force-update` | Run the update step even when the checkout is up to date. It never overrides the ahead / diverged / unknown-target guards. |
| `--skip-hooks` | Do not run the constitution hook installer (no hooks, no manifest step). |
| `--skip-nested` | Do not initialise the mandatory nested submodules. |
| `--with-third-party` | Also initialise third-party nested submodules. |
| `--no-index` | Never run codegraph or lumen. |
| `--index-timeout SEC` | Time limit for each indexing command, the wait for a detached codegraph run included (default: none). |
| `--not-constitution-repo` | The project has its own `Constitution.md` and is not the constitution repository. |
| `--dry-run` | Inspect and print the plan; change nothing. |
| `--yes`, `--non-interactive` | Accepted for compatibility; setup never asks. |
| `--no-color` | Plain output. `NO_COLOR` is honoured too. Colour is used only on a terminal. |
| `--bootstrap` | Force bootstrap mode when run from inside a constitution checkout. |
| `--version`, `-h`, `--help` | Version and help. |

The mirror list is the one in `scripts/install_constitution.sh` (GitHub first, then GitLab, GitLab vasic-digital, GitFlic, GitVerse, GitHub vasic-digital); a test keeps the two tables identical.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Done. Warnings (for example an indexer that failed) are allowed. |
| 1 | A step failed before verification (clone, install, submodule init), or poppler's `pdftotext` is missing (nothing was written; see [Setup dependency](#setup-dependency-poppler-pdftotext)). |
| 2 | Usage error. |
| 3 | Precondition blocked: git missing, not a git repository, the constitution repository itself, `submodules/constitution` already exists and is not the constitution, the content brought in is not the Helix Constitution, or the update did not complete (the checkout does not contain the target). |
| 5 | Setup ran but verification failed, including a **hook installer failure** (the constitution's own `scripts/setup.sh` / post-update gates exited non-zero), an installed-hooks drift, an uninitialised mandatory nested submodule, or a carrier that does not inherit; no indexing was run. |
| 64 | The entry sentinel is missing (a truncated download); nothing was done. |
| 66 | `install.sh`: neither curl nor wget is available. |
| 67 | `install.sh`: the download failed or is incomplete or does not parse; nothing was run. |
| 68 | `install.sh`: no usable `setup.sh` pin, no sha256 tool, or a digest mismatch; nothing was run (CON-650). |
| 130, 143 | Interrupted. Nothing is rolled back; re-running is safe. A signal that reaches `install.sh` is forwarded to `setup.sh`, and the private temp directory (the downloaded script) and any carrier temp file are removed. |

## Files it creates or changes

- `submodules/constitution` (new submodule, `.gitmodules` entry, a gitlink in the index); the gitlink is staged after a successful update only when `.gitmodules` declares the path.
- The carrier files (default `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`) in the project root, created or given the inheritance block at the top. Only files setup wrote are staged, by name: a created file, or a tracked file with no other pending edits. A file that had other uncommitted changes is **not** staged (the run says so); `git add -A` is never used. Only parents that exist in the constitution root are used.
- `helix-deps.yaml` when missing, created by the constitution's scaffold and staged.
- Git hooks and other wiring written by the constitution's own hook installer (see `docs/guides/installer_user_guide.md`).
- Agent skill/extension links (`.claude/skills`, `.pi/skills`, `.pi/extensions`, `.opencode/skills`) written by the ONE link authority `scripts/agent_extensions/install_agent_extensions.sh` (CON-655). Links whose target is inside the project store a RELATIVE target; links whose target is outside it (host scope) are never tracked, and the project-scope `.claude/` destination is gitignored so a project link cannot be committed either. Gate `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` refuses a tracked absolute link, a second link-writer, and any re-run that moves a link target. Setup never commits or pushes those links: they are either relative (safe to commit) or untracked.
- With indexing: `.codegraph/` and the lumen index files.

The inheritance block is delimited by `<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->` and `<!-- END helix-constitution-inheritance -->`. For `CLAUDE.md`, `QWEN.md` and `GEMINI.md` it holds a heading `## INHERITED FROM submodules/constitution/<FILE>` and an `@submodules/constitution/<FILE>` import line; for `AGENTS.md` it holds the same heading and a `Base agent rules:` pointer line instead. A file that already inherits (a block or an `@<path>/<FILE>` line whose pointer resolves to the real checkout, as described in step 6) is left alone; a heading, a sentence that says it inherits, a bare mention of the file name, an empty marker pair or a pointer that dangles does not count (a stale block is replaced).

Setup never commits or pushes. Review `git status` and commit the result yourself.

## Flow

```mermaid
flowchart TD
  A[start: curl pipe or file] --> B{sentinel and full script?}
  B -- no --> X64[exit 64, nothing done]
  B -- yes --> C{inside a git repository?}
  C -- "no, no --init-git" --> X3[exit 3]
  C -- "yes or --init-git" --> D{constitution already present?}
  D -- no --> E[add submodule from the first mirror that answers]
  D -- yes --> F{behind upstream?}
  F -- yes --> G[update: update.sh, update_constitution.sh or ff-only merge]
  F -- no --> H
  E --> H[nested mandatory submodules, one level]
  G --> H
  H --> I[hook installer and helix-deps.yaml]
  I --> J[create or prepend inheritance blocks]
  J --> K{validation and verification}
  K -- failed --> X5[exit 5, no indexing]
  K -- ok --> L[codegraph_safe.sh, then lumen index]
  L --> M[summary, exit 0]
```

Offline with a constitution already installed: the update step is skipped, everything else is verified, and the verdict says so.

## Safety and rollback

- A cut download cannot run partly. Three things work together: (1) everything is defined inside functions, so a truncated file defines fewer functions and runs nothing; (2) the dispatch at the end is ONE compound `if` command, which bash must read completely before it runs any of it; (3) the entry function refuses to run without its **sentinel** argument (`__HELIX_SETUP_RUN__`, passed only by the dispatch), and `install.sh` additionally checks that the downloaded file ends with the marker line `# __HELIX_SETUP_SH_END__` and parses before running it. The sentinel is not a secret or an authorisation; it only proves the dispatch line was read. When the script arrives on a pipe, the unread remainder is drained for at most 2 seconds so `curl` sees no broken pipe; on a terminal or an inherited stdin nothing is read.
- Original file content is never overwritten: a carrier is written to a temporary file in the same directory and moved into place, with the block first and the original bytes after it.
- To undo: `git restore --staged CLAUDE.md AGENTS.md QWEN.md GEMINI.md helix-deps.yaml`, remove the added block from a prepended file by hand (it is delimited by the two marker lines), and remove the submodule with `git submodule deinit -f submodules/constitution && git rm -f submodules/constitution`. Setup does none of this for you.
- Setup itself writes nothing outside the project. The constitution's own hook installer that it delegates to (step 5, `<submodule>/scripts/setup.sh`) does: the independent review of this script observed, in a throwaway `HOME`, writes to `~/.claude-shared/*`, `~/.config/opencode/opencode.json`, a new `~/.config/jev/env`, and `~/.local/share/helix/claude_toolkit/*` (the Jev paths are in the constitution's `scripts/jev/bootstrap.sh`; the full list is that installer's and is not re-verified here, UNCONFIRMED). Use `--skip-hooks` to avoid them. It prints no secret values.

## Setup dependency: poppler (`pdftotext`)

Recorded operator decision (2026-12-18): a missing poppler is a hard setup dependency and is an error on pull; `pdftotext` stays a
setup-only dependency; the exported-document gate is NOT registered in the sweep before v74. Nothing else is claimed to be a recorded
decision here. The tool is checked first, before the entry path writes anything, and in the default (full) mode the check stops and prints the package
for your distribution (there is no skip-as-pass).

What counts as present: a `pdftotext` found through `PATH` that, run with a time bound (`SD_PROBE_TIMEOUT`, a positive number of seconds, fractions
allowed, default 10), extracts a tiny embedded test PDF that holds a per-run random token and prints that token with exit 0. A stub that prints
nothing, prints other text, exits non-zero (1, 2, 99, 126, 127), crashes, hangs, or is `/bin/true` or `/bin/false` counts as absent. On a time-out the
probe kills its own child: with GNU `timeout` (or `gtimeout`) that is `timeout -k 1`, which signals the child and then kills it after one second,
even if it ignores TERM (measured 2026-12-19: a tool that ignores TERM and execs `sleep` is killed; a grandchild left behind by a wrapper that ignores
TERM can survive on this branch); on a host with neither, the probe starts the tool in its own job-control process
group and kills that whole group (never a group id of 1 or less), and reads the tool's exit status directly. A check that cannot run is not a verdict on
the tool: an `SD_PROBE_TIMEOUT` that is not a positive number (`abc`, `-1`, `0`, which would disable the bound) or a `TMPDIR` that is missing or not
writable is refused with its own message ("the setup dependency check for 'pdftotext' could not run: <cause>", exit as for a missing tool, nothing
written), without install advice. The probe is
one block between the markers `SD_PDFTOTEXT_PROBE v2`, kept byte-identical in four files (`scripts/lib/setup_dependencies.sh`,
`scripts/post_update_hook.sh`, `scripts/setup.sh`, `scripts/install_constitution.sh`, the last three because they can run before the library
is on disk); the suite compares the four by sha256.

| Entry path | Where the check lives | On a host without a usable `pdftotext` |
| --- | --- | --- |
| `curl ... \| bash`, `setup.sh --bootstrap`, `scripts/install.sh` (bootstrap) | inline in `hs_main`, right after the git check | exit 1; no `.gitmodules`, no clone, no carriers, nothing staged. A `--dry-run` also exits 1 |
| `scripts/install_constitution.sh` (curl installer, incl. `--dry-run`) | `hi_require_pdftotext`, before umask, lock, backup or clone | exit 3, "Nothing was changed" (true: the project holds nothing new) |
| `scripts/update_constitution.sh` | the update itself is made, then `post_update_hook.sh` stops | exit 1; the update is kept and the gitlink is staged; nothing else changes |
| `setup.sh` in hook mode (inside a constitution checkout) | step 1b, through `scripts/lib/setup_dependencies.sh` | exit 1, nothing written |
| `setup.sh --check-only` | step 1b | the drift check runs first; exit 1 means drift, exit **4** means the hook files are in sync but the tool is missing |
| `scripts/post_update_hook.sh` (git hooks) | `require_setup_dependencies`, first thing in `main`; a lone copy carries the probe inline | exit 1 before any step |
| `scripts/update.sh` (fleet updater) | runs the hook after the constitution moved | warns, keeps the update and exits 0: its documented contract is that a failing hook never fails the update |
| `scripts/gates/cm_exported_doc_visually_validated.sh` | its OWN control probe of the PDF extractor (`pdf_state`), once per run, not `sd_pdftotext_usable` (the merge of task/triage-g6-ledger-v2 replaced the PR #73 wiring; the shared probe stays a tracked follow-up, `CON-PENDING-G6-SHARED-PDF-PROBE`) | exit 2 (BLIND) when no defect is proven, exit 1 (FAIL) with a DISCLOSURE line when one is; never a verdict on the document from a blind tool. This closes R3-C below |

The inventory above was made by entry property (anything that can start a setup, update or pull of the constitution), not by file name.

Install it and re-run:

| System | Command |
| --- | --- |
| Debian / Ubuntu | `sudo apt-get install poppler-utils` |
| Fedora / RHEL | `sudo dnf install poppler-utils` |
| Arch | `sudo pacman -S poppler` |
| openSUSE | `sudo zypper install poppler-tools` |
| Alpine | `sudo apk add poppler-utils` |
| macOS (Homebrew) | `brew install poppler` |

`CONSTITUTION_RULES_SWEEP=rules-only` and `=off` are not checked, in every path above (an unknown or upper-case value such as `OFF` is treated
as the full mode and stops). This is the implementation's reading, NOT a recorded operator decision (see the open decisions below). Only the
missing tool is named: an unrelated missing tool does not stop the run. Test: `tests/deps/test_pdftotext_setup_dependency.sh [--mutants]`
(259 assertions; a real-tool case runs when the host has poppler and is reported SKIP when it has none).

### Open decisions and findings carried forward (review round 2)

- Should `rules-only` / `off` skip the check? Implemented as skip; the operator has not decided it.
- `update.sh` exits 0 on the hook stop and `update_constitution.sh` exits 1; this is deliberate (the first one's contract), whether to unify is the operator's call.
- F8: the hook-invoking tests in other suites that restrict `PATH` fail en masse on a host without `pdftotext`; needs a tracked item.
- The commit message of `7d86b237` claims more than that commit delivered (it said every entry path was covered; `install_constitution.sh` and the content probe came later). Recorded here as a correction.
- P2-9: the exported-document gate used to blame the document for a broken tool. Since the merge of task/triage-g6-ledger-v2 it exits 2 (BLIND, sub-token `UNVERIFIED`) when its own control probe shows the extractor is absent or cannot extract, and reports `PDF-UNREADABLE` (exit 1) when the probe passes but extraction fails on this file.
- The tracked item for this work has no id yet; the commits name it only in the `Roadmap-Item` trailer.

#### Follow-up briefs from review round 3 (no ids minted here; each needs its own tracked item)

- **R3-C (minor, source-defect), gate precedence. CLOSED by the merge of task/triage-g6-ledger-v2.** The PR #73 version of
  `scripts/gates/cm_exported_doc_visually_validated.sh` returned BLIND (exit 2, `PDF-TOOL`) before it judged the FAIL list, so a real defect
  recorded in the same run was reported as "not a verdict". The gate no longer emits `PDF-TOOL`: when a defect is proven it returns FAIL
  (exit 1) with a DISCLOSURE line naming the blind PDF arm, and exit 2 remains only when no defect is proven (see the entry-path table above).
  The mixed case is case A of the gate's own mutation test, with the PRC* precedence mutants.
- **R3-E (minor, source-defect), what the content check proves.** The token sits as plain text in an uncompressed content stream, so any program that
  copies or greps the raw file (`cat`, `strings`) passes the probe. Brief: write the token as a hex string (`<...> Tj`) or inside a Flate stream so that
  only a PDF text extractor recovers it, and change the suite's "present" stub to something that does not copy raw bytes (the stub is a test double;
  the real tool case is the proof). Until then the probe does not prove PDF parsing (§11.4.201(11)).
- **R3-I (minor, process-doc), open decisions are not tracked.** Needed: (1) a §11.4.66 question to the operator on the `rules-only`/`off`
  exemption; (2) the `update.sh` (exit 0) versus `update_constitution.sh` (exit 1) unification decision; (3) F8 / P2-8: hook-invoking suites with a
  restricted `PATH` fail on a host without `pdftotext` (round-1 measurement, not re-measured); (4) the guides that the gate header used to name,
  `docs/scripts/cm_exported_doc_visually_validated.md` and its `_mutation_test.md`, do not exist (§11.4.18); (5) the tracked item for this work itself
  (the commits carry the placeholder `CON-PENDING-POPPLER-SETUP-DEP`, which the lander rewrites). The older commit `156d4dac` has a blank line between
  its `Roadmap-Item` and `Co-Authored-By` lines, so a trailer parser sees only the second; it stays as it is (no history rewrite) and the lander must
  handle it by hand; the commits after it carry both lines in one block.

**Why no indexing sometimes?** Indexing runs only after a successful verdict, only when the tool is installed, and never with `--no-index` or `--dry-run`.

## Unconfirmed

- The raw URL `https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh` is derived from `upstreams/github.sh` and the existing installer snippets; it serves this script only after this change is pushed and merged, and no live fetch was made.
- The flags setup passes to `scripts/update.sh` (`--root`, `--no-init`, `--no-hook`) were read from a copy of the real script and are exercised by test t24 against that real file; if a future `update.sh` changes them, `--help` detection falls back to `update_constitution.sh`. The behaviour of `update.sh` with local commits is its own (it rebases); setup avoids it by never running an update on a diverged checkout.
- Real codegraph and lumen were not run; the tests use PATH-shimmed fixtures (gate-logic tests, §11.4.289).
- The real network mirrors were not exercised; the tests use local bare repositories and `file://` URLs.
- bash 3.2 (the macOS system shell) was not tried; the script was written for bash 4.4 or newer.
- The one-liner downloads from GitHub only. The other mirrors (GitLab, GitFlic, GitVerse) are listed in the README with `install_constitution.sh` snippets; `setup.sh` itself reaches them only as clone fallbacks for the submodule, and a machine that cannot reach GitHub raw needs `--repo-url` or one of those snippets.
- Hook-installer and gate results depend on the constitution commit installed: on a tree whose own gates fail, setup exits 5 by design (t22 asserts the exact exit with `HELIX_T22_EXPECT_RC`).
- Revision 4's header was edited by hand, and the reason recorded here for doing that was false: `scripts/doc_revision_bump.sh` (the §11.4.44 authoritative bump tool) DOES exist in this tree — measured 2026-12-06, it is an executable 1889-byte forwarder that `exec`s the 25137-byte implementation at `scripts/testing/doc_revision_bump.sh`, and both paths landed on 2026-12-03 (`97d19d5a`), two days before revision 4. No pre-commit revision hook was exercised on this document (nothing was committed for it).
- The `--wait` probe runs the writer's `--help` inside a command substitution, so that one short-lived probe child is not covered by setup's TERM/INT forwarding (it is bounded by `timeout -k 5 60`). Not observed to matter; not proven harmless either.
- An empty `submodules/constitution` is removed with `rmdir` before the add, so that a `rmdir`-created empty directory does not survive a run that then fails: the path the user had stays gone (it held nothing). Only `rmdir` is used, never `rm -rf` of that path, and a directory that gained an entry since the check refuses instead.
- The writer's exit-code list is copied into `HS_CG_EXIT_DOC` by hand from the writer's own `# Exit codes` block; test t62c derives the set from that block and fails when the two drift, but nothing re-derives the descriptions.

---

## Wizard presentation and interaction (CON-651)

### The banner

The wizard opens with ASCII art generated from the project's real transparent
logo (`assets/helix-seal-512.png`) by `scripts/lib/gen_logo_ascii.py`. It is not
hand-drawn: the art is a function of the logo, and `gen_logo_ascii.py --check`
proves the committed art still matches it.

It degrades safely. An animated banner in a CI log is a defect, so:

| you run it | you see |
| --- | --- |
| in a terminal | the seal, revealed top-down (well under a second) |
| piped, in CI, or `TERM=dumb` | **one** title line — no art, no escape sequences |
| with `--no-banner` or `--quiet` | nothing at all |
| with `--banner=always` | the art, one static frame, even in a pipe |

No escape sequence and no carriage return ever reaches a stream that is not a
terminal; `tests/wizard_ui/test_banner.sh` asserts this byte-for-byte.

### Output convention

```
==> [2/8] Constitution submodule          step
  -> fetching from github                 progress
  ok installed at submodules/constitution changed and verified
  ?? codegraph indexing - not installed   skipped, with the reason
  !! no agent platform detected           warning
  xx clone failed                         failure
```

Every run ends with a summary: what changed, what was already present, what was
skipped (and why), and what failed.

### Machine-readable mode

`--json` makes stdout a pure JSON Lines stream (one object per log event, then one
summary object), so a test asserts a field instead of parsing prose:

```bash
bash scripts/setup.sh --bootstrap --json --dry-run | jq -c 'select(.event=="summary")'
```

`--log-file FILE` additionally writes every message to FILE (overwritten per run).

### Interactive options

`--interactive` asks four questions before changing anything. Each shows its
default and takes it on Enter:

1. **Scope** for the agent-extension wiring — `project` (default) or `user`.
2. **How** to wire the agent extensions — `apply` (default), `dry-run` or `off`.
3. **Token-efficiency stack** — wire it (default: yes).
4. **Index CodeGraph / Lumen now** — yes (default) or no; indexing can be slow.

`--interactive` requires a terminal. Without one it **fails (exit 2)** rather than
hanging or silently assuming consent. Automation never needs a TTY: every question
has a flag (`--scope`, `--agent-extensions`, `--token-efficiency`,
`--no-token-efficiency`, `--index`, `--no-index`), and a plain run asks nothing.

### Related documents

* `docs/scripts/wizard_ui.md` — the output convention.
* `docs/scripts/gen_logo_ascii.md` — the art generator.
* `docs/scripts/sync_wizard_ui_block.md` — keeping the embedded copy honest.

Last verified: 2026-12-05 — `bash tests/wizard_ui/run_all.sh`.
