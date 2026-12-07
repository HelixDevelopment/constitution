# v74 P4 — "Lumen indexes zero files": root cause, supported-language set, and the real coverage gap

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:31:13Z |
| Status | active |

## Table of contents

- [1. Verdict](#1-verdict)
- [2. The REAL supported-extension set (read from source, not guessed)](#2-the-real-supported-extension-set-read-from-source-not-guessed)
- [3. How many in-scope files match that set](#3-how-many-in-scope-files-match-that-set)
- [4. Root cause: the two reporting false-nulls (F1)](#4-root-cause-the-two-reporting-false-nulls-f1)
  - [4.1 Path A — "already fresh" reports `0 total in project`](#41-path-a-already-fresh-reports-0-total-in-project)
  - [4.2 Path B — a signalled run is converted into a clean exit reporting 0 files](#42-path-b-a-signalled-run-is-converted-into-a-clean-exit-reporting-0-files)
  - [4.3 The recorded incident — exact match](#43-the-recorded-incident-exact-match)
  - [4.4 Why the runs were signal-killed](#44-why-the-runs-were-signal-killed)
- [5. The index is healthy — positive evidence](#5-the-index-is-healthy-positive-evidence)
- [6. F2 — the genuine coverage gap (real, but NOT the cause)](#6-f2-the-genuine-coverage-gap-real-but-not-the-cause)
- [7. What a correct fix looks like (not applied here)](#7-what-a-correct-fix-looks-like-not-applied-here)
- [8. Honest boundary](#8-honest-boundary)

| Field | Value |
| --- | --- |
| Mission phase | v74 P4 (`docs/mission/v74/MISSION.md`) |
| Authority | §11.4.6 (nothing invented), §11.4.262 (machine evidence), §11.4.292 (reproduce first), §11.4.273 (control-needled instruments), §11.4.201 (false-null vs false-match), §11.4.289 (live evidence) |
| Subject | `lumen index .` in this repository reporting `Done. Indexed 0 files, 0 chunks` |
| Measured at | `main` = `d24ed403`, 2026-12-06T09:28:05Z |
| Instrument | `github.com/ory/lumen` **v0.0.42** (module cache `/home/milosvasic/go/pkg/mod/github.com/ory/lumen@v0.0.42`), binary `/home/milosvasic/go/bin/lumen` |

---

## 1. Verdict

**Lumen is not broken, and "0 files" was never correct.**

The index for this project is **healthy and fully populated**: it holds **1512 files and 21,199 chunks**, every file revision complete (`complete = 1`, zero incomplete), no recorded index error, a recorded root hash, and `lumen search` returns real scored chunks from it. The reported "0 files" does not describe this state.

The `Done. Indexed 0 files, 0 chunks ...` line came from **two separate reporting paths inside `lumen` that both render a healthy, populated index as an empty one**. Both are reporting defects — *false nulls* in the §11.4.201 sense: an instrument returning a confident, plausible, *empty* answer that is indistinguishable from a genuine "there is nothing to index".

| Claim | Truth (measured) |
| --- | --- |
| "Lumen indexed 0 files" | **False.** The index holds 1512 files / 21,199 chunks. |
| "Lumen skips `.sh`" | **True** — and `.sh` is the largest single class. But this does **not** explain 0 files. |
| "0 files is mathematically expected because Lumen supports few languages" | **False.** **1525** in-scope tracked files carry a supported extension. 0 is not expected. |
| "Lumen is broken" | **False.** Index complete, error field empty, search works. |

Two findings, stated separately so neither is used to excuse the other:

- **F1 (defect, the actual cause of the observation):** a *reporting* false-null. Two paths print success-shaped `0 files / 0 chunks`. A populated index is reported as empty.
- **F2 (real but non-causal limitation):** an honest **coverage gap** — `.sh` (1614 files, 41.3 % of in-scope) is not a supported language, so it is never indexed. This is a genuine upstream limitation, **not** the reason 0 files was printed.

The previous worker's last note ("Control experiment PROVES Lumen skips `.sh` files — let me map exactly which extensions it supports") was investigating **F2**, which is true but **cannot** produce 0 — skipping `.sh` still leaves 1525 indexable in-scope files. **F1 is the root cause.**

---

## 2. The REAL supported-extension set (read from source, not guessed)

**Source of truth:** `internal/chunker/languages.go:35–54` — `var supportedExtensions = []string{...}`, exposed by `SupportedExtensions()` at `:55`. It is the *only* such list: `internal/index/index.go:39–45` builds the `supportedExts` set from it, and the walk uses it at `internal/index/index.go:186` via `merkle.MakeSkipWithExtra(projectDir, chunker.SupportedExtensions(), extraSkip)`, enforced by the final filter in `internal/merkle/ignore.go:180` (`return !isDir && !t.extSet[filepath.Ext(relPath)]`).

**Provenance check (§11.4.6):** the installed binary reports `lumen version` = `dev`, so the source could have been the wrong tree. `go version -m /home/milosvasic/go/bin/lumen` prints `mod github.com/ory/lumen v0.0.42 h1:tb+lVRinGIHMET5YHwdVQdq6fcIHx4YXo96kxY/nKh8=`, so the module-cache source read here **is** the source the installed binary was built from. Verified, not assumed.

The complete set — **26 extensions**:

```
.go
.ts .tsx
.js .jsx .mjs
.py
.rs
.rb
.java
.c .h
.cpp .cc .cxx .hpp
.php
.cs
.swift
.dart
.svelte
.md .mdx
.yaml .yml .json
```

**`.sh` is absent.** So are `.bash`, `.zsh`, `.tsv`, `.txt`, `.toml`, `.jsonl`, `.html`, `.sql`, `.template`, and files with no extension.

Note the list includes non-code languages (`.md`, `.yaml/.yml`, `.json`), which is why this docs-heavy repository still indexes well over a thousand files.

---

## 3. How many in-scope files match that set

Scope as declared by the project: `config/lumen/scope.json` allow-list (`scripts tests skills actions config templates plugins progressive .pi`, `root_files: true`), compiled into the generated `.lumenignore` (32 lines, `sha256` header, produced by `scripts/lumen/gen_lumenignore.py`). The `deny` patterns were applied as well.

| Measure | Count |
| --- | --- |
| In-scope tracked files (allow-list + deny applied), any extension | **3905** |
| **In-scope with a SUPPORTED extension** | **1525** |
| In-scope with an UNSUPPORTED extension | 2380 (60.9 %) |
| — of which `.sh` | **1614** (41.3 % of in-scope) |

Per-extension breakdown of the **supported** in-scope files:

| Ext | Files | | Ext | Files |
| --- | --- | --- | --- | --- |
| `.md` | 566 | | `.yaml` | 38 |
| `.json` | 380 | | `.js` | 11 |
| `.py` | 314 | | `.mjs` | 6 |
| `.go` | 202 | | `.ts` | 5 |
| | | | `.yml` | 3 |
| **Total** | | | | **1525** |

Unsupported classes (top): `.sh` 1614, no-extension 457, `.tsv` 66, `.txt` 64, `.toml` 54, `.jsonl` 28, `.gitkeep` 14, `.html` 8, `.in` 8, `.gitignore` 7, `.pdf` 7, `.template` 6.

**Cross-check against Lumen's own instrument (§11.4.273 control needle).** Lumen's debug log records `total_files` for this project — its own count of in-scope *supported* files — as **1508** (last full run) rising to **1512** in the database after the following incremental pass. My independent count of 1525 tracked supported files agrees to within 13 files (99.1 %); the gap is explained by `SkipFiles` entries (`internal/merkle/ignore.go:31`, e.g. `package-lock.json`), `.gitignore` exclusions Lumen also honours, and files added/removed between the run and this census. The instrument can see; the figure is real.

**Therefore: 0 files is NOT mathematically expected.** 1525 files are indexable in scope, and Lumen indexed them.

---

## 4. Root cause: the two reporting false-nulls (F1)

### 4.1 Path A — "already fresh" reports `0 total in project`

Reproduced live, on the current healthy index:

```
$ lumen index .
INFO: Indexing /home/milosvasic/Projects/constitution (model: ordis/jina-embeddings-v2-base-code, dims: 768)
Index is already up to date.
Reason: already fresh
Files: 0 added, 0 modified, 0 removed (0 total in project)
Done. Indexed 0 files, 0 chunks in 425ms.
$ echo $?
0
```

**Mechanism.** On the fresh path `Indexer.EnsureFresh` returns a **zero-valued `Stats{}`**:

```
internal/index/index.go:286-289
	if storedHash == curTree.RootHash {
		hasSentinels, _ := idx.store.HasSentinelFiles()
		if !hasSentinels {
			return false, Stats{}, nil      // <-- TotalFiles never populated
		}
```

`cmd/index.go:163-166` then prints `stats.TotalFiles` unconditionally:

```
fmt.Printf("Files: %d added, %d modified, %d removed (%d total in project)\n",
	stats.FilesAdded, stats.FilesModified, stats.FilesRemoved, stats.TotalFiles)
```

So a correct, up-to-date, 1512-file index prints **`(0 total in project)`**. A reader takes that at face value: "the index is empty". It is not.

### 4.2 Path B — a signalled run is converted into a clean exit reporting 0 files

```
cmd/index.go:294-300
	stats, err = performIndexing(ctx, force, idx, projectPath, p)
	elapsed = time.Since(start).Round(time.Millisecond)
	if err != nil && ctx.Err() != nil {
		// A signal arrived; treat as clean exit.
		logger.Info("indexing cancelled by signal", "project", projectPath)
		err = nil                                  // <-- cancellation swallowed
	}
```

`err == nil`, so the caller falls straight through to the success epilogue:

```
cmd/index.go:165-174   fmt.Printf("Done. Indexed %d files, %d chunks ... in %s.\n", ...)
cmd/index.go:176       return nil                  // -> exit status 0
```

A run **terminated by SIGTERM/SIGINT** therefore prints a success-shaped line with `0 files / 0 chunks` and **exits 0**. It is indistinguishable from "Lumen ran and found nothing".

### 4.3 The recorded incident — exact match

`~/.local/share/lumen/debug.log` (JSON lines, 19 172 lines) for `project=/home/milosvasic/Projects/constitution`:

| When | Outcome | elapsed | indexed | chunks |
| --- | --- | --- | --- | --- |
| 01:08:21 | cancelled by signal | 1m58.712s | 0 | 0 |
| 01:14:47 | cancelled by signal | 4m59.61s | 0 | 0 |
| **01:21:14** | **cancelled by signal** | **5m58.9s** | **0** | **0** |
| 01:22:51 | cancelled by signal | 53.419s | 0 | 0 |
| 01:24:36 | cancelled by signal | 1m40.374s | 0 | 0 |
| **03:11:03** | **completed** | **53m54.364s** | **335** | **10 578** |

The **`5m58.9s`** row is the precise figure the previous worker reported: `Done. Indexed 0 files, 0 chunks in 5m58.9s.` An exact tenth-of-a-second match to a *cancelled* run — this is the observed string, and it was produced by Path B.

The **`1/342`** progress the worker saw is corroborated too: that run recorded `files_added = 68`, `files_modified = 274` → 68 + 274 = **342** files needing work, of which 1 had been processed when the signal arrived. Real work, genuinely in progress, then killed.

The `03:11:03` row is the run that was **allowed to finish**: `indexed_files = 335`, `chunks_created = 10 578`, reason `root hash changed`. Nothing was ever wrong with the indexing.

### 4.4 Why the runs were signal-killed

Not a Lumen fault. Elapsed times of 1m58s, 4m59s, **5m58.9s** (≈ a 6-minute boundary), 53s and 1m40s show externally imposed termination at several different points — the caller's own command timeout / interrupt, not an internal abort. A cold pass over this tree legitimately takes **≈54 minutes** (`53m54.364s` for 335 files / 10 578 chunks, embedding through Ollama). Any caller timeout shorter than that kills it, and Path B then reports the kill as a tidy success with zero files.

Note `scripts/setup.sh:1701` (`hs_run_index "lumen index" "$IDX_TO" lumen index .`) defaults `IDX_TO=0` (= no timeout) and *does* warn on a non-zero exit, so the default `setup.sh` path is not the culprit; the observed kills came from the interactive invocation. Lumen's exit-0-on-signal is what made them invisible.

---

## 5. The index is healthy — positive evidence

| Check | Result |
| --- | --- |
| Index directory | `~/.local/share/lumen/6275552ab2a13425/index.db` (644 112 384 bytes) |
| Project row | `projects.id=1` → `/home/milosvasic/Projects/constitution`, `last_indexed_at 2026-12-06T09:26` |
| `project_files` for this project | **1512** |
| `chunk_defs` for this project | **21,199** |
| Incomplete revisions (`complete=0`) | **0** |
| `project_meta.last_index_error` | **empty** (no index error ever recorded) |
| `root_hash` | recorded (`d9d34567585f5699…`) |
| Extensions in the DB (project 1) | `.md` 560, `.json` 378, `.py` 314, `.go` 201, `.yaml` 38, `.js` 9, `.mjs` 6, `.yml` 3, `.ts` 3 = **1512** |

The in-DB distribution matches Lumen's declared supported set **and** my out-of-band census — no extension mass, and nothing unsupported smuggled in.

Live search (real scored chunks, not an error page):

```
$ lumen search "unchecked throwing call ratchet" --summary -n 2
Found 2 results:
  scripts/issue_sync/prove_failure.py           score=0.52  symbol=main.__call__      (kind=function)
  scripts/issue_sync/tests/test_adapters.py      score=0.44  symbol=Fake+__call__      (kind=function)
```

The earlier probe `lumen search "custody ratchet"` returned `Found 3 results (indexed 6 files)` — i.e. it performed a normal 6-file incremental catch-up and answered. Search-side indexing works too.

---

## 6. F2 — the genuine coverage gap (real, but NOT the cause)

`.sh` is not in Lumen's language set, so **1614 in-scope shell files (41.3 % of in-scope) are never indexed**, and 2380 files (60.9 %) are unindexable by extension in total. That is a material limitation for a repository whose scripts are overwhelmingly shell.

It is honestly a *deliberate limit*, not a bug: Lumen chunks by tree-sitter grammar, and the 26 supported extensions correspond to grammars it ships (`internal/chunker/languages.go` imports the grammar packages above `supportedExtensions`). There is no shell grammar wired in.

**But it is not the explanation for 0 files.** After removing every unsupported file, 1525 files remain — and Lumen indexed them.

---

## 7. What a correct fix looks like (not applied here)

This document diagnoses; it does not patch. Recommendations, upstream first:

1. **`lumen` (upstream, `github.com/ory/lumen`)** — two independent reporting fixes:
   - Path B (`cmd/index.go:296-300`): do not silently convert a signal into success. Either return a non-zero status, or print an explicit `INDEXING CANCELLED after <elapsed>: N/M files pending — the index is PARTIAL`, and never print the `Done. Indexed …` epilogue on that path.
   - Path A (`internal/index/index.go:289`): populate `Stats.TotalFiles` from `curTree` before returning `false, …`, so a fresh index prints its real size instead of `(0 total in project)`.
   Both are pure reporting changes with no effect on indexing behaviour — cheap, and they close the exact false-null that cost this mission a cycle.
2. **This repository** — any wrapper that invokes `lumen index` must budget for a cold pass of ≈54 min, or the pass will be killed and (until (1) lands) misreported as a zero-file success.
3. **Coverage (F2)** — decide deliberately, do not leave implicit: either accept the shell blind spot and record it as a known limit, or add `.sh` coverage upstream (a tree-sitter bash grammar plus `.sh` in `supportedExtensions`). Treating it as invisible is what allowed "Lumen sees nothing" to look plausible.

---

## 8. Honest boundary

- The `5m58.9s` match to a *cancelled* run is exact, so the reported string is attributed with certainty, not by resemblance.
- The support list is read from the source whose module hash matches the installed binary; it is not inferred from behaviour.
- Counts are from `git ls-files` (tracked files) with the project's declared allow/deny applied; Lumen walks the working tree, so its `total_files` (1508/1512) and this census (1525) differ by 13 files. That delta is stated, not smoothed.
- The extension census covers **tracked** files. Untracked-but-present files could add a small number; they cannot change the conclusion, because the DB already holds 1512 real files.
- No `lumen` source was modified and no index was rebuilt for this report; the only commands run against the live index were a freshness check (`lumen index .`, which found it already fresh) and searches.
- Not established here: whether `.sh` support is *planned* upstream, and whether the `--index-timeout` default on any consumer's wrapper is short enough to trigger Path B. Both are follow-ups, not claims.
