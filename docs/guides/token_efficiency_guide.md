# Token Efficiency Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | The jobs people actually do with `scripts/token_efficiency/`: replace a full-file read with a scoped one, pick a file worth reading from a batch, cache an expensive grep, express a compaction threshold honestly, and prove a saving instead of asserting one. |
| Authority | The shell source governs; this guide is organised by task. Read [the manual](../manuals/token_efficiency_manual.md) once for the model, then work from here. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Task 1 — Replace a full-file read with a scoped one](#task-1-replace-a-full-file-read-with-a-scoped-one)
- [Task 2 — Read one section of a long document](#task-2-read-one-section-of-a-long-document)
- [Task 3 — Pick which file is worth reading](#task-3-pick-which-file-is-worth-reading)
- [Task 4 — Stop re-running the same grep](#task-4-stop-re-running-the-same-grep)
- [Task 5 — Emit a progress line that is a delta](#task-5-emit-a-progress-line-that-is-a-delta)
- [Task 6 — Express a compaction threshold without pretending to compact](#task-6-express-a-compaction-threshold-without-pretending-to-compact)
- [Task 7 — Prove a token saving instead of asserting one](#task-7-prove-a-token-saving-instead-of-asserting-one)
- [Task 8 — Load the libraries without breaking your script](#task-8-load-the-libraries-without-breaking-your-script)
- [Task 9 — Clear a cache safely](#task-9-clear-a-cache-safely)


Related: [token efficiency manual](../manuals/token_efficiency_manual.md) · [token efficiency FAQ](../faq/token_efficiency_faq.md) · [codegraph manual](../manuals/codegraph_tooling_manual.md) (a cheaper first move than grep for structural questions)

## Contents

- [Task 1 — Replace a full-file read with a scoped one](#task-1--replace-a-full-file-read-with-a-scoped-one)
- [Task 2 — Read one section of a long document](#task-2--read-one-section-of-a-long-document)
- [Task 3 — Pick which file is worth reading](#task-3--pick-which-file-is-worth-reading)
- [Task 4 — Stop re-running the same grep](#task-4--stop-re-running-the-same-grep)
- [Task 5 — Emit a progress line that is a delta](#task-5--emit-a-progress-line-that-is-a-delta)
- [Task 6 — Express a compaction threshold without pretending to compact](#task-6--express-a-compaction-threshold-without-pretending-to-compact)
- [Task 7 — Prove a token saving instead of asserting one](#task-7--prove-a-token-saving-instead-of-asserting-one)
- [Task 8 — Load the libraries without breaking your script](#task-8--load-the-libraries-without-breaking-your-script)
- [Task 9 — Clear a cache safely](#task-9--clear-a-cache-safely)

---

## Task 1 — Replace a full-file read with a scoped one

The common expensive move is "open the file and look for X". The cheap move is the same answer in a
few dozen lines:

```bash
source submodules/constitution/scripts/token_efficiency/scoped_read.sh

# where is the retry budget configured, with 6 lines of context each side?
sr_grep_then_read 'RETRY_BUDGET' scripts/release/release_all.sh 6
```

Output is each hit with its context, blocks separated by `---`. That is the whole substitution: for
"where is X", grep-plus-context answers in a fraction of the tokens and with the line numbers
attached.

Three habits that keep it honest:

- **Widen the context, do not read the file.** If 3 lines were not enough, re-run with 12. Only read
  the whole file when the question is genuinely about the whole file.
- **Distinguish "no match" from "no file".** A missing file writes
  `[scoped_read] File not found: <path>` to stderr and returns 1; no match returns 0 and prints
  nothing. Do not treat an empty result as proof the file is missing.
- **For structural questions, do not grep at all.** "Who calls this function" and "where is this
  defined" are cheaper through the code-graph tooling than through any number of greps.

## Task 2 — Read one section of a long document

```bash
# everything under the "## Cache invalidation" heading, to the next heading of any level
sr_section_read '^## Cache invalidation' docs/architecture.md
```

Two facts to plan around:

- the argument is a **grep pattern**, not a literal — `^## Cache` is more precise than `Cache`, which
  would match the first mention anywhere in the file;
- the section ends at the next heading **of any level**, so a `###` sub-heading terminates a `##`
  section. If the content you want includes its subsections, read each one, or fall back to a
  line-ranged read with the editor tool.

## Task 3 — Pick which file is worth reading

When you have a directory of candidates and no idea which matters, get sizes before content:

```bash
source submodules/constitution/scripts/token_efficiency/token_efficiency_lib.sh

te_batch_read scripts/release/*.sh
```

Output is one line per file — `<path>: <lines>L <bytes>B` — then `Total: …`. A `NOT_FOUND` line means
the glob matched a name that is not a regular file, which is itself useful information.

This is a summary, never a read. The point is to spend one small call choosing, instead of five large
calls discovering.

## Task 4 — Stop re-running the same grep

Inside a single working session, the same search is often repeated after unrelated edits:

```bash
te_cached_grep 'CM-COVENANT-114' docs/gates_index.md 600
```

The third argument is the TTL in seconds (default 300). Caching is right when the file is not being
modified and wrong when it is: the cache key is `md5("<pattern>_<file>")` with no mtime or content
hash, so an edit within the TTL still returns the pre-edit result. If you are iterating on that file,
pass a short TTL or do not cache.

For a *command* rather than a grep, `sr_cached_result` does the same over an arbitrary command — with
a caveat serious enough to have its own entry in the FAQ: it `eval`s its argument.

## Task 5 — Emit a progress line that is a delta

Long operations should report movement, not restate the plan:

```bash
te_status_line "built 12/40 objects"
# [18:18:16]
```

The timestamp is UTC. Everything else is your message; the function neither truncates nor reads
state. The discipline (§11.4.141 M5) is that a line says what changed since the last one — a status
stream of repeated positions costs the same as a status stream of deltas and carries less.

## Task 6 — Express a compaction threshold without pretending to compact

This is the task where a wrong assumption is easiest to make, so start from what the library does
**not** do: `cc_prune_stale_results` and `cc_summarize_old_thinking` print a sentence and return. No
context is modified by anything in `context_compactor.sh`.

Use the group as a shared signalling vocabulary:

```bash
source submodules/constitution/scripts/token_efficiency/context_compactor.sh

export CC_CURRENT_TURN=63
export CC_TOOL_RESULTS=41

if cc_should_compact 50; then
    echo "past the threshold — compaction is now MY job, not this library's"
    cc_prune_stale_results 20   # prints: Prune results before turn 43
    cc_get_context_stats        # prints: Turn: 63, Tool results: 41
fi
```

Read the return value, not the text: `cc_should_compact` returns 0 to mean "yes, compact" and 1 to
mean "no". The counters are environment variables you supply — with them unset both functions see
turn 0 and the answer is permanently "do not compact", which is a green signal that means nothing.

`cc_preserve_governance` is a no-op on purpose. Call it where you want the invariant visible in code:
the governance prefix is the cache breakpoint and must stay byte-stable, so the correct implementation
of "preserve it" is "do not touch it".

If you need real compaction, it is a harness capability, not a shell function. Say so in the report
rather than citing this file.

## Task 7 — Prove a token saving instead of asserting one

A token claim needs a before/after harness over an identical workload, with usage numbers the provider
reported. What that looks like in practice:

```bash
# BEFORE: the naive path, frozen workload, record usage from the provider response
# AFTER:  the same workload through the retrieval path, record usage again
# PASS when AFTER <= BEFORE (or the project's declared floor) AND the answers stayed correct
```

Rules that keep the claim from becoming a bluff:

- **Freeze the workload.** A cheaper run over an easier question proves nothing.
- **Use provider-reported usage.** A byte count of your own prompt is a proxy, and a proxy is not the
  metric.
- **Check correctness in the same pass.** A reduction achieved by answering worse is not a reduction.
  Answers from both arms must both be right before the comparison counts.
- **Scope the claim to the mechanism.** "Retrieval-first reads cut the file-reading share of this
  workflow" is provable; "the agent is 40% cheaper now" is not, from this evidence.

§11.4.283 adds the decision-layer arm of the same harness; §11.4.141 is the general rule.

## Task 8 — Load the libraries without breaking your script

Each library runs `set -euo pipefail` at source time, and because it is *sourced*, that changes your
shell. Symptoms: a command you expected to tolerate a non-zero exit now aborts the script.

```bash
source submodules/constitution/scripts/token_efficiency/scoped_read.sh

# your own policy, restored explicitly after the source
set +e            # if you need to tolerate failures
grep -q needle file || true
```

Two more loading facts: re-sourcing is a no-op thanks to the `_*_LOADED` guards, and sourcing creates
the cache directory (a `mkdir -p … || true` under `${TMPDIR:-/tmp}`), so sourcing is not entirely
free of side effects.

## Task 9 — Clear a cache safely

```bash
sr_clear_cache
te_clear_cache
```

Both are implemented as `rm -rf "$VAR"` with a bare variable expansion, which §11.4.287(C)(1) says
should be `"${VAR:?}"`, and neither routes through `safe_rm_rf` (§11.4.287(B)). With the defaults
(`${TMPDIR:-/tmp}/…cache`) this is safe in practice. It stops being safe the moment something empties
`_SR_CACHE_DIR` or `_TE_CACHE_DIR` before the call, because `rm -rf ""` is a no-op but `rm -rf "/"`
is not.

Defensive pattern if you override the variables:

```bash
_SR_CACHE_DIR="${MY_CACHE:?}"    # refuses to proceed on an empty value
sr_clear_cache
```

Or simply delete the directory yourself instead of calling the helper. This is recorded as a defect
([FAQ](../faq/token_efficiency_faq.md#is-the-cache-clearing-dangerous)); it is not fixed by this
document, because the fix belongs in the scripts.
