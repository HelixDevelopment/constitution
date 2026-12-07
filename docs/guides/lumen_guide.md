# Lumen Semantic Index — Task Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** Task-oriented walkthroughs for the semantic index: index a repository, regenerate the scope, diagnose a missing file, and run the deterministic benchmark.
**Authority:** Constitution §11.4.275, §11.4.141, §11.4.273. The `lumen` binary and this directory's scripts govern where this guide and they disagree.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/lumen_manual.md) · [FAQ](../faq/lumen_faq.md)

## Table of contents

- [Conventions used here](#conventions-used-here)
- [Job 1 — Index a repository](#job-1--index-a-repository)
- [Job 2 — Regenerate the scope](#job-2--regenerate-the-scope)
- [Job 3 — Why is a file missing from results](#job-3--why-is-a-file-missing-from-results)
- [Job 4 — Run the benchmark](#job-4--run-the-benchmark)
- [Job 5 — Inspect the index without querying it](#job-5--inspect-the-index-without-querying-it)

## Conventions used here

```bash
LUMEN=$(command -v lumen)
GEN=scripts/lumen/gen_lumenignore.py
VERIFY=scripts/lumen/lumen_verify.sh
```

**Isolate before you experiment.** `lumen index` writes into `$XDG_DATA_HOME/lumen/`, and `lumen search` performs an incremental freshness pass that also writes. For anything exploratory, use a scratch data home so a shared index is never touched:

```bash
export XDG_DATA_HOME=/tmp/lumen-scratch/data
```

The verification harness passes `XDG_DATA_HOME` through unchanged, so this variable is honoured end to end.

## Job 1 — Index a repository

**Step 1 — confirm the binary and the embedder are real.**

```bash
lumen --help
lumen version                     # prints "dev" on this host — a dev build
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:11434/api/tags   # 200 = ollama up
```

`lumen index` needs an embedding backend. Measured on this host: `ollama` answers on `127.0.0.1:11434`; `lmstudio` on `1234` was down (`000`). If neither is reachable the index cannot run, and that is a prerequisite failure — not an empty index.

**Step 2 — decide where the index goes.** Either accept the shared `$XDG_DATA_HOME/lumen/`, or isolate:

```bash
export XDG_DATA_HOME=/tmp/lumen-scratch/data
mkdir -p "$XDG_DATA_HOME"
```

**Step 3 — index.**

```bash
lumen index "$PWD"                       # incremental
lumen index "$PWD" --force               # full re-embed, discards root_hash
lumen index "$PWD" -m ordis/jina-embeddings-v2-base-code   # pin the model
lumen index "$PWD" -b ollama             # disambiguate the backend
```

A successful run prints the model and dimensions, then a file/chunk accounting, for example:

```text
INFO: Indexing /tmp/lumenprobe/repo (model: ordis/jina-embeddings-v2-base-code, dims: 768)
Files: 4 added, 0 modified, 0 removed (4 total in project)
Done. Indexed 4 files, 4 chunks in 17.961s.
```

Read that line carefully. **`4 total in project` is the number of files the binary decided to index, not the number of files in your tree.** If your tree has 700 files and this says 40, the difference is the capability boundary and the skip dirs — go to Job 3, not to a bug report.

**Step 4 — verify with a query you know the answer to.**

```bash
lumen search "the invoice total function" -p "$PWD" -n 5
```

**Step 5 — verify the write landed where you expected.**

```bash
find "$XDG_DATA_HOME/lumen" -maxdepth 2 -name index.db
```

## Job 2 — Regenerate the scope

**Goal:** make Lumen index only first-party code, and keep that decision reproducible.

**Step 1 — write the scope file.** `{"allow": [...], "deny": [...], "root_files": bool}`, allow-listing the first-party roots:

```json
{
  "allow": ["scripts", "src", "docs"],
  "deny": ["*.tmp", "*.log", "build/"],
  "root_files": true
}
```

`allow` must be non-empty; an empty list is refused because it would produce a deny-everything file.

**Step 2 — generate, then inspect before you install it.**

```bash
python3 "$GEN" --repo "$PWD" --scope scope.json            # stdout
python3 "$GEN" --repo "$PWD" --scope scope.json --out /tmp/lumenignore.candidate
head -20 /tmp/lumenignore.candidate
```

Sanity checks on the candidate, all of which should hold:

- the header carries `# scope-sha256: <hex>` of your scope file;
- every emitted pattern starts with `/`;
- there is **no** `*`, `**`, `**/*`, `/*` or `/**` line (the generator refuses to emit one);
- every allowed root's siblings appear as directories (`/other/`) rather than being silently included.

**Step 3 — install and re-index.**

```bash
cp /tmp/lumenignore.candidate "$PWD/.lumenignore"
lumen index "$PWD" --force
```

`--force` matters here: narrowing scope changes which files belong, and an incremental pass keys off content hashes, not off the scope file.

**Step 4 — verify the narrowing actually took effect.** Count what is in the index and compare with what you allow:

```bash
DB=$(find "$XDG_DATA_HOME/lumen" -maxdepth 2 -name index.db | head -1)
sqlite3 "$DB" "select count(*) from project_files;"
sqlite3 "$DB" "select relative_path from project_files where relative_path not like 'scripts/%' \
  and relative_path not like 'src/%' and relative_path not like 'docs/%';"
```

The second query should return nothing. If it returns rows, the `.lumenignore` was not honoured — check that it is at the **repo root** and that you re-indexed with `--force`.

**Step 5 — record the regeneration step.** A generated deny list must be regenerated whenever the tree's shape changes, otherwise a newly created directory is not denied. Put the generator invocation in the same place you re-index; do not hand-edit `.lumenignore` (the file says so in its own header).

## Job 3 — Why is a file missing from results

Work through these in order. The first two are by design; the last two are configuration.

**1. The extension is not indexable.** Measured 2026-12-04 on a seven-file fixture: `.go`, `.py`, `.md` and `.json` were indexed; `.sh` and `.kt` were not, and `node_modules/` was skipped regardless of extension. Probe it yourself rather than trusting a list:

```bash
mkdir -p /tmp/probe && printf 'x=1\n' > /tmp/probe/a.sh
XDG_DATA_HOME=/tmp/lumen-scratch/data lumen index /tmp/probe
DB=$(find /tmp/lumen-scratch/data/lumen -maxdepth 2 -name index.db | head -1)
sqlite3 "$DB" "select relative_path from project_files;"
```

If the file is absent here, it can never appear in any search result, for any query, at any score. That is the answer.

**2. The file is under a hard-coded skip directory.** `node_modules` demonstrated; expect the usual suspects (build output, caches). A file inside one is invisible regardless of extension.

**3. Your `.lumenignore` denies it.** The generator emits anchored patterns like `/repo/notes.md` for anything not under an allowed root. Check the effective file, not the one you meant to write:

```bash
grep -n "yourfile" "$PWD/.lumenignore"
```

Remember the deny list was generated from the tree **at generation time**. A directory created afterwards is not denied; a directory you *moved into* an allowed root may still be denied by a stale line. Regenerate.

**4. It is outside the indexed root.** `lumen index <path>` binds the project to that path. Querying with `-p` elsewhere, or without `--cwd` from a subdirectory, searches a different root:

```bash
lumen search "your query" -p /the/root/you/indexed --cwd /the/root/you/indexed
```

**5. It was indexed but ranks below `-n`.** Different from missing. Raise `-n`, lower `--min-score`, or use `--summary` to see locations without snippet truncation.

**The rule that keeps you honest:** an empty or short result set is *"could not look"*, not *"absent"*. `lumen_verify.sh` encodes exactly this by exiting `2` when a search returns nothing, rather than scoring it as a miss. Do not conclude a symbol is absent from a semantic query — that conclusion belongs to a structural search or a direct grep.

## Job 4 — Run the benchmark

**Goal:** a deterministic pass/fail on whether the index is worth routing queries to, with the wrong answers named rather than averaged away.

**Step 1 — write the golden set before you look at results.** Each entry names a query and the file(s) that must appear in the top-k:

```json
[
  {"id": "c1", "type": "conceptual", "q": "compute the total of invoice line items", "gold": ["calc.go"]},
  {"id": "s1", "type": "structural", "q": "CalculateInvoiceTotal", "gold": ["calc.go"]},
  {"id": "u1", "type": "unsupported", "q": "the payroll shell helper", "gold": ["payroll.sh"]}
]
```

`type: unsupported` is not a mistake — it is the control that proves the capability gap instead of hiding it. Those queries must **not** be found.

**Step 2 — isolate the data home and run.**

```bash
export XDG_DATA_HOME=/tmp/lumen-bench/data
bash "$VERIFY" --golden golden.json --project "$PWD" \
  --k 5 --n 20 --min-recall 0.85 --out /tmp/lumen-bench/out
echo "exit=$?"
```

**Step 3 — read the three exit codes as three different facts.**

| Exit | Meaning | What to do |
| --- | --- | --- |
| `0` | every in-scope query PASSed within the recall floor | record the run |
| `1` | at least one FAIL | open `results.tsv`: is it a `NEW_MISS` or a known one? |
| `2` | usage error, or a search errored / returned nothing | **not a result.** Fix the instrument (binary, backend, index root) and re-run |

Exit `2` is the one people get wrong. A search that returned nothing did not find "no relevant code"; it failed to look. Treating that as a miss would manufacture a benchmark number out of a broken instrument.

**Step 4 — manage the baseline deliberately.**

```bash
# report only; never shrink the baseline in this run
bash "$VERIFY" --golden golden.json --project "$PWD" --no-update-baseline --baseline baseline.json

# a normal run shrinks the baseline when a known miss starts passing
bash "$VERIFY" --golden golden.json --project "$PWD" --baseline baseline.json
```

The ratchet is monotone on purpose: the tool removes entries that now pass, and adding a miss is a human edit. Committing a baseline that grows silently would turn the benchmark back into a rumour.

**Step 5 — compare against grep-and-read if you are claiming a reduction.** §11.4.275(D) asks for a deterministic comparison where the reduction is computed **only over queries both routes answered correctly**, with wrong answers listed by id. Report the wrong-answer list next to any percentage; a reduction that counts queries the index answered incorrectly is a flattering number about nothing.

## Job 5 — Inspect the index without querying it

Read-only, and the fastest way to answer "did it index what I think":

```bash
DB=$(find "$XDG_DATA_HOME/lumen" -maxdepth 2 -name index.db | head -1)

sqlite3 "$DB" "select key, value from collection_meta;"      # schema_version, vec_dimensions, vector_storage
sqlite3 "$DB" "select key, value from project_meta;"         # embedding_model, root_hash, total_files, last_indexed_at
sqlite3 "$DB" "select count(*) from project_files;"
sqlite3 "$DB" "select kind, count(*) from chunk_defs group by 1;"
sqlite3 "$DB" "select relative_path from project_files order by 1 limit 20;"
```

What each answers:

- `collection_meta.vec_dimensions` and `project_meta.embedding_model` together are the model proof you can read back (768 / `ordis/jina-embeddings-v2-base-code` as measured).
- `project_meta.root_hash` is the freshness token; `last_indexed_at` is the run time.
- `project_files` is the definitive indexed set — the answer to "is my file in there".
- `chunk_defs.kind` tells you how the file was parsed (`function`, `section`, `document` observed).

`lumen clean` removes unused or orphaned indexes; it is a write operation on the data home, so point `XDG_DATA_HOME` at the store you intend to clean.
