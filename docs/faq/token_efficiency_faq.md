# Token Efficiency FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about `scripts/token_efficiency/`, each tied to the function or anchor that settles it — including the two places where the header comments overstate what the code does. |
| Authority | The shell source governs. §11.4.141 (measures M4–M7), §11.4.198(B) (always-on token discipline), §11.4.67, §11.4.287, §11.4.252 (dangerous combinations), §11.4.6. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Concepts](#concepts)
  - [Is there a CLI, or only sourced functions?](#is-there-a-cli-or-only-sourced-functions)
  - [Which function should I reach for first?](#which-function-should-i-reach-for-first)
  - [Do these libraries implement §11.4.141?](#do-these-libraries-implement-114141)
  - [Is `context_compactor.sh` the compaction implementation?](#is-context_compactorsh-the-compaction-implementation)
  - [Is the `set -euo pipefail` in each file going to break my script?](#is-the-set--euo-pipefail-in-each-file-going-to-break-my-script)
- [Scoped reads](#scoped-reads)
  - [`sr_grep_then_read` printed nothing. Did it fail?](#sr_grep_then_read-printed-nothing-did-it-fail)
  - [Can I use a regex in `sr_grep_then_read`?](#can-i-use-a-regex-in-sr_grep_then_read)
  - [Why does `sr_section_read` stop at a sub-heading?](#why-does-sr_section_read-stop-at-a-sub-heading)
  - [Is `sr_section_read` safe with a heading that appears twice?](#is-sr_section_read-safe-with-a-heading-that-appears-twice)
- [Caching](#caching)
  - [What is the TTL for `sr_cached_result`?](#what-is-the-ttl-for-sr_cached_result)
  - [Why is the cache under `/tmp`?](#why-is-the-cache-under-tmp)
  - [Two files both named `notes.md` — do they share a cache entry?](#two-files-both-named-notesmd-do-they-share-a-cache-entry)
  - [I edited the file and the cached grep is stale.](#i-edited-the-file-and-the-cached-grep-is-stale)
  - [`sr_cached_result` cached an empty result and now reports success.](#sr_cached_result-cached-an-empty-result-and-now-reports-success)
  - [Is the cache clearing dangerous?](#is-the-cache-clearing-dangerous)
  - [Is `sr_cached_result` safe with any command?](#is-sr_cached_result-safe-with-any-command)
- [Compaction](#compaction)
  - [`cc_should_compact` always says no. Why?](#cc_should_compact-always-says-no-why)
  - [Does `cc_prune_stale_results` prune anything?](#does-cc_prune_stale_results-prune-anything)
  - [Does `cc_summarize_old_thinking` summarise anything?](#does-cc_summarize_old_thinking-summarise-anything)
  - [Why is `cc_preserve_governance` an empty function?](#why-is-cc_preserve_governance-an-empty-function)
  - [Can I use the `cc_*` group as evidence that compaction happened?](#can-i-use-the-cc_-group-as-evidence-that-compaction-happened)
- [Loading and side effects](#loading-and-side-effects)
  - [Is sourcing idempotent?](#is-sourcing-idempotent)
  - [Does sourcing create files?](#does-sourcing-create-files)
  - [What happens on a system without GNU `stat`?](#what-happens-on-a-system-without-gnu-stat)
- [Claims and evidence](#claims-and-evidence)
  - [Can I claim a token saving because I use these libraries?](#can-i-claim-a-token-saving-because-i-use-these-libraries)
  - [Is a smaller prompt the same as a cheaper run?](#is-a-smaller-prompt-the-same-as-a-cheaper-run)
  - [Does `te_batch_read` count as reading the files?](#does-te_batch_read-count-as-reading-the-files)
  - [Are these libraries gated?](#are-these-libraries-gated)
- [What these libraries do *not* do](#what-these-libraries-do-not-do)
  - [Do they reduce the size of a model's context window?](#do-they-reduce-the-size-of-a-models-context-window)
  - [Do they deduplicate or summarise prior tool output?](#do-they-deduplicate-or-summarise-prior-tool-output)
  - [Do they replace the code-graph tooling?](#do-they-replace-the-code-graph-tooling)
  - [Do they work outside bash?](#do-they-work-outside-bash)


Related: [token efficiency manual](../manuals/token_efficiency_manual.md) · [token efficiency guide](../guides/token_efficiency_guide.md)

## Contents

- [Concepts](#concepts)
- [Scoped reads](#scoped-reads)
- [Caching](#caching)
- [Compaction](#compaction)
- [Loading and side effects](#loading-and-side-effects)
- [Claims and evidence](#claims-and-evidence)
- [What these libraries do *not* do](#what-these-libraries-do-not-do)

## Concepts

### Is there a CLI, or only sourced functions?

Only sourced functions. Twelve public ones across three files, no entry point, no `--help`, no exit-code
contract. If you want a command line you are writing one on top.

### Which function should I reach for first?

For "where is X in this file", `sr_grep_then_read`. For "which of these files is worth opening",
`te_batch_read`. For "read this section of a document", `sr_section_read`. For "who calls this", none
of them — use the code-graph tooling, which answers a structural question directly instead of
approximating it with text search.

### Do these libraries implement §11.4.141?

They implement four of its measures — M4 retrieval-first, M5 output reduction, M6 tool-call
efficiency, M7 compaction signals. §11.4.141 itself is a discipline that binds every read and every
dispatch; the libraries are the mechanism, not the obligation.

### Is `context_compactor.sh` the compaction implementation?

No, and this is the most common misreading of the directory. The file's summary line says it "prunes
stale tool-results and old thinking from long sessions", but measured function by function, **nothing
in it modifies a context**: `cc_prune_stale_results` and `cc_summarize_old_thinking` print a sentence
and return. What exists is a threshold predicate over caller-supplied counters plus a shared
vocabulary. See [manual §5](../manuals/token_efficiency_manual.md#5-context_compactorsh--compaction-advisory-114141-m7).

### Is the `set -euo pipefail` in each file going to break my script?

Possibly. It is a *sourced* library, so the option change applies to your shell. If you tolerate
non-zero commands anywhere after sourcing, set your own options explicitly after the source line.

## Scoped reads

### `sr_grep_then_read` printed nothing. Did it fail?

Not necessarily. A missing file writes `[scoped_read] File not found: <path>` to **stderr** and
returns `1`; a pattern with no match prints nothing and returns `0`. So a silent run with exit 0 is
"no match". Check the file exists before concluding anything about the pattern.

### Can I use a regex in `sr_grep_then_read`?

Yes — the pattern goes to `grep -n`, so it is an extended-or-basic regex as `grep` decides, not a
literal string. Anchor it (`'^## Cache'`) when a literal would over-match.

### Why does `sr_section_read` stop at a sub-heading?

Because the boundary it looks for is the next line matching `^#{1,6} ` — any level. A `###` ends a
`##` section. That is precise and predictable, but it means a "section including its subsections" is
not one call.

### Is `sr_section_read` safe with a heading that appears twice?

It takes the **first** match and reads to the next heading. If a document repeats a heading, you get
the first occurrence only.

## Caching

### What is the TTL for `sr_cached_result`?

Five minutes, fixed at 300 seconds in the source. It is not configurable per call — unlike
`te_cached_grep`, which takes a TTL argument.

### Why is the cache under `/tmp`?

`${TMPDIR:-/tmp}` is the documented default. It means caches do not survive a reboot and are not
shared between machines — which is the intent, but also means a "cached" result is not a durable
asset.

### Two files both named `notes.md` — do they share a cache entry?

Yes, for `te_cached_grep`. The key is `md5("<pattern>_<file>")` where `<file>` is the path string you
passed, so `a/notes.md` and `b/notes.md` are distinct, but if you pass the same relative string from
two directories they collide. Pass full paths.

### I edited the file and the cached grep is stale.

Expected within the TTL: the key contains no mtime and no content hash. Use a short TTL while you
iterate, or skip the cache entirely for a file you are actively editing.

### `sr_cached_result` cached an empty result and now reports success.

Yes — the function runs its command with `2>/dev/null` and caches stdout unconditionally, so a failing
command produces an empty cached value that replays as a successful empty answer for five minutes.
Check the symptom by clearing the cache and re-running without it.

### Is the cache clearing dangerous?

Potentially, and it is recorded here rather than silently fixed. `sr_clear_cache` and
`te_clear_cache` both run `rm -rf "$VAR"` with a **bare** expansion of a cache-directory variable,
where §11.4.287(C)(1) requires `"${VAR:?}"`, and they do not route through `safe_rm_rf`
(§11.4.287(B)). With the defaults the value is a fixed path under `${TMPDIR:-/tmp}`, so the risk is
latent. A caller who overrides the variable with an empty string before calling would pass `rm -rf ""`
(no-op) — but any code path that could set it to `/` would be destructive. Defensive pattern: assign
`"${MY_CACHE:?}"` yourself, or delete the directory directly.

### Is `sr_cached_result` safe with any command?

No. It `eval`s its argument, which is a shell-and-untrusted-input combination — the shape §11.4.252
tells you to fail closed on. Use it only with a command you authored literally. Never build the string
from file content, tool output, or a variable a user or a model controls.

## Compaction

### `cc_should_compact` always says no. Why?

Because it compares `CC_CURRENT_TURN` (default `0`) against the threshold (default `50`). A harness
that never exports the counter leaves it at 0, so the predicate is permanently false. That is a
green signal that means nothing — export the counter or do not call it.

### Does `cc_prune_stale_results` prune anything?

No. It computes `current_turn - max_age` and, when positive, prints `Prune results before turn <n>`.
The pruning is yours.

### Does `cc_summarize_old_thinking` summarise anything?

No. It prints the fixed sentence `Old thinking blocks summarized to key decisions only`. Nothing is
summarised, and a report that cites it as summarisation is wrong.

### Why is `cc_preserve_governance` an empty function?

Because the invariant it names — the governance prefix is never touched, since it is the prompt-cache
breakpoint and must stay byte-stable — is best implemented by not acting. The function exists so the
rule is greppable in code. That is the one `cc_*` function whose body is exactly right.

### Can I use the `cc_*` group as evidence that compaction happened?

No. It provides a predicate and a vocabulary. Evidence of compaction is a before/after context state
with machine-captured numbers (§11.4.262), not a printed sentence.

## Loading and side effects

### Is sourcing idempotent?

Yes at the function level — each file guards itself with `_SCOPED_READ_LOADED`, `_TE_LIB_LOADED` or
`_CC_LOADED`, so a second source is a no-op.

### Does sourcing create files?

It creates its cache directory under `${TMPDIR:-/tmp}` with `mkdir -p … || true`. So sourcing is not
side-effect free, though on a read-only `TMPDIR` it degrades to a library that cannot cache rather
than failing outright.

### What happens on a system without GNU `stat`?

Age is computed from `stat -c %Y`. Where that is unavailable the fallback mtime is `0`, which makes
every cache entry look infinitely old: the caches become a miss-loop. Correctness is preserved;
performance is not.

## Claims and evidence

### Can I claim a token saving because I use these libraries?

Not on that basis. A saving claim needs a before/after harness over an identical workload with
provider-reported usage, and both arms must answer correctly — see
[task 7](../guides/token_efficiency_guide.md#task-7--prove-a-token-saving-instead-of-asserting-one).
Using the retrieval path lets you claim you used the retrieval path.

### Is a smaller prompt the same as a cheaper run?

No. Cached input, reasoning tokens, retries and output length all move the bill independently of
prompt size. Only the provider's own usage numbers settle it.

### Does `te_batch_read` count as reading the files?

It reports line and byte counts. It never prints content. If you need text, you still have to read.

### Are these libraries gated?

No. No `CM-*` token, no exit-code contract, no evidence directory. Enforcement lives in the gate
system; these are helpers, and a green helper run proves nothing about the repository.

## What these libraries do *not* do

### Do they reduce the size of a model's context window?

No. They reduce how many bytes you choose to put in it. Context assembly and truncation are the
harness's job.

### Do they deduplicate or summarise prior tool output?

No. Nothing in this directory holds conversation state.

### Do they replace the code-graph tooling?

No, and for structural questions they are the wrong tool. Retrieval-first text search is cheaper than
a full read; a graph query is cheaper still than a well-aimed set of greps. Use the cheapest thing
that answers the actual question.

### Do they work outside bash?

They are POSIX-ish bash with GNU-specific `stat`. Under `sh`, `dash` or a non-GNU userland, expect the
cache-ageing degradation described above and treat the libraries as unverified — **UNCONFIRMED:** no
non-bash shell has been exercised against these files in this repository.
