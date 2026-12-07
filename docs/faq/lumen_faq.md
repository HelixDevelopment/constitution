# Lumen Semantic Index — FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** The questions people actually ask about the semantic index, including why a file can never show up, why an empty result is not absence, and which claims in the anchor are not wired yet.
**Authority:** Constitution §11.4.275, §11.4.141, §11.4.273. Measured statements were captured 2026-12-04 on host `anton` against an isolated `XDG_DATA_HOME`; anything unverified is marked `UNCONFIRMED:`.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/lumen_manual.md) · [task guide](../guides/lumen_guide.md)

## Table of contents

- [Orientation](#orientation)
- [Scope and coverage](#scope-and-coverage)
- [Why a file never appears](#why-a-file-never-appears)
- [Benchmark and proof](#benchmark-and-proof)
- [Operations](#operations)
- [Known limits](#known-limits)

## Orientation

**1. Is this the same thing as CodeGraph?**
No. CodeGraph is the structural index (symbols, references, call paths); Lumen is the semantic index (embeddings over chunks, ranked by cosine similarity). §11.4.141 asks you to route structural questions to CodeGraph and conceptual questions to Lumen before falling back to grep-and-read. They are complements, and neither proves the other's answers.

**2. What does a score mean?**
A similarity score, not a probability of correctness. Measured example: a conceptual query returned `calc.go` at `0.89`, `inv.py` at `0.81` and `notes.md` at `0.41`. The ranking was sensible; nothing in those numbers says the cited code is right.

**3. What is in `scripts/lumen/`?**
Two tools: `gen_lumenignore.py` (generates a root `.lumenignore` from an allow-list scope) and `lumen_verify.sh` (golden-query verification and benchmark). Plus their tests. The indexer and searcher themselves are the `lumen` binary, not part of this directory.

**4. Which Lumen version is installed?**
On this host `lumen version` prints `dev` — a development build. So version-specific claims are `UNCONFIRMED:` unless you re-probe them yourself.

## Scope and coverage

**5. Why does `lumen index` report a "total in project" far below my file count?**
Because that number is how many files the binary decided to index, not how many exist. Measured on a seven-file fixture: `4 added … (4 total in project)`. The difference was two unindexable extensions plus one skipped directory. Every skip is silent — nothing warns you that a file was passed over.

**6. Can I make Lumen index only my first-party code?**
Yes, but by exclusion only. Lumen has no include option; it honours `.gitignore`, `.lumenignore`, `.gitattributes`, hard-coded skip dirs and its own extension list. So you deny everything you do not want, which is what `gen_lumenignore.py` does by listing the real children of every ancestor of each allowed root.

**7. Why does the generator refuse a catch-all?**
Because Lumen will not index a root narrowed by `*`, `**`, `**/*`, `/*` or `/**`. Measured: `scope.allow` empty gives `scope.allow is empty - refusing to emit a deny-everything file` (exit 1); `deny: ["**"]` gives `catch-all deny pattern refused: **` (exit 1). Failing loudly beats emitting a file that silently indexes nothing.

**8. Why are my deny patterns prefixed with `/`?**
Anchoring. A pattern not starting with `/` or `**` is rewritten with a leading slash so it means repo-root-relative. That is what makes the generated file reproducible and predictable instead of matching at any depth by accident.

**9. I added a directory and it is still indexed. Why?**
The deny list is generated from the tree **as it was at generation time** — it lists real children. A directory created afterwards is not denied until you regenerate. Put regeneration in the same step as any tree-shape change; do not hand-edit `.lumenignore` (its own header says so).

**10. Is the semantic scope generated from the same class source as the structural scope?**
Not in this repository, today. §11.4.275(B) requires exactly that, via `scripts/lumen/gen_lumenignore.py`. Measured 2026-12-04: the generator consumes its own `{"allow", "deny", "root_files"}` JSON, and **no producer of that JSON exists in this tree** — the only in-tree invocations are its own test. So the two scopes are currently maintained as separate inputs rather than derived from one class source. This is a wiring gap against the anchor, recorded rather than smoothed over. `UNCONFIRMED:` whether any consumer project bridges the two.

## Why a file never appears

**11. `payroll.sh` is in my repo but no query finds it. Is the query wrong?**
No. Measured: `.sh` was not indexed at all on the probed build (as were `.kt`), while `.go`, `.py`, `.md` and `.json` were. A file the binary does not index cannot appear in any result, at any score, for any query. Probe your own extensions — see the guide's Job 3 — rather than trusting a list from someone else's host.

**12. So how do I know a symbol is absent from the repo?**
Not from a semantic query. An empty or thin result set is *"could not look"*, never *"absent"*. Use the structural index or a direct read for absence questions. This is the §11.4.273 false-null trap, and it is the most expensive mistake this tool invites.

**13. Is the extension list configurable?**
Not from this repository. It belongs to the binary. `UNCONFIRMED:` the complete list for any specific release; the only trustworthy answer for your host is a probe.

**14. Why was `node_modules` skipped even though `.js` might be indexable?**
Hard-coded skip directories in the walker. `node_modules` was confirmed skipped in the fixture. Expect the usual build/cache suspects; a file under one is invisible regardless of extension.

**15. I set `--min-score` high and lost results. Is that a scope problem?**
No — that is ranking, not coverage. Raise `-n`, lower `--min-score`, or use `--summary` (locations only, no snippet truncation) and read the actual scores. Coverage problems produce *no* results for *every* threshold.

**16. Does `lumen search` from a subdirectory find the right project?**
Only if the root resolves. Use `-p <dir>` for the directory to search and `--cwd <root>` when the path is a subdirectory of the indexed project. Getting this wrong searches a different root and looks exactly like "the index is empty".

## Benchmark and proof

**17. What is the difference between exit 1 and exit 2 from `lumen_verify.sh`?**
`1` means at least one query FAILed — a real, reportable result. `2` means a usage error, or **a search that errored or returned nothing** — an instrument failure, not a result. Exit `2` is deliberate: `lumen_verify.sh` refuses to score a search that could not look. Reading `2` as a miss manufactures a benchmark out of a broken instrument.

**18. What is an `unsupported` golden query for?**
To prove the capability gap instead of hiding it. An `unsupported` query must **not** be found; it is never eligible as a known miss. Without that control, a benchmark quietly scores a partial index as if it were complete.

**19. What does "monotone ratchet" mean for the baseline?**
A known miss that starts passing is removed from the baseline file automatically; adding a miss is a deliberate human edit. So the baseline can only shrink on its own. `--no-update-baseline` reports the tightening without writing it. A baseline that grows silently turns the benchmark back into a rumour.

**20. Can I claim a token reduction from this?**
Only with a deterministic comparison where the reduction is computed **over queries both routes answered correctly**, with wrong answers listed by id, and N ≥ 3 identical runs. §11.4.275(D) is explicit that a reduction figure without the wrong-answer list is meaningless — and a high score on a query the index got wrong is not a saving.

**21. Does the harness prove the model is real?**
No. It runs the real search path with your environment passed through unchanged, which means it uses whatever embedder you have. The model proof §11.4.275(B) asks for (a real embed call returning the declared dimensionality) is something you can read back from `collection_meta.vec_dimensions` and `project_meta.embedding_model` — 768 and `ordis/jina-embeddings-v2-base-code` as measured — but nothing in this directory performs that call for you.

**22. Is there a benchmark runner other than `lumen_verify.sh`?**
Not in this repository. §11.4.275 itself records that the reference benchmark harness was a prototype outside the constitution tree; `lumen_verify.sh` is what exists here, and it is the golden-query recall harness described above. `UNCONFIRMED:` whether that prototype ever landed elsewhere.

## Operations

**23. Where does the index live?**
`$XDG_DATA_HOME/lumen/<16-hex>/index.db`, with `index.db.lock`, a per-project lock file and `debug.log` beside it. The hex directory name is chosen by the binary — list it, do not compute it. Measured layout:

```text
/tmp/lumenprobe/data/lumen/fc858440eb6b0cdf/index.db
/tmp/lumenprobe/data/lumen/fc858440eb6b0cdf/index.db.lock
/tmp/lumenprobe/data/lumen/fc858440eb6b0cdf/index.db.project-f34978d1af56eed1.lock
/tmp/lumenprobe/data/lumen/debug.log
```

**24. How do I avoid touching a shared index while experimenting?**
`export XDG_DATA_HOME=/tmp/whatever/data` before indexing or searching. The verification harness passes `XDG_DATA_HOME` through unchanged, so this works end to end. It matters more than it sounds: `lumen search` performs an incremental freshness pass, so even a "read-only" search can write.

**25. How do I know the index is current?**
`project_meta.root_hash` plus per-file `content_hash` is the freshness mechanism; `project_meta.last_indexed_at` is the run time. There is no daemon — freshness is whatever cadence you wire. `lumen index --force` discards the hash comparison and re-embeds everything, which is what you want after a scope change.

**26. What does `lumen clean` do?**
Removes unused or orphaned indexes. It writes to the data home, so point `XDG_DATA_HOME` at the store you actually intend to clean before running it.

**27. Can I index with a different model?**
Yes (`-m`, or `LUMEN_EMBED_MODEL`, or `--backend` to disambiguate). But a different model is a different vector space: an index built with model A must not be queried with model B. `project_meta.embedding_model` is how you check what an index was built with, and `collection_meta.vec_dimensions` is the dimensionality contract.

**28. Is a failed index the same as an empty index?**
No, and the binary distinguishes them: a run prints `Reason:` / `Root hash:` and a non-zero status on failure, versus `Files: N added … (N total in project)` on success. But the practical trap is elsewhere — a *successful* index of a narrow scope looks exactly like a healthy index until a query comes back empty. That is why the guide has you read `project_files` directly instead of inferring coverage from a green run.

## Known limits

**29. Does this directory index anything by itself?**
No. It generates scope files and verifies an index someone else built. The indexing is the binary's job.

**30. Is the semantic index part of the release gate?**
§11.4.275 makes the index "earn its place" via a deterministic benchmark, but the recommended mechanism gates listed there are **not implemented**; the anchor states this itself. This manual does not claim otherwise: what exists is the harness, the schema and the scope generator.

**31. Can the index answer "who calls this function"?**
Not reliably — that is the structural index's question. Similarity search will happily return callers, definitions and comments at indistinguishable scores, because they are all "about" the same thing. Route the question, do not re-rank around a wrong mechanism.

**32. If I delete the index, what do I lose?**
The embeddings, and therefore the time to re-embed. Nothing else: the repository is the source of truth. `lumen index` rebuilds from the tree. The one thing you cannot reconstruct is a benchmark baseline you did not commit.

**33. Are the measured numbers in this FAQ reproducible?**
The fixture measurements (4 of 7 files, 768 dimensions, the chunk kinds, the score values, the scope-generator refusals) were taken on this host on 2026-12-04 in `/tmp` with an isolated `XDG_DATA_HOME`, and the commands are printed in the guide and manual so you can reproduce them. They describe that host, that binary build and that fixture — not your repository.
