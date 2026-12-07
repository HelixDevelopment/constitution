# portable_symlink_lib.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:33:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Public API](#public-api)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**Relocation-proof symlink creation.** It creates symlinks whose stored target is **relative to the link's own
location**, so a link committed on one machine keeps resolving in every other checkout of the same repository — at any
absolute path, on any host, on any OS.

The defect it exists to prevent (forensic, consuming-project commit `cc622528`): a registration script computed an
**absolute** directory and ran `ln -sf "$abs_dir" "$link"`, baking the **authoring host's path** into a tracked link. A
link generated on macOS against an external volume (`/Volumes/T7/…`) had **never once** resolved in a Linux checkout of
the very same repository. Anything that stores an absolute path in a tracked link is a machine-specific artifact
masquerading as shared state.

**This is a library, not a program.** Sourcing it defines two functions and returns.

## Prerequisites

- **POSIX shell** plus `dirname`, `basename`, `ln`, `rm`, `mkdir`. Nothing else.
- Deliberately **no** `realpath --relative-to`: that is GNU coreutils only, BSD/macOS `realpath` lacks it, and the
  forensic case above proves these scripts genuinely run on macOS. The relative-path computation is pure POSIX
  (dirname + parameter expansion) — no python, no perl, no GNU-only flags.
- Permissions: write access to the link's parent directory (it is created if missing).
- No env vars are read.

## Public API

| Function | Behaviour |
| --- | --- |
| `hc_relpath <target-abs> <from-dir-abs>` | Echoes the path of `<target-abs>` expressed relative to `<from-dir-abs>`. Both arguments **must be absolute**. Echoes `.` when they are equal. **Pure** — no side effects |
| `hc_want_relative <target> <link>` | Echoes the **exact text `hc_ln_relative` would store** in `<link>`, writing nothing. This is the single definition of "what should this link's target say?", so a caller can ask *is the link already correct?* by comparing the stored text to this value instead of re-deriving the relative-path rule (a second copy of which is how CON-655 SC-01 happened). Returns `0` for a relative text, `3` for the honest absolute fallback, `2` when the link parent or the target parent does not exist yet |
| `hc_ln_relative <target> <link>` | Replaces `<link>` with a symlink to `<target>`, storing a **relative** target whenever the two share a real common ancestor. Creates the link's parent directory. Returns `0` on success, non-zero on failure. **Silent on success**; prints a `WARN` to stderr when it must fall back. **Idempotent by construction**: it stores exactly `hc_want_relative`, so a second call stores the same bytes |

## Usage examples

```bash
# Source it, then call
. "$const_root/scripts/portable_symlink_lib.sh"
hc_ln_relative /repo/constitution/skills/foo /repo/.claude/skills/foo

# The stored target is relative — this is the whole point
readlink /repo/.claude/skills/foo
# → ../../constitution/skills/foo

# Pure path computation, no filesystem changes
hc_relpath /repo/a/b/c /repo/a
# → b/c
hc_relpath /repo/a /repo/a
# → .
hc_relpath /srv/data /srv/checkouts/thing
# → ../data
```

There is **no `--help`** — it is a library.

## Exit codes

No process-level exit (the file never exits). Per function:

| Function | Result |
| --- | --- |
| `hc_relpath` | Always succeeds for valid absolute inputs; prints `.` for equal paths |
| `hc_ln_relative` | `0` on success; non-zero when the parent directory cannot be created, or when the link directory or the target's parent does not resolve |

Note that `hc_ln_relative` **still returns `ln`'s status** on the absolute-fallback path — a successful fallback returns
`0` even though the result is not relocation-proof. The `WARN` is the only signal that the guarantee was not met, so a
caller that cares must read stderr.

## Edge cases

- **No shared root deeper than `/`.** When the two paths share no ancestor other than `/`, no relative expression can
  survive relocation. Rather than pretend, the library **says so** and emits an absolute link:

  ```text
  [portable-symlink] WARN: /srv/a and /mnt/b share no common root — storing an ABSOLUTE target (not relocation-proof)
  ```

  This is the §11.4.6 honest-fallback contract: the guarantee is reported, never silently overclaimed.
- **A target whose parent does not exist** → `WARN: target parent does not exist: <path>` on stderr and a non-zero
  return. It does **not** create the target.
