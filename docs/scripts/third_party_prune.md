# third_party_prune.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes / return values](#exit-codes-return-values)
- [Fail-closed is "scan more", never "prune more"](#fail-closed-is-scan-more-never-prune-more)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`.

It is the **one resolver for the third-party trees that scanner gates prune by default**.

Why it exists, measured on the canon on 2026-10-31: two scanner gates (§11.4.252
`CM-DANGEROUS-COMBINATION-FAIL-CLOSED` and §11.4.245 `CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT`) defaulted to
descending into **every** submodule. 6345 of 6759 oracle hits — and a **>15 minute** dangerous-combination run —
came from trees the scanning repository does not own. Each repository adopts the gate itself, so the prune must be
computed per repository, not assumed.

The rule is deliberately narrow, and it is about **custody**, not about names:

1. The literal directory names `third_party` and `site-packages` are pruned at any depth.
2. Otherwise a path is pruned **iff** (a) git records it as a **gitlink** (mode `160000`, exact literal path —
   never a pathspec prefix, never a bare `.gitmodules` line) **and** (b) a `helix-deps.yaml` of that
   repository's chain marks it `third_party: true` — the manifest at the gate root (which may name a *nested*
   gitlink such as `submodules/a/submodules/b`, resolved through populated own gitlinks), or the manifest at the
   top of a populated nested gitlink's own repository.

There is **no ownership-by-URL rule and no own-org list**: `.gitmodules` URLs never prune anything.

## Prerequisites

- `bash`, `git`, `command -v timeout` (every git call and the manifest reader run under
  `timeout --foreground 60`), `python3` (the embedded bounded manifest reader), and `/proc/self/fd` or `/dev/fd`
  (the directory-fd pinning). **Without `timeout`, or without a directory-fd path, every level is refused with a
  note naming that cause and only the literal directory names are pruned — i.e. the scan covers *more*.**
- `scripts/deps_manifest/helix_deps_tsv.sh` / `.py` — the ONE shared structural manifest reader (real YAML via
  PyYAML, duplicate keys refused, independent list-item cross-check). This library contains **no hand-written
  manifest parser** (a §11.4.276 round 4 review finding).
- `safe_rm_rf` is **not** used here; the per-call snapshot directory is removed on exit and on
  HUP/INT/TERM/QUIT.

## Usage examples

```bash
. scripts/lib/third_party_prune.sh

# what a scanner gate should prune under its root, one path per line
cm_third_party_prune_paths "$ROOT"

# is a candidate path safe to emit? (0 = yes)
cm_third_party_prune_ok "submodules/llama.cpp" && echo safe
```

A gate typically does:

```bash
while IFS= read -r p; do prune_args+=(-not -path "$ROOT/$p/*"); done < <(cm_third_party_prune_paths "$ROOT")
```

## Exit codes / return values

| Function | Returns | Output |
| --- | --- | --- |
| `cm_third_party_prune_paths ROOT` | `0` | one path per line, relative to `ROOT`: the two literal directory names, then every path selected by the gitlink + manifest rule |
| `cm_third_party_prune_ok PATH` | `0` | the candidate is a safe relative path |
| | `1` | unsafe, and it must be dropped |

A missing, unreadable or garbled manifest yields **no** entries and never fails the caller. Every internal
failure emits a note on **stderr** naming the reason (`reason=…`) and means **scan more**.

## Fail-closed is "scan more", never "prune more"

This is the single most important property to understand. Every uncertainty resolves toward scanning the tree,
not toward skipping it. Concretely, the manifest is **refused** (and its gitlink therefore **stays scanned**)
when it is:

- untracked, intent-to-add, unmerged, or recorded with another mode (a symlink `120000`, an executable `100755`);
- a symlink, or reached through one in the worktree;
- executable in the worktree;
- **byte-different from its index entry** — whatever `skip-worktree` / `assume-unchanged` / filter state hides
  that difference from `git status`;
- larger than 1 MiB.

And no usable git metadata at all (no `git` binary, an exported tree, a git failure) prunes **only** the literal
directory names.

## Edge cases

- **A staged, uncommitted mark is honoured.** Custody means the **index entry** — not `HEAD`, not the object
  store, not git's view of the worktree. The marks are parsed from a snapshot of the worktree file, and only when
  `git hash-object --no-filters` of that snapshot equals the blob sha that the one index record for exactly that
  path (literal pathspec, stage 0, mode `100644`) records. So the bytes read are by construction the bytes the
  index records.
- **The object store is never read**, so a `git replace` ref, a forged loose object, `GIT_OBJECT_DIRECTORY`,
  alternates or a replace namespace cannot change the bytes. The index-path syntax `:p` is not used, so a root
  named `0:s` reads its own file.
- **An ambiguous `.gitmodules` entry** (duplicate path, a name with several paths, a multi-valued `url`, an
  unparseable or symlinked `.gitmodules`) **keeps the gitlink scanned** even when the manifest marks it.
- **A `safe.directory` concern**: every git call runs under `env -i` (only `PATH` and `LC_ALL=C`, no global or
  system config), so a `~/.gitconfig` `safe.directory` entry is **not** honoured and a repository git considers
  dubious ownership is **not read at all** — literal names only.
