# P4 — Submodule checkout state: 27 of 29 are orphaned copies

**Revision:** 2
**Last modified:** 2026-12-06T09:32:49Z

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