- **A link directory that cannot be `cd`ed into** → non-zero return, before the link is touched.
- **Both sides are normalised physically and identically** (`cd … && pwd`), so the computed relative path is sound even
  when an ancestor of either path is itself a symlink.
- **An existing `<link>` is removed first** (`rm -f`) and then recreated. It does not append, does not check what was
  there, and does not distinguish a file from a directory — passing a directory as `<link>` will fail at `ln`, with
  `rm -f` refusing to remove a directory.
- **`hc_relpath` strips a trailing slash** from both arguments before walking, and treats an empty argument as `/`.
- **The link's parent directory is created** (`mkdir -p`) before the link, so callers do not have to pre-create the
  tree.
- **No `set -e`-hostile constructs**: the functions use `[ … ] && …` checks and explicit `return`, so a caller with
  `set -e` gets a clean non-zero rather than a silent abort.

## Internal behaviour

`hc_relpath`:

1. Strip trailing slashes from both arguments; empty ⇒ `/`.
2. Walk `_hc_f` **upward** until it is an ancestor of (or equal to) `_hc_t`, accumulating one `../` per level popped.
   The ancestor test is `[ "${_hc_t#"$_hc_common"/}" = "$_hc_t" ]` — a pure parameter expansion, no `realpath`.
3. Compute the remainder of the target below the common ancestor (empty when equal; the part after `/` when the common
   ancestor is `/`).
4. Concatenate `../`-prefix + remainder, strip a trailing `/`, and print `.` when empty.

`hc_want_relative` is the factored-out middle of `hc_ln_relative` (step 2–3 below): it performs the same
normalisation and the same first-segment comparison, then either echoes the `hc_relpath` result (`0`) or the
absolute target (`3`). `hc_ln_relative` calls it and writes whatever it returns, so the two can never disagree —
and callers that need to compare an EXISTING link's stored text (the authority's idempotence test, the
delegating installer's read-only verification, gate `CM-TRACKED-SYMLINK-NOT-ABSOLUTE`'s portability check) get
the same answer the writer would produce.

`hc_ln_relative`:

1. `mkdir -p` the link's parent directory.
2. `hc_want_relative` — which resolves the link directory and the target's **parent** physically with `cd … && pwd`;
   the target itself is `parent + basename` (so a symlink leaf is not followed, which is what a caller redeploying a
   link expects).
3. On its `3` (absolute fallback) result: print the `WARN`, `rm -f` the link, `ln -s` the absolute target, return
   `ln`'s status. On `2`: print the "target parent does not exist" WARN and return 1.
4. Otherwise: `rm -f`, `ln -s` the relative path `hc_want_relative` echoed.

## Related scripts

- `scripts/helix_code_home.sh`, `scripts/helix_work_dir.sh` and the installer/registration scripts that create tracked
  links into a consuming project — the intended consumers.
- `scripts/portable_symlink_lib.sh`'s own consumers are discovered by grepping for `hc_ln_relative` /
  `hc_relpath`:

  ```bash
  grep -rln 'hc_ln_relative\|hc_relpath' scripts/ | head
  ```

- §11.4.111 (bind by stable relative identity, never by a host-specific absolute path), §11.4.28 (project-agnostic),
  §11.4.6 (honest fallback), §11.4.115.

## Last verified

2026-12-04 — `bash -n` and `sh -n` clean; the **pure** function was executed for real (it has no side effects), and the
mutating one was not:

```bash
$ bash -n scripts/portable_symlink_lib.sh && echo PARSE-OK
PARSE-OK

$ bash -c '. scripts/portable_symlink_lib.sh; hc_relpath /repo/a/b/c /repo/a; hc_relpath /repo/a /repo/a; hc_relpath /srv/data /srv/checkouts/thing'
b/c
.
../data
```

`hc_ln_relative` was **not** executed in this pass because it removes and recreates a filesystem entry. To verify it
safely, use a scratch directory:

```bash
d="$(mktemp -d)"
mkdir -p "$d/real" && touch "$d/real/f"
bash -c '. scripts/portable_symlink_lib.sh; hc_ln_relative "$1/real/f" "$1/link/f"' _ "$d"
readlink "$d/link/f"        # → ../real/f   (relative, relocation-proof)
rm -rf "${d:?}"
```