- **CRLF line endings**: a manifest checked out with CRLF (by `core.autocrlf` or an `eol=crlf` attribute) is
  byte-different from its LF index blob and is therefore **refused** (scanned). Stated, errs toward scanning
  more.
- **A hard-linked worktree file (`nlink > 1`) is NOT refused** — the decision rests on the snapshot bytes
  equalling the index sha, which another link cannot change after the read; refusing it would add false refusals
  and no safety.
- **A swapped path** (a FIFO, device, symlink, directory, or different bytes between the index lookup and the
  read) can only cause a **refusal** — never a hang, an unbounded copy, or a mark read from bytes that were not
  hashed. The reader opens the pinned directory `"."` with `O_NOFOLLOW`, walks down with `O_NOFOLLOW` on every
  component, opens the leaf `O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_NOCTTY`, `fstat`s it (regular file, no exec bit,
  `st_size <= 1 MiB`), reads at most `cap+1`, and refuses if more arrive. The snapshot is an **unlinked** file
  read back through its fd.
- **Directory pinning**: each level runs in its own subshell whose cwd **is** that level, entered once with
  `cd -P` and verified against `pwd -P` and git's `--show-toplevel`; the git dir is opened **once** as a
  directory fd and every later call uses `--git-dir=<fd> --work-tree=.`. No later call re-resolves a path by
  name, so a swap (symlink, rename, A-B-A) after the pin cannot redirect a call.
- **A nested level** is accepted only when it really is the checkout git made for the parent's gitlink; when no
  module git dir exists (the "embedded" layout) `HEAD == the recorded commit` is accepted instead.
- **Unsafe manifest values are DROPPED, never interpreted** — an entry that is empty, absolute, contains a `..`
  or `.` segment, starts with `-`, contains whitespace, or contains a glob metacharacter (`* ? [ ] \`) could
  prune first-party code or break the caller's word-split.
- **Stated limits** (from the header, not hidden): a `SIGKILL` can leave one `tp_manifest.*` directory behind; a
  directory held at the **root** path for the whole decision *is* the root; in the embedded layout a foreign
  repository at the recorded commit is indistinguishable; a same-uid process able to write the call's own temp
  files (or reach them via `/proc/<pid>/fd`) has process-level control and is out of scope; a SHA-1/SHA-256
  collision, a tampered `git` binary on `PATH`, and case-insensitive file systems are out of scope.

## Internal behaviour

1. `cm_third_party_prune_ok` validates a candidate path (relative, no `.`/`..` segments, no leading `-`, no
   whitespace, no glob metacharacters, printable ASCII only). Values failing this are dropped.
2. The library sources `helix_deps_tsv.sh`; if that fails, `cm_hdeps_tsv` becomes a stub returning `3`, which
   means "no manifest reader" → no manifest-derived entries, note on stderr.
3. Per call: a private `mktemp -d` snapshot directory (mode 0700) is created, the timeout binary and the
   `/proc/self/fd` (or `/dev/fd`) path are resolved, and the traps are armed.
4. Each level (the gate root's repository, then each populated nested gitlink up to depth 3) runs in its own
   subshell: `cd -P` into it, verify `pwd -P` and `--show-toplevel`, open the git dir as a directory fd, and
   issue every git call as `--git-dir=<fd> --work-tree=.` under `env -i` and `timeout --foreground`.
5. For each recorded gitlink (mode `160000`, exact literal path) the manifests in the chain are consulted; a
   `third_party: true` mark on a manifest whose snapshot bytes equal its index blob emits the path.
6. After the decision the level's result is used only when the expected path is still not a symlink and still
   names the pinned directory (`-ef`); otherwise it is dropped with a note.
7. The snapshot directory is removed on exit and on HUP/INT/TERM/QUIT.

## Related scripts

- `scripts/deps_manifest/helix_deps_tsv.sh` / `helix_deps_tsv.py` — the ONE manifest reader (PyYAML, duplicate
  keys refused).
- `scripts/gates/cm_dangerous_combination_fail_closed.sh` — a consumer (§11.4.252).
- `scripts/gates/cm_oracle_strategy_named_and_independent.sh` — the other consumer (§11.4.245).
- `scripts/lib/default_scan_root.sh` — the companion resolver for **where** to scan (this library answers **what
  inside it to skip**).
- `helix-deps.yaml` — the manifest data whose `third_party: true` marks drive rule (2).

## Last verified

2026-12-04 — `bash -n scripts/lib/third_party_prune.sh` → exit 0 (a library: sourced, not executed).

Behaviour a reader can repeat in this checkout (read-only; emits the prune list):

```bash
bash -c '. scripts/lib/third_party_prune.sh; cm_third_party_prune_paths "$PWD"; echo "rc=$?"'
```

Expected: `third_party` and/or `site-packages` lines when such directories exist, plus any gitlink marked
`third_party: true` (in this checkout `submodules/llmctl`'s own third-party entries are the likely candidates),
then `rc=0`. An empty list with `rc=0` is also a valid answer — it means nothing qualified, and the gates then
scan the whole tree.
