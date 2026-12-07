# P4 — Submodule checkout state: 27 of 29 are orphaned copies

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:32:49Z |
| Status | active |

## Table of contents

- [Measured](#measured)
- [Impact](#impact)
- [Why this is not repaired in this change](#why-this-is-not-repaired-in-this-change)
- [Repair procedure (tracked item)](#repair-procedure-tracked-item)
- [Cross-reference](#cross-reference)
- [Appendix — `docs/qa/.../P6_source_read_db.go.txt`: not a defect, an eval input](#appendix-docsqap6_source_read_dbgotxt-not-a-defect-an-eval-input)

## Measured

```
git submodule status | cut -c1 | sort | uniq -c
      2            # initialized
     27 -          # NOT initialized
```

The 27 are not merely un-initialised. Each directory **has content but no `.git`**:

```
submodules/MVT          .dockerignore .github .gitignore ...   .git: MISSING
submodules/continuum    .gitignore AGENTS.md CHANGELOG.md ...  .git: MISSING
```

So `git submodule update --init --recursive` cannot repair them. It fails:

```
fatal: destination path '.../submodules/MVT' already exists and is not an empty directory.
fatal: clone of 'git@github.com:rdkcentral/MVT.git' ... failed
```

## Impact

`CM-HELIX-DEPS-MANIFEST-PRESENT` reports:

```
VERDICT: BLIND (pass=3 fail=0 blind=10 skip_third_party=17 known=0)
BLIND  submodules/llmctl  leaf  own-org repository not checked out
```

This is the §11.4.233(G) **ABSENT/UNINITIALISED** dependency-pointer class. Verified
pre-existing: the gate returns the identical `BLIND (pass=3)` at the commit before this
session's changes. It is not a PASS and must not be reported as one (§11.4.201).

## Why this is not repaired in this change

Repairing means deleting 27 directories and re-cloning. That is destructive:

- §9.2 requires a hardlinked backup before any destructive operation.
- §11.4.287 requires the deletion to go through `safe_rm_rf` with `${VAR:?}` guards.
- Nothing here proves the copies are unmodified; without `.git` there is no way to tell
  whether a directory holds local work that exists nowhere else.

A blind `rm -rf submodules/*` would risk exactly the class of loss §9.2 exists to prevent.

## Repair procedure (tracked item)

For each orphaned directory:
1. Confirm it is unmodified (diff against the upstream ref named in `helix-deps.yaml`).
2. `safe_rm_rf` the directory with an `${VAR:?}`-guarded path.
3. `git submodule update --init -- <path>`.
4. Re-run `cm_helix_deps_manifest_present.sh`; expect `BLIND` count to fall to 0.
5. Record the before/after `pass/fail/blind` triple.

## Cross-reference

- §11.4.31 submodule-dependency-manifest
- §11.4.233(G) dependency-pointer preflight (absent / unfetchable / drifted)
- §11.4.287 destructive-path safeguard
- §9.2 no commit lost

---

## Appendix — `docs/qa/.../P6_source_read_db.go.txt`: not a defect, an eval input

This file is reported by static analysis as having 17 unresolved symbols
(`stateRecord`, `resolveInvocationRelative`, the `go-sqlite3` import, `embed` of
`schema_embed.sql`). It is **not** a defect and must not be "fixed".

Its own manifest explains what it is:

```
| P6 | `P6_source_read_db.go.txt` | 15,535 | 59,610 | A real source file read, `scripts/workable-items/cmd/...` |
```

It is a **captured snapshot of a real source file**, used as an INPUT to the proxy
evaluation — the evaluation asked the proxy to read a real Go file. Its five siblings in
the same directory follow the same pattern and are all data-extended:

```
P1_gate_run.log        P2_red_test_log.txt     P3_gotest_verdicts.txt
P4_findings_ledger.jsonl   P5_codegraph_explore.txt   P6_source_read_db.go.txt
```

P6 alone carries a code extension, which is why an analyser treats a snapshot as live
source. The unresolved symbols live in the file's ORIGINAL module
(`scripts/workable-items/`), not in this directory, and the directory deliberately holds
only evidence.

**Why it is left exactly as-is:**

1. The filename is load-bearing. `MANIFEST.md`, `tools/assert_verdicts.py`,
   `tools/dump_outputs.py`, `tools/measure.py` and two `evidence/*.json` files all
   reference `P6_source_read_db.go.txt` by that exact name, and the manifest pins a sha256
   against it (`1d079d0a…`). Renaming would break the evaluation's reproducibility.
2. Adding `//go:build ignore` was ATTEMPTED and made it worse: excluding the file from the
   build removed its sibling package from scope, producing 17 errors where there had been
   none. That change was reverted byte-for-byte (commit `c5367d2a`).
3. The project's own gate already fences this class: `cm_unchecked_throwing_call_ratchet.sh`
   line 38 — *"L1 captured-evidence — `docs/qa/**`"* — and excludes it by path at line 290.

A static analyser that inspects `docs/qa/**` as live source is reporting on an evidence
artefact. The correct resolution is the analyser fence, which the project already applies
in its own tooling; the artefact itself is correct and unchanged.
