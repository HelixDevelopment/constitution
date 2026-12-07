# Token Efficiency Manual — `sr_*`, `te_*` and `cc_*` (`scripts/token_efficiency/`)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Reference for the three sourced libraries behind §11.4.141's token discipline: the twelve public shell functions, what each actually does, their caches and TTLs, and — importantly — the three `cc_*` functions that advise rather than act. |
| Authority | The shell source governs. §11.4.141 (token efficiency, measures M4/M5/M6/M7), §11.4.198(B) (heavy token-optimization as an always-on default), §11.4.67 (shell instrument discipline), §11.4.287 (destructive-path hygiene), §11.4.18 (script documentation). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). The libraries are project-agnostic: they read the paths you pass and keep their caches under `${TMPDIR:-/tmp}`. |
| Measured | 2026-12-04, read from the three scripts at the revision of this document. Function signatures, defaults, cache TTLs and cache directories are quoted from the source, not recalled. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What these three files are](#1-what-these-three-files-are)
- [2. How to load them](#2-how-to-load-them)
- [3. `scoped_read.sh` — retrieval first (§11.4.141 M4)](#3-scoped_readsh-retrieval-first-114141-m4)
  - [`sr_grep_then_read <pattern> <file> \[context_lines\]`](#sr_grep_then_read-pattern-file-context_lines)
  - [`sr_section_read <heading> <file>`](#sr_section_read-heading-file)
  - [`sr_cached_result <key> <command>`](#sr_cached_result-key-command)
  - [`sr_clear_cache`](#sr_clear_cache)
- [4. `token_efficiency_lib.sh` — output reduction (§11.4.141 M5+M6)](#4-token_efficiency_libsh-output-reduction-114141-m5m6)
  - [`te_status_line <message>`](#te_status_line-message)
  - [`te_batch_read <file> \[file2\] ...`](#te_batch_read-file-file2-)
  - [`te_cached_grep <pattern> <file> \[cache_ttl_seconds\]`](#te_cached_grep-pattern-file-cache_ttl_seconds)
  - [`te_clear_cache`](#te_clear_cache)
- [5. `context_compactor.sh` — compaction, advisory (§11.4.141 M7)](#5-context_compactorsh-compaction-advisory-114141-m7)
- [6. Caches and their lifetimes](#6-caches-and-their-lifetimes)
- [7. What "token efficiency" is measured against](#7-what-token-efficiency-is-measured-against)
- [8. Honest limits](#8-honest-limits)


Related: [token efficiency guide](../guides/token_efficiency_guide.md) · [token efficiency FAQ](../faq/token_efficiency_faq.md) · per-script companions: [`scoped_read.sh`](../scripts/scoped_read.md) · [`token_efficiency_lib.sh`](../scripts/token_efficiency_lib.md) · [`context_compactor.sh`](../scripts/context_compactor.md)

## Contents

- [1. What these three files are](#1-what-these-three-files-are)
- [2. How to load them](#2-how-to-load-them)
- [3. `scoped_read.sh` — retrieval first (§11.4.141 M4)](#3-scoped_readsh--retrieval-first-114141-m4)
- [4. `token_efficiency_lib.sh` — output reduction (§11.4.141 M5+M6)](#4-token_efficiency_libsh--output-reduction-114141-m5m6)
- [5. `context_compactor.sh` — compaction, advisory (§11.4.141 M7)](#5-context_compactorsh--compaction-advisory-114141-m7)
- [6. Caches and their lifetimes](#6-caches-and-their-lifetimes)
- [7. What "token efficiency" is measured against](#7-what-token-efficiency-is-measured-against)
- [8. Honest limits](#8-honest-limits)

## 1. What these three files are

Three **sourced** libraries, no entry point, no CLI, no `--help`. They exist so that an agent (or a
script) has a cheaper move than "read the whole file" and a cheaper move than "say it again".

| File | §11.4.141 measure | Namespace | What it is for |
| --- | --- | --- | --- |
| `scoped_read.sh` | M4 | `sr_` | Retrieval-first: grep a file, then read only the matching lines |
| `token_efficiency_lib.sh` | M5 + M6 | `te_` | Terse status lines, one-call batch summaries, cached grep |
| `context_compactor.sh` | M7 | `cc_` | Compaction signals — **advisory**, see [§5](#5-context_compactorsh--compaction-advisory-114141-m7) |

One distinction matters more than any other in this manual: **the first two libraries act; the third
one mostly reports.** `sr_grep_then_read` really executes a grep and really prints lines.
`cc_prune_stale_results` really does nothing except print a sentence about pruning. Treating the
`cc_*` group as if it pruned a context would be a bluff, and [§5](#5-context_compactorsh--compaction-advisory-114141-m7)
says which of them do what, function by function.

Each file carries a §11.4.18 companion at `docs/scripts/`, which documents that one script on its own
terms. This manual is the cross-script reference; the companions are the per-script detail.

## 2. How to load them

```bash
source submodules/constitution/scripts/token_efficiency/scoped_read.sh
source submodules/constitution/scripts/token_efficiency/token_efficiency_lib.sh
source submodules/constitution/scripts/token_efficiency/context_compactor.sh
```

Three loading facts every caller must know:

1. **Each file is re-source safe.** A guard variable (`_SCOPED_READ_LOADED`, `_TE_LIB_LOADED`,
   `_CC_LOADED`) short-circuits a second source, so sourcing the same file twice is a no-op rather
   than a redefinition.
2. **Each file runs `set -euo pipefail` at source time, and that changes the caller's shell.** This is
   a sourced library, so the option change propagates outward. If your script deliberately tolerates
   a non-zero command, source first and re-set your own options afterwards; do not assume the library
   restores them.
3. **Each file creates its cache directory at source time** under `${TMPDIR:-/tmp}` (see
   [§6](#6-caches-and-their-lifetimes)). Sourcing is therefore never entirely side-effect free.

## 3. `scoped_read.sh` — retrieval first (§11.4.141 M4)

Four public functions. The first two are the ones that earn their keep.

### `sr_grep_then_read <pattern> <file> [context_lines]`

Greps `<file>` for `<pattern>`, takes the matching line numbers, and prints each match with
`context_lines` lines of context (default `3`, clamped to line 1 at the top of the file).
Separates each hit's block with a `---` line.

- A missing file prints `[scoped_read] File not found: <file>` on **stderr** and returns `1`.
- No match prints nothing and returns `0`. A silent `0` here means "no match", not "not found" — the
  two are distinguishable by the stderr line, and a caller that needs to tell them apart must check
  stderr or test `-f` first.

That is the whole M4 idea: for "where is X in this 2000-line file", the grep-plus-context answer is a
few dozen lines, and the full read is 2000.

### `sr_section_read <heading> <file>`

Prints from the first line matching `<heading>` up to — but not including — the **next Markdown
heading at any level** (`^#{1,6} `). If no following heading exists, it prints to end of file.

Two consequences worth stating because they surprise people:

- the heading argument is a **grep pattern**, not a literal string, so `sr_section_read '^## Cache'
  notes.md` is both possible and more precise than `sr_section_read 'Cache' notes.md`;
- only the **same-level-or-any-level** boundary is used — a `###` sub-heading ends a `##` section. If
  you want a section including its subsections, this function is not the tool.

A missing file behaves as in `sr_grep_then_read` (stderr, return `1`); a heading that matches nothing
returns `0` and prints nothing.

### `sr_cached_result <key> <command>`

Runs `<command>` through `eval`, caches stdout under the key, and replays the cache for 5 minutes
(300 seconds). The cache file is `${TMPDIR:-/tmp}/scoped_read_cache/<key>`.

This is the one function in the whole directory with a **security-relevant shape**: an `eval` of a
string argument is a shell-and-untrusted-input combination, which §11.4.252 tells you to fail closed
on. Use it with a literal command you wrote, never with a string assembled from file content, tool
output or anything else you did not author. See [§8](#8-honest-limits).

Note also that `2>/dev/null` inside the function discards the command's stderr, so a failing command
caches an empty result and looks successful on replay.

### `sr_clear_cache`

Empties `_SR_CACHE_DIR` and recreates it. Implemented as `rm -rf "$_SR_CACHE_DIR"` with a bare
expansion of a variable, which §11.4.287(C)(1) says should be `"${_SR_CACHE_DIR:?}"`. The variable is
assigned a fixed default at source time so the risk is latent rather than live, but a caller who
overrides `_SR_CACHE_DIR` with an empty value before calling this would delete `/`. Recorded as a
defect in [the FAQ](../faq/token_efficiency_faq.md#is-the-cache-clearing-dangerous) rather than
silently fixed here.

## 4. `token_efficiency_lib.sh` — output reduction (§11.4.141 M5+M6)

Four public functions, all mechanical and safe.

### `te_status_line <message>`

Prints `[HH:MM:SS] <message>` with the time in **UTC**. It does not truncate, reflow, or read any
state — the terseness is the caller's job. The intent (M5) is that a progress line is a delta, not a
restatement of the governance prefix.

### `te_batch_read <file> [file2] ...`

One call that summarises N files instead of N reads: for each path, `<file>: <lines>L <bytes>B`, then
a `---` separator and `Total: <lines>L <bytes>B`. A missing path prints `<file>: NOT_FOUND` and
contributes zero to the totals.

This is a **summary**, not a read: you get sizes, never content. It is the right first call when you
do not yet know which file is worth reading, and the wrong call if you need the text.

### `te_cached_grep <pattern> <file> [cache_ttl_seconds]`

Greps `<file>` for `<pattern>` and caches the output, keyed by the MD5 of `"<pattern>_<file>"`, for
`cache_ttl_seconds` (default `300`). Cache lives in `${TMPDIR:-/tmp}/token_efficiency_cache/`.

Two properties to keep in mind: the cache key is `pattern + "_" + file`, so two different patterns
cannot collide but two different **files with the same name in different directories can**; and
`|| true` around the grep means a non-matching pattern caches an empty string and replays it as an
empty result — correct, but indistinguishable from a pattern that errored.

### `te_clear_cache`

Empties `_TE_CACHE_DIR` and recreates it. Same bare-expansion shape as `sr_clear_cache`, same
recorded defect.

## 5. `context_compactor.sh` — compaction, advisory (§11.4.141 M7)

**This is the section to read carefully, because the header comment overstates what the file does.**
The file's own summary line says it "prunes stale tool-results and old thinking from long sessions".
Measured function by function, only the reporting functions compute anything, and **nothing here
modifies a context**. Here is the honest inventory:

| Function | What it actually does |
| --- | --- |
| `cc_should_compact [threshold_turns]` | Compares the environment variable `CC_CURRENT_TURN` (default `0`) against `threshold_turns` (default `50`). Returns `0` when `current_turn > threshold`, else `1`. It reads no context and measures no tokens |
| `cc_prune_stale_results [max_age_turns]` | Computes `current_turn - max_age` from the same environment variables and **prints** `Prune results before turn <n>` when that is positive. It prunes nothing |
| `cc_summarize_old_thinking` | Prints the fixed sentence `Old thinking blocks summarized to key decisions only`. It summarises nothing |
| `cc_preserve_governance` | A documented **invariant**, implemented as the no-op `:`. It exists so a caller can state the invariant in code. It touches nothing — which is the correct behaviour: the governance prefix is the cache breakpoint and must stay byte-stable |
| `cc_get_context_stats` | Prints `Turn: <n>, Tool results: <n>` from `CC_CURRENT_TURN` and `CC_TOOL_RESULTS` |

So: the `cc_*` group is a **signalling API**. A harness that knows its own turn count and tool-result
count can export them, call `cc_should_compact`, and act. The library gives that harness a shared
vocabulary and a shared threshold convention; it does not implement compaction.

`cc_preserve_governance` is the exception that is *exactly* right as written: an invariant that must
hold by not acting is best expressed as code that does not act, and putting it here means a reader
can grep for the rule.

## 6. Caches and their lifetimes

| Library | Variable | Directory | TTL | Key |
| --- | --- | --- | --- | --- |
| `scoped_read.sh` | `_SR_CACHE_DIR` | `${TMPDIR:-/tmp}/scoped_read_cache` | 300 s, fixed | caller-supplied `<key>` |
| `token_efficiency_lib.sh` | `_TE_CACHE_DIR` | `${TMPDIR:-/tmp}/token_efficiency_cache` | per call, default 300 s | `md5("<pattern>_<file>")` |
| `context_compactor.sh` | — | — | — | no cache |

Both directories are created with `mkdir -p … || true` at source time, so a read-only `TMPDIR`
degrades to a library that still loads but cannot cache. Nothing purges a cache except the explicit
`*_clear_cache` calls; entries simply stop being fresh and are overwritten on the next call with the
same key.

Age is computed from `stat -c %Y`, which is GNU-specific. On a platform without it the fallback is
mtime `0`, which makes every entry look infinitely old — a silent cache miss loop rather than an
error.

## 7. What "token efficiency" is measured against

These libraries are the *mechanism* of §11.4.141; the *claim* they support is measured elsewhere and
must be, or it is a bluff. The rule is that a token-reduction claim needs a before/after harness over
an identical workload with provider-reported usage, not an assertion that a smaller prompt felt
cheaper (§11.4.141; and for the decision-layer arm, §11.4.283). Using `te_batch_read` and
`sr_grep_then_read` does not by itself let you claim an efficiency gain — it lets you claim you used
the retrieval path.

## 8. Honest limits

1. **`set -euo pipefail` leaks into the sourcing shell.** Documented above; it is a real behavioural
   change to your script, and the libraries do not restore your options.
2. **`sr_cached_result` evals a string.** A shell-and-untrusted-input combination (§11.4.252). Use it
   only with commands you authored as literals. Separately, its `2>/dev/null` hides failures and its
   cache makes a failed command look successful for five minutes.
3. **`sr_clear_cache` and `te_clear_cache` expand a cache variable unguarded.** `rm -rf "$VAR"` rather
   than `rm -rf "${VAR:?}"` (§11.4.287(C)(1)), and neither routes through `safe_rm_rf` (§11.4.287(B)).
   Latent with the defaults; dangerous if a caller empties the variable.
4. **`te_cached_grep` keys on the file's path string, not its content.** Two files named `notes.md`
   in different directories share a cache entry for the same pattern. Overwriting a file within the
   TTL also returns the stale grep, because the key does not include mtime or content hash.
5. **The `cc_*` group does not compact anything.** Already stated, repeated because it is the single
   most likely misreading of this directory. A doc or a report that says "compaction is implemented
   by `context_compactor.sh`" is wrong; what exists is a threshold predicate over caller-supplied
   counters.
6. **`cc_should_compact` can only be as true as its inputs.** With the defaults (`CC_CURRENT_TURN`
   unset, threshold `50`) it returns "do not compact" for ever. A harness that never exports the
   counters gets a permanently green signal that means nothing.
7. **Nothing here is a gate.** No `CM-*` token, no exit-code contract, no evidence directory. These
   are helpers; the enforcement lives in the gate system and in the review discipline.
8. **`stat -c %Y` is GNU-only.** On BSD/macOS both cache TTLs degrade to "always stale", which is a
   correctness-preserving degradation and a performance loss — not a silent wrong answer, but not
   what the header promises either.
