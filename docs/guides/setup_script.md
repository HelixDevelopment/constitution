# Setup Script Guide - one-line bootstrap with scripts/setup.sh

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-01 |
| Last modified | 2026-12-01T00:00:00Z |
| Status | draft |
| Status summary | How to bind a project to the Helix Constitution with `curl ... \| bash` (`scripts/setup.sh`, bootstrap mode) or `scripts/install.sh`. Written from the script's `--help` output and source and checked by `tests/install/test_setup_script.sh` (gate-logic fixtures, §11.4.289); the real network mirrors, the real codegraph and the real lumen were NOT exercised by those tests. |
| Authority | Tool documentation for `scripts/setup.sh` (bootstrap mode) and `scripts/install.sh`; no new anchor. §11.4.18, §11.4.257, §11.4.212 govern. |
| Scope | Any git project that wants to inherit the Helix Constitution. |
| Issues | none |
| Generated twins | .html / .pdf / .docx not generated (Markdown-only policy). |

## Table of contents

- [What it does](#what-it-does)
- [Quick start](#quick-start)
- [Flags](#flags)
- [Exit codes](#exit-codes)
- [Files it creates or changes](#files-it-creates-or-changes)
- [Flow](#flow)
- [Safety and rollback](#safety-and-rollback)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Unconfirmed](#unconfirmed)

## What it does

`scripts/setup.sh` has two modes. Piped from `curl`, run as a standalone file, or given `--bootstrap`, it is the **bootstrap**: it binds the git project you are standing in to the Constitution. Run from inside a constitution checkout (the hook installer that `install_constitution.sh` and the git hooks call), it keeps its old behaviour unchanged (`HELIX_SETUP_MODE=hooks` forces that).

The bootstrap, in order:

1. Finds the project root (the git top level of `--dir` or the current directory). A directory that is not a git repository is refused unless you pass `--init-git`.
2. Finds a constitution already in the project (at `submodules/constitution`, the legacy `constitution/`, or any path registered in `.gitmodules`); otherwise adds it as the submodule `submodules/constitution`, trying the mirror list in order (HTTPS first).
3. If the constitution is behind its upstream, updates it fast-forward only (`scripts/update.sh` if present, else `scripts/update_constitution.sh`, else a built-in `git merge --ff-only`). If it is current, nothing is fetched into the work tree.
4. Initialises the mandatory nested submodules listed in the constitution's `helix-deps.yaml` (own-org entries; third-party ones only with `--with-third-party`), one level, never `--recursive`.
5. Runs the constitution's own hook installer (git hooks, skills, MCP config) and creates `helix-deps.yaml` when it is missing.
6. Creates `CLAUDE.md`, `AGENTS.md`, `QWEN.md` and `GEMINI.md` in the project root when missing. Each carries at the top an inheritance block that includes its parent file from the submodule. An existing file without inheritance gets the block added at the **top**; its original bytes are kept. A file that already inherits is not touched.
7. Validates and verifies the result and prints a verdict.
8. Only after a successful verdict: `codegraph init .` (or `codegraph sync .` when `.codegraph` exists) if `codegraph` is installed, then `lumen index .` if `lumen` is installed. A failing indexer is a warning, not a failure.

It never pushes, never commits, never forces anything and never deletes a file. A second run changes nothing.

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

`scripts/install.sh` is a tiny forwarder for people who expect that name; it runs the `setup.sh` next to it, or downloads `setup.sh` from the same base URL (override with `HELIX_SETUP_BASE_URL`), checks that the download is complete and parses, and then runs it:

```bash
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/install.sh | bash
```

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
|---|---|
| `--dir DIR`, `--project-root DIR` | Project to bind (default: current directory; its git root is used). |
| `--ref REF` | Tag, branch or commit to install or update to (default: the upstream main tip). |
| `--repo-url URL` | Clone URL to try, repeatable, tried in order; replaces the built-in mirror list. |
| `--ssh` | Use the SSH URLs of the built-in list instead of HTTPS. |
| `--allow-insecure-url` | Accept `http://` and `git://` URLs given with `--repo-url`. |
| `--init-git` | Run `git init` when DIR is not inside a git repository (default: refuse, exit 3). |
| `--force-update` | Run the update step even when the checkout is not behind. |
| `--skip-hooks` | Do not run the constitution hook installer (no hooks, no manifest step). |
| `--skip-nested` | Do not initialise the mandatory nested submodules. |
| `--with-third-party` | Also initialise third-party nested submodules. |
| `--no-index` | Never run codegraph or lumen. |
| `--index-timeout SEC` | Time limit for each indexing command (default: none). |
| `--not-constitution-repo` | The project has its own `Constitution.md` and is not the constitution repository. |
| `--dry-run` | Inspect and print the plan; change nothing. |
| `--yes`, `--non-interactive` | Accepted for compatibility; setup never asks. |
| `--no-color` | Plain output. `NO_COLOR` is honoured too. Colour is used only on a terminal. |
| `--bootstrap` | Force bootstrap mode when run from inside a constitution checkout. |
| `--version`, `-h`, `--help` | Version and help. |

The mirror list is the one in `scripts/install_constitution.sh` (GitHub first, then GitLab, GitLab vasic-digital, GitFlic, GitVerse, GitHub vasic-digital); a test keeps the two tables identical.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Done. Warnings (for example an indexer that failed) are allowed. |
| 1 | A step failed (clone, install, hook installer). |
| 2 | Usage error. |
| 3 | Precondition blocked: git missing, not a git repository, the constitution repository itself, or the update was blocked. |
| 5 | Setup ran but verification failed; no indexing was run. |
| 64 | The entry sentinel is missing (a truncated download); nothing was done. |
| 66 | `install.sh`: neither curl nor wget is available. |
| 67 | `install.sh`: the download failed or is incomplete or does not parse; nothing was run. |
| 130, 143 | Interrupted. Nothing is rolled back; re-running is safe. |

## Files it creates or changes

- `submodules/constitution` (new submodule, `.gitmodules` entry, a gitlink in the index); the gitlink is staged after a successful update.
- `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md` in the project root, created or given the inheritance block at the top, and staged with `git add`. Only parents that exist in the constitution root are used.
- `helix-deps.yaml` when missing, created by the constitution's scaffold and staged.
- Git hooks and other wiring written by the constitution's own hook installer (see `docs/guides/installer_user_guide.md`).
- With indexing: `.codegraph/` and the lumen index files.

The inheritance block is delimited by `<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->` and `<!-- END helix-constitution-inheritance -->`. For `CLAUDE.md`, `QWEN.md` and `GEMINI.md` it holds a heading `## INHERITED FROM submodules/constitution/<FILE>` and an `@submodules/constitution/<FILE>` import line; for `AGENTS.md` it holds the same heading and a `Base agent rules:` pointer line instead. A file that already inherits (this block, the installer's block, an older `## INHERITED FROM constitution/<FILE>` heading, a bare `@...constitution/<FILE>` line, or a sentence that says it inherits, extends or includes that file) is left alone; a bare mention of the file name does not count.

Setup never commits or pushes. Review `git status` and commit the result yourself.

## Flow

```mermaid
flowchart TD
  A[start: curl pipe or file] --> B{sentinel and full script?}
  B -- no --> X64[exit 64, nothing done]
  B -- yes --> C{inside a git repository?}
  C -- no, no --init-git --> X3[exit 3]
  C -- yes or --init-git --> D{constitution already present?}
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
  K -- ok --> L[codegraph init or sync, then lumen index]
  L --> M[summary, exit 0]
```

Offline with a constitution already installed: the update step is skipped, everything else is verified, and the verdict says so.

## Safety and rollback

- A cut download cannot run partly: everything is defined inside functions, the dispatch is one compound command at the end, and the entry point refuses to run without its sentinel argument.
- Original file content is never overwritten: a carrier is written to a temporary file in the same directory and moved into place, with the block first and the original bytes after it.
- To undo: `git restore --staged CLAUDE.md AGENTS.md QWEN.md GEMINI.md helix-deps.yaml`, remove the added block from a prepended file by hand (it is delimited by the two marker lines), and remove the submodule with `git submodule deinit -f submodules/constitution && git rm -f submodules/constitution`. Setup does none of this for you.
- It writes nothing outside the project except what the constitution's own hook installer does (see the installer guide); it prints no secret values.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `is not inside a git repository` (exit 3) | Run it inside your project, or pass `--init-git`. |
| `refusing to run without the entry sentinel` (exit 64) | The download was cut. Download again and check the last line is `# __HELIX_SETUP_SH_END__`. |
| Clone fails on every mirror (exit 1) | No network or the hosts are blocked. Give a reachable URL with `--repo-url`, or use `--ssh` if you have keys. |
| `SETUP VERDICT: FAILED` (exit 5) | The line above it names the failing check. The most common: the constitution's own post-update gates report a problem in the commit you installed. Fix that, then re-run; the re-run is idempotent. |
| Update blocked (exit 3) | The constitution checkout has local changes or has diverged. Fast-forward only is used; resolve it by hand, then re-run. |
| Indexing warning | `codegraph` or `lumen` failed; the project is set up anyway. Run the printed command by hand. |

## FAQ

**Does it replace `install_constitution.sh`?** No. That script keeps its documented behaviour (see `docs/guides/installer_user_guide.md`); this one is the shorter path and reuses its mirror table and the constitution's own scripts.

**Will it overwrite my CLAUDE.md?** No. The block is added at the top and your text follows it unchanged.

**Does it commit?** No. It stages the files it created or changed.

**Is it safe to run twice?** Yes; the second run reports every step as unchanged.

**Why no indexing sometimes?** Indexing runs only after a successful verdict, only when the tool is installed, and never with `--no-index` or `--dry-run`.

## Unconfirmed

- The raw URL `https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh` is derived from `upstreams/github.sh` and the existing installer snippets; it serves this script only after this change is pushed and merged, and no live fetch was made.
- The interface of `scripts/update.sh` (another change) was assumed to be `update.sh [--check]`; the tests use a fixture with that interface, and a refused argument (exit 2) falls back to `update_constitution.sh`.
- Real codegraph and lumen were not run; the tests use PATH-shimmed fixtures (gate-logic tests, §11.4.289).
- The real network mirrors were not exercised; the tests use local bare repositories and `file://` URLs.
- bash 3.2 (the macOS system shell) was not tried; the script was written for bash 4.4 or newer.
