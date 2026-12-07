# Lumen Semantic Index — User Manual

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** Reference manual for the semantic index tooling in `scripts/lumen/`: how the semantic index differs from the structural one, the scope and its generator, the on-disk index schema, the supported file types, the CLI, and the exit codes.
**Authority:** Constitution §11.4.275 (semantic index), §11.4.78 (structural index, for the contrast only), §11.4.273 (control needles), §11.4.141 (routing). The `lumen` binary and this directory's scripts govern where this manual and they disagree.
**Scope:** Universal (§11.4.17). Every project-specific value — index roots, allow list, deny patterns, accepted counts — is consumer DATA.

Related: [task guide](../guides/lumen_guide.md) · [FAQ](../faq/lumen_faq.md) · script companions [gen_lumenignore](../scripts/gen_lumenignore.md) · [lumen_verify](../scripts/lumen_verify.md)

## Table of contents

- [1. Two indexes, two questions](#1-two-indexes-two-questions)
- [2. What lives in scripts/lumen](#2-what-lives-in-scriptslumen)
- [3. The index schema](#3-the-index-schema)
- [4. Scope: what gets indexed](#4-scope-what-gets-indexed)
- [5. File types: the hard capability boundary](#5-file-types-the-hard-capability-boundary)
- [6. CLI reference](#6-cli-reference)
- [7. The verification and benchmark harness](#7-the-verification-and-benchmark-harness)
- [8. Exit codes](#8-exit-codes)
- [9. Worked observations](#9-worked-observations)
- [10. What this tooling does not do](#10-what-this-tooling-does-not-do)

## 1. Two indexes, two questions

| | Structural index (CodeGraph) | Semantic index (Lumen) |
| --- | --- | --- |
| Answers | "where is symbol X defined / who calls it" | "which code is *about* invoice totals" |
| Mechanism | symbol graph over the parsed tree | embeddings (`int8[768]`, cosine) over chunks |
| Query shape | exact names, references, call paths | natural language, fuzzy concepts |
| Lives in | `scripts/codegraph/` | `scripts/lumen/` + the `lumen` binary |

They are different mechanisms answering different questions, and §11.4.141 asks you to route **structural → CodeGraph, conceptual → Lumen** *before* falling back to grep-and-read. Neither is a replacement for the other, and this manual documents only the semantic side; the structural tooling has its own documentation.

The honest framing that matters for everything below: a semantic index answers "what looks similar", not "what is correct". A high score is a lead, never a proof.

## 2. What lives in scripts/lumen

Only two artefacts, plus tests:

| Path | Role |
| --- | --- |
| `scripts/lumen/gen_lumenignore.py` | Generates a root `.lumenignore` from an allow-list scope file. Deterministic; refuses to emit a catch-all. |
| `scripts/lumen/lumen_verify.sh` | Golden-query verification + benchmark harness. Runs real `lumen search` queries and asserts expected files appear in the top-k. |
| `scripts/lumen/tests/test_gen_lumenignore.sh` | Black-box test of the generator, validated **through the real lumen walker**. |

Both tools are project-agnostic and consumed *by reference* from the constitution submodule. A consumer copy, fork or hand-rolled equivalent is a variant of the §11.4.28 decoupling violation, and — more practically — a copied generator drifts silently from the one the tests exercise.

## 3. The index schema

The index is SQLite with a `sqlite-vec` virtual table. Measured 2026-12-04 by indexing a fixture in an isolated `XDG_DATA_HOME`:

| Table | Contents |
| --- | --- |
| `projects` | `id`, `path` (unique), `created_at`, `last_accessed_at` |
| `project_meta` | per-project key/value: `embedding_model`, `last_indexed_at`, `last_index_error`, `project_path`, `root_hash`, `total_files`, `vector_storage` |
| `project_files` | `project_id`, `relative_path`, `file_revision_id` — the file set that is actually indexed |
| `file_revisions` | `relative_path`, `content_hash`, `complete` — per-revision content identity |
| `chunk_defs` | `file_revision_id`, `ordinal`, `chunk_key`, `vector_id`, `symbol`, `kind`, `start_line`, `end_line` |
| `vector_keys` | `id`, `input_hash` (unique) — dedupe key for embeddings |
| `vec_vectors` | `vec0` virtual table: `vector_id`, `embedding int8[768] distance_metric=cosine` |
| `collection_meta` | `schema_version`, `vec_dimensions`, `vector_storage` |

Chunk `kind` values observed in the fixture: `function` (Go, Python), `section` (Markdown), `document` (JSON). The `symbol` column carries the enclosing symbol name, which is what makes a result render as a named code block rather than an anonymous fragment.

**Storage layout** under `XDG_DATA_HOME`:

```text
$XDG_DATA_HOME/lumen/<16-hex>/
    index.db
    index.db.lock
    index.db.project-<16-hex>.lock
$XDG_DATA_HOME/lumen/debug.log
```

The `<16-hex>` directory name is derived by the binary, not by this repository — do not compute it, list it. `debug.log` is a plain log file; it is worth reading when a search returns nothing.

**Freshness** is `project_meta.root_hash` plus per-file `content_hash`. That is why `lumen search` can be cheap: it recomputes and re-embeds only what changed. `lumen index --force` discards that and re-embeds everything.

**Embedding model** is recorded in `project_meta.embedding_model`; the default is `ordis/jina-embeddings-v2-base-code`, 768 dimensions as measured. A different model produces a different vector space — an index built with model A must not be queried with model B, and the recorded field is how you check.

## 4. Scope: what gets indexed

Lumen walks the whole tree and honours only: `.gitignore`, `.lumenignore`, `.gitattributes`, a hard-coded skip-dir set (for example `node_modules`), and its own extension list. There is no "include only" option. If you want only first-party code indexed, you must **deny everything else** — which is what the generator does.

### The scope file

`gen_lumenignore.py --repo <root> --scope <scope.json> [--out <file>]`

```json
{
  "allow": ["repo/sub", "scripts"],
  "deny": ["*.tmp", "build/"],
  "root_files": false
}
```

| Key | Meaning |
| --- | --- |
| `allow` | Repo-relative directories that ARE first-party. An empty list is refused (it would emit a deny-everything file). |
| `deny` | Additional gitignore-style patterns applied inside the allowed roots. A pattern not starting with `/` or `**` gets a leading `/`. |
| `root_files` | `true` (default) keeps files sitting directly at the repo root; `false` denies them. |

### What the generator emits

It walks only the ancestor chain of each allowed root and lists the **real** children of every ancestor, producing anchored deny lines:

```text
# GENERATED by gen_lumenignore.py - do not edit; regenerate from the scope file.
# scope-sha256: <sha256 of the scope file>
# allow: repo/sub
/*.tmp
/data/
/repo/calc.go
/repo/data.json
/repo/inv.py
/repo/invoice.kt
/repo/node_modules/
/repo/notes.md
/repo/payroll.sh
```

Three properties are load-bearing:

- **Anchored.** Every emitted pattern starts with `/`, so it means repo-root-relative, not "anywhere".
- **Never a catch-all.** `*`, `**`, `**/*`, `/*`, `/**` are refused outright — Lumen will not index a root narrowed by a catch-all deny.
- **Deterministic.** Sorted output, no timestamps, and the scope file's sha256 in the header, so a regenerated file is byte-comparable and provenance is visible.

Because it lists **real** children rather than predicting them, the deny set matches what is actually on disk at generation time. A directory created after generation is not denied until you regenerate — which is why regeneration belongs in the same step as any tree change.

## 5. File types: the hard capability boundary

This is the single most surprising property of the semantic index, and it is not configurable from this repository.

Measured 2026-12-04 by indexing a seven-file fixture (isolated `XDG_DATA_HOME`, real `lumen index`, then reading `project_files`):

| File | Indexed? | Chunk kind |
| --- | --- | --- |
| `calc.go` | yes | `function` |
| `inv.py` | yes | `function` |
| `notes.md` | yes | `section` |
| `data.json` | yes | `document` |
| `payroll.sh` | **no** | — |
| `invoice.kt` | **no** | — |
| `node_modules/x.js` | **no** (hard-coded skip dir) | — |

The run reported `Files: 4 added … (4 total in project)` / `Indexed 4 files, 4 chunks`. Nothing errored; the other three simply never entered the index.

**Consequences you must design around:**

- A file whose extension the binary does not index **cannot appear in a search result**, no matter how good the query, how fresh the index, or how correct the scope. It is absent by construction.
- Therefore "the index returned nothing" is never on its own evidence that the symbol is absent from the repository. That is a §11.4.273-class false null, and it is exactly the trap the verification harness encodes by treating unsupported-extension queries as "must NOT be found".
- Which extensions are supported is a property of the installed binary. This repository does not pin a list. If a class of files matters to you, probe it as in section 9 rather than assuming. `UNCONFIRMED:` the complete list for any specific `lumen` release — the probe above is authoritative for the extensions it covered, on that host, on that day.

## 6. CLI reference

Surface of the `lumen` binary measured 2026-12-04 (`lumen --help`):

```text
Local semantic code search for AI agents

Usage:
  lumen [command]

Available Commands:
  clean       Remove unused or orphaned lumen indexes
  completion  Generate the autocompletion script for the specified shell
  help        Help about any command
  hook        Hook handlers for AI coding agent integration
  index       Index a project for semantic search
  search      Search an indexed project for semantically similar code
  stdio       Start the MCP server on stdin/stdout
  version     Print the lumen version
```

`lumen index`:

```text
Usage:
  lumen index <project-path> [flags]

Flags:
  -b, --backend string   embedding backend ("ollama" or "lmstudio")
  -f, --force            force full re-index
  -m, --model string     embedding model (default: $LUMEN_EMBED_MODEL or
                         ordis/jina-embeddings-v2-base-code)
```

`lumen search`:

```text
Usage:
  lumen search <query> [flags]

Flags:
  -b, --backend string    embedding backend
      --cwd string        project root when path is a subdirectory
  -f, --force             force full re-index before searching
      --max-lines int     truncate snippets at N lines (0 = unlimited)
      --min-score float   minimum score threshold (-1 to 1)
  -m, --model string      embedding model override
  -n, --n-results int     max results (default 8)
  -p, --path string       directory to search (default: cwd)
      --summary           omit snippets, return locations only
      --trace             print per-phase timing to stderr
```

`lumen version` on this host prints `dev` — the binary is a development build, not a tagged release, so treat version-specific claims about it as `UNCONFIRMED:` unless you re-probe.

**Writes and reads.** `index` writes. `search` is a read path but it also runs the freshness check, so it can **incrementally re-index** changed files. Point `XDG_DATA_HOME` at a copy when you must not touch a shared index (the verification harness does exactly this).

## 7. The verification and benchmark harness

`scripts/lumen/lumen_verify.sh` is the only benchmark machinery in this repository. It runs golden natural-language queries through the **real** `lumen search` and asserts that each expected file appears in the top-k distinct files.

```text
Usage: lumen_verify.sh --golden <file.json> --project <root> [--k 5] [--n 20]
         [--lumen <bin>] [--out <dir>] [--scope-key in_tierA]
         [--min-recall 0.85] [--baseline <known_misses.json>] [--no-update-baseline]
```

Golden file shape:

```json
[
  {"id": "g1", "type": "conceptual", "q": "compute the total of invoice line items",
   "gold": ["calc.go"]},
  {"id": "g2", "type": "structural", "q": "CalculateInvoiceTotal",
   "gold": ["calc.go"]},
  {"id": "g3", "type": "unsupported", "q": "the payroll shell helper",
   "gold": ["payroll.sh"]}
]
```

Rules the harness implements:

- `type` ∈ `conceptual` | `structural` | `unsupported`. A gold path ending in `/` means "any file under that directory".
- **An `unsupported` query must NOT be found.** It is there to prove the documented capability gap (section 5) rather than hide it.
- Recall is `PASS / (PASS + FAIL)` over in-scope indexable queries. Verdict `PASS` requires recall ≥ `--min-recall` **and** every FAIL being a known miss listed in `--baseline`.
- A FAIL not in the baseline is a `NEW_MISS`. A known miss that now passes is removed from the baseline — a monotone ratchet; the tool only ever shrinks it. Adding a miss is a deliberate human edit.
- A per-query `<scope-key>: false` marks the query out of scope, and it is SKIPPED rather than failed.
- `XDG_DATA_HOME`, `OLLAMA_HOST` and `LUMEN_*` pass through unchanged, so the index and embedder used are exactly the caller's.

Outputs: `<out>/results.tsv` (sorted by id, no timestamps — deterministic) and `<out>/summary.txt`.

## 8. Exit codes

`lumen` (the binary):

| Code | Meaning |
| --- | --- |
| `0` | success (index completed, search ran) |
| non-zero | the binary's own error path; a failed index prints `Reason:` / `Root hash:` and a non-zero status. The mapping beyond 0/1 is `UNCONFIRMED:` for this build. |

`lumen_verify.sh` — these three are the contract:

| Code | Meaning |
| --- | --- |
| `0` | all queries PASS |
| `1` | at least one FAIL |
| `2` | usage error, **or** any search that errored or returned nothing |

The `2` in that table is the important one: an empty result set is treated as *"could not look"*, never as *"absent"*. That is the §11.4.273 control-needle discipline applied to a search instrument, and it is the difference between a benchmark and a rumour.

`gen_lumenignore.py`:

| Code | Meaning |
| --- | --- |
| `0` | wrote .lumenignore (to stdout or `--out`) |
| `1` (`SystemExit` with a message) | `scope.allow` is empty, or a catch-all deny pattern was requested |

## 9. Worked observations

All measured 2026-12-04 in `/tmp`, with `XDG_DATA_HOME` pointed at a scratch directory so no real index was touched.

**Index a fixture and read the schema:**

```bash
XDG_DATA_HOME=/tmp/lumenprobe/data lumen index /tmp/lumenprobe/repo
```

```text
INFO: Indexing /tmp/lumenprobe/repo (model: ordis/jina-embeddings-v2-base-code, dims: 768)
Indexing: 0/4 (0%)
Indexing: 4/4 (100%)
Reason: fresh index (no previous root hash)
Root hash: (none) -> 62f040aa7648507b
Files: 4 added, 0 modified, 0 removed (4 total in project)
Done. Indexed 4 files, 4 chunks in 17.961s.
```

**Search it:**

```bash
XDG_DATA_HOME=/tmp/lumenprobe/data lumen search "compute the total of invoice line items" \
  -p /tmp/lumenprobe/repo -n 3
```

```text
Found 3 results:

<result:file filename="calc.go">
  <result:chunk line-start="3" line-end="7" symbol="CalculateInvoiceTotal" kind="function" score="0.89">
func CalculateInvoiceTotal(items []int) int { ... }
  </result:chunk>
</result:file>
<result:file filename="inv.py">   ... symbol="python_invoice_total" score="0.81" ...
<result:file filename="notes.md"> ... symbol="MarkdownDocAboutInvoices"  score="0.41" ...
```

Note what is absent: `payroll.sh` and `invoice.kt` are not "low ranked", they are unindexable. `--min-score` would not have hidden them; nothing could surface them.

**Generate a scope deny list:**

```bash
python3 scripts/lumen/gen_lumenignore.py --repo /tmp/lumenprobe --scope /tmp/lumenprobe/scope.json
python3 scripts/lumen/gen_lumenignore.py --repo /tmp/lumenprobe --scope empty.json   # scope.allow empty
# scope.allow is empty - refusing to emit a deny-everything file   (exit 1)
python3 scripts/lumen/gen_lumenignore.py --repo /tmp/lumenprobe --scope catch.json   # deny: ["**"]
# catch-all deny pattern refused: **                                 (exit 1)
```

## 10. What this tooling does not do

- **It does not make a file indexable.** The extension list and the hard-coded skip dirs belong to the binary. A `.sh`-heavy repository gets partial semantic coverage, full stop.
- **It does not prove an answer correct.** A similarity score is a lead. §11.4.275(D) requires a deterministic benchmark with golden answers before the index "earns its place", precisely because relevance is not correctness.
- **It does not generate its scope from the structural scope today.** Constitution §11.4.275(B) requires the semantic scope to be generated from the same class source as the structural scope, via this directory's generator. Measured 2026-12-04: the generator consumes its own `{"allow","deny","root_files"}` JSON, and **no producer of that JSON exists in this repository** — the only invocations in-tree are its own test. So the two scopes are, today, maintained as separate inputs rather than derived from one class source. That is a wiring gap against the anchor, recorded here rather than smoothed over; `UNCONFIRMED:` whether a consumer project's own tooling bridges the two.
- **It does not keep the index fresh by itself.** Freshness comes from re-running `index` (or a `search`, which re-checks) plus whatever cadence you wire. There is no daemon here.
- **It does not verify its own model.** §11.4.275(B) wants the embedding model proven by a real embed call returning the declared dimensionality. The recorded `vec_dimensions: 768` and `embedding_model` in `collection_meta` are the evidence you can read back; nothing in this directory performs that proof for you.
