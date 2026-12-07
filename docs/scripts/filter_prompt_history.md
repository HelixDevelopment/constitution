# filter_prompt_history.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Documentation defect found (reported, not fixed — out of this pass's file scope)](#documentation-defect-found-reported-not-fixed-out-of-this-passs-file-scope)
- [Last verified](#last-verified)

## Overview

Searches **every Claude Code prompt ever executed for this project** and saves the matches — as full, multi-line
prompts — to a Markdown report.

Run it when: you want to find something you asked an agent earlier ("when did I ask about the cache bug?") and read the
prompt back in full, in context, rather than scrolling a session log.

The search is a **literal, case-sensitive substring match**. The query is **not** treated as a regex, so strings like
`C++`, `a.b` or `<tag>` match as themselves.

Output location (fixed, derived): `<project-root>/docs/requests/search/<snake_case_query>/Results.md`.

**Note on the file's own header — a stale name, reported below.** The in-source header block still calls this script
`search_requests.sh` and quotes a `<project-root>/constitution/scripts/search_requests.sh` location. The file is
`filter_prompt_history.sh` and its runtime usage message uses `$(basename "$0")`, so the **behaviour** is correct; only
that comment block is out of date.

## Prerequisites

- `bash`.
- **`jq` OR `python3`** — one is required to parse the history. Neither → exit `2`. `jq` is preferred; `python3` is the
  fallback.
- `find`, `xargs`, `tr`, `sed`, `cut`, `grep`, `date`, `mktemp`.
- Claude Code history at `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/` containing `*.jsonl` transcripts. Env var
  (NAME only): `CLAUDE_CONFIG_DIR`.
- **A fixed script location.** The project root is derived as **two levels up** from the script's own directory,
  assuming the script lives at `<root>/constitution/scripts/`. Run or copy it elsewhere and the root — and therefore the
  match filter and the output path — will be wrong.
- Permissions: read access to the history directory; write access to `<root>/docs/requests/search/`.

## Usage examples

```bash
# One positional query; all arguments are joined, so quoting is optional
./constitution/scripts/filter_prompt_history.sh "cache bug"

# Unquoted, multiple words — joined into one query
./constitution/scripts/filter_prompt_history.sh cache bug

# Literal matching: these are not regexes
./constitution/scripts/filter_prompt_history.sh "C++"
./constitution/scripts/filter_prompt_history.sh "<tag>"

# A different Claude config root
CLAUDE_CONFIG_DIR=/data/claude ./constitution/scripts/filter_prompt_history.sh "migration"
```

What you should see:

```text
Found 7 matching prompt(s).
Saved to: /path/to/project/docs/requests/search/cache_bug/Results.md
```

and a report whose header carries the query, the match count, the project root, the history source and a UTC timestamp,
followed by one `### <timestamp> · session <sessionId>` block per match with the prompt text verbatim.

With no arguments (verified 2026-12-04):

```text
$ bash scripts/filter_prompt_history.sh; echo "RC=$?"
Usage: filter_prompt_history.sh "search string"
Searches all executed Claude Code prompts for this project.
RC=1
```

There is **no `--help`** and **no flags** — the arguments are the query.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Search completed (even with zero matches — a zero-match report is still written) |
| `1` | No query given, or the query is only whitespace |
| `2` | Neither `jq` nor `python3` is available |

## Edge cases

- **No matches.** Still exits `0` and writes a report containing `_No matching prompts found in this project's
  history._`. A zero-match run is distinguishable from a failed run by the exit code, which is the correct direction.
- **The history directory is absent.** The extraction step is skipped entirely (`[[ -d "$PROJECTS_DIR" ]]`) and the run
  produces a zero-match report — exit `0`. It does not error: a fresh host with no Claude history is not a fault.
  *Note the honesty cost:* "no history directory" and "no matching prompts" produce the same report. The `History
  source:` header line names the path, which is the only way to tell them apart.
- **A query with no slug-able characters** (e.g. `!!!`) slugs to empty, so the fallback slug `query` is used:
  `docs/requests/search/query/Results.md`. Two such queries overwrite each other's report.
- **A very long query** is truncated to **100 characters** for the slug (not for the match).
- **Re-running the same query** overwrites that query's `Results.md`. There is no history of reports.
- **Unparsable JSONL lines** are skipped, not fatal, on both engines (`fromjson?` in `jq`; `json.JSONDecodeError`
  caught in Python).
- **Only `type == "user"` entries are searched**, and only those whose `cwd` equals the project root **or starts with
  `project_root + "/"`**. Prompts asked from an unrelated directory are excluded by design.
- **Both message shapes are handled**: `message.content` as a **string**, or as an **array** of blocks where only
  `type == "text"` blocks are joined with newlines. Tool-result blocks are therefore not searched.
- **`jq` and `python3` produce the same report** because both sort by timestamp and emit the identical `### …` shape.
  The `jq` path uses `-R` + `inputs` to consume a NUL-separated `find | xargs -0 cat` stream; the Python path uses a
  recursive glob.
- **`xargs -0 cat` over a very large history** streams the whole corpus through one `jq` invocation. Memory grows with
  the corpus; there is no chunking.
- **The temp body file** is `mktemp`'d and removed by an `EXIT` trap.

## Internal behaviour

1. Validate the query: no arguments, or an all-whitespace join → usage on stderr, exit `1`.
2. `QUERY="$*"` — all arguments joined with single spaces.
3. Resolve `PROJECT_ROOT` as **two levels up** from the script's own directory.
4. `CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"`; `PROJECTS_DIR="$CLAUDE_DIR/projects"`.
5. Build the slug: lowercase → every run of non-`[a-z0-9]` to `_` → trim leading/trailing `_` → cut to 100 chars →
   empty becomes `query`. Output path `docs/requests/search/<slug>/Results.md`; `mkdir -p`.
6. Choose the engine: `jq` if present, else `python3`, else exit `2`.
7. `mktemp` the body with an `EXIT` trap.
8. Extract matches (only if `PROJECTS_DIR` exists): `jq` path streams `find … -print0 | xargs -0 cat` into one `jq`
   program that parses each object, filters on `type`/`cwd`, normalises `content`, substring-matches the literal needle,
   sorts by timestamp and formats; `python3` path does the same over a recursive `glob` with `json.loads` per line.
9. Count matches with `grep -c '^### '` and build the report: header (query, count, project, history source, UTC
   generation time), a rule, then the body or the no-match sentence.
10. Print the count and the saved path.

## Related scripts

- `docs/requests/search/<slug>/Results.md` — the generated reports.
- `scripts/token_accounting.sh` and `scripts/enable_prompt_caching_check.sh` — the other two readers of Claude Code
  transcripts (usage/token fields rather than prompt text). `docs/scripts/token_accounting.md`,
  `docs/scripts/enable_prompt_caching_check.md`.
- `docs/requests/history.md` — the operator-request ledger (§11.4.208), a different artifact with a different purpose.
- §11.4.208 (operator-request history), §11.4.229 (live tracking), §11.4.18 (this doc block + companion).

## Documentation defect found (reported, not fixed — out of this pass's file scope)

The in-source header block calls this script **`search_requests.sh`** and states:

```text
# search_requests.sh
# Location (fixed):  <project-root>/constitution/scripts/search_requests.sh
# Usage:             ./constitution/scripts/search_requests.sh "SEARCH STRING"
```

The file is `filter_prompt_history.sh`. The runtime usage message is correct (it uses `$(basename "$0")`), so no
behaviour is wrong — but the §11.4.18 in-source documentation block is stale, and a reader who trusts it will look for a
file that does not exist. Renaming the header is a one-line fix; it is not in this pass's file scope.

## Last verified

2026-12-04 — `bash -n` clean, and the no-argument refusal path executed for real (it writes nothing):

```bash
$ bash -n scripts/filter_prompt_history.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/filter_prompt_history.sh; echo "RC=$?"
Usage: filter_prompt_history.sh "search string"
Searches all executed Claude Code prompts for this project.
RC=1
```

A reader can reproduce a real search against their own history (this one **writes** a report under
`docs/requests/search/`, so run it in a checkout you do not mind touching):

```bash
./constitution/scripts/filter_prompt_history.sh "constitution"
# Found N matching prompt(s).
# Saved to: …/docs/requests/search/constitution/Results.md
```
