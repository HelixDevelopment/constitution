# Independent review: `scripts/setup.sh` (2026-12-04)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:19:30Z |
| Status | active |

## Table of contents

- [Findings](#findings)
- [What I verified and how](#what-i-verified-and-how)
- [UNCONFIRMED](#unconfirmed)

VERDICT: GO

## Findings

| id | severity | finding_layer | file:line | finding | reproduction |
|----|----------|---------------|-----------|---------|--------------|
| F1 | nit | source-defect | scripts/setup.sh:727 | `--repo-url=` (empty value) is not rejected at parse time, unlike `--dir=`/`--project-root=` (line 723) and `--ref=` (line 725) which both `[ -n "$VALUE" ] || return 2`. The empty string is pushed into `URLS`, then into `cand`, then probed, producing a confusing "not reachable: " (blank) and "no upstream answered (tried 1)". No data is touched and the exit is correctly non-zero (1), so it is a message-quality gap, not a safety gap. | `git init t; cd t; bash setup.sh --bootstrap --repo-url= --yes` → "! not reachable: " then "✗ no upstream answered (tried 1). Nothing was changed." |
| F2 | nit | source-defect | scripts/setup.sh:411 | `hs_probe()` runs `git ls-remote` on the candidate URL WITHOUT `-c protocol.file.allow=always`, while the actual `git submodule add` later passes exactly that override for local `file://` URLs (`fo=(-c protocol.file.allow=always)`). A `--repo-url file://...` could be reported unreachable at the probe stage even though the subsequent add would allow it, on any host whose git config restricts the file protocol. Not reproduced as a live failure on this host (its `git config --get protocol.file.allow` returns `always`), so this is an observed code inconsistency, not a demonstrated break. | Observed by reading both call sites; on a host with `protocol.file.allow=user`/`never`, `git ls-remote file:///other-user-owned-repo` fails at the probe while `git -c protocol.file.allow=always submodule add file://…` succeeds. UNCONFIRMED as an end-to-end failure. |

## What I verified and how

Read `scripts/setup.sh` (1739 lines) in progressive slices and `scripts/install.sh` (91 lines) in full. Every hypothesis below was checked against the source, then reproduced in throwaway `mktemp -d` fixtures under `/tmp` — never against this repo or a real home; the repository was not modified.

1. **Destructive ops / rollback scope** — `hs_rollback_add` refuses (returns 1, touches nothing) when `dir_pre != 0`. Reproduced: a pre-existing `submodules/constitution/keep.txt` survived a refused install unchanged; a pre-existing directory that is itself a git repo (the `submodule add` adoption hazard) was refused, not adopted. `rm -rf -- "${root:?}/submodules/constitution"` (line 617) is gated by `[ "$rel" = submodules/constitution ]` and the `dir_pre` guard; `rm -rf -- "${mod:?}"` is gated by `case "$mod" in /*/modules/?*)`.
2. **Foreign-repo rollback** — fed `--repo-url file://<non-helix repo>`: identity check fired after `git submodule add`, rollback ran, and the project was left with no `.gitmodules`, no `submodules/constitution`, no `.git/modules`, and an empty `git status --porcelain` (no orphan gitlink).
3. **`--ref` rollback** — `--ref does-not-exist` printed "nothing was installed" and left no orphan gitlink, no `.gitmodules`, no `.git/modules`.
4. **Trust boundary** — identity (`hs_is_helix_const`, helix header in first 8 lines) is re-checked after every content-producing action (init, add, ref checkout, update) and *before* any foreign script runs; carriers (`agent_carriers.list`) and nested-submodule paths (`helix-deps.yaml` × `.gitmodules` intersection) are constrained against path traversal (validated `^[A-Za-z0-9][A-Za-z0-9_.-]*\.md$`, and `grep -qxF` against `.gitmodules`-declared paths).
4b. **Credential handling** — reproduced: `--repo-url 'https://secret-token@host/…'` was refused with the token redacted (`hs_clean_url` strips userinfo and query). `--repo-url -foo` (option injection) was refused by `hs_refuse_dash`.
5. **Inheritance / stale blocks** — `hs_has_inherit` only counts a pointer that resolves to the real checkout; a stale block (dangling `@legacy/constitution/…`) is detected as *not* inheriting and replaced at the top, keeping all other bytes. Reproduced for both the `@path` form and the AGENTS-style `> Base agent rules:` form.
6. **Carrier writes (idempotency / no corruption)** — reproduced byte-idempotency (sha256 stable across re-runs); no-trailing-newline input preserved; UTF-8 BOM preserved as first bytes; mixed CRLF preserved (`# Header\r`, `line two\r` intact); content after the block is the original bytes. Fresh create, prepend, and stale-replace all behave as documented.
7. **Fail-open reads** — `hs_dir_is_empty` (unlistable dir ⇒ NOT empty), `hs_is_helix_const` (unreadable file ⇒ not ours), `hs_has_inherit` (unreadable/grepless ⇒ not inheriting), `hs_registered` (no `.gitmodules` ⇒ not registered) all fail closed.
8. **Exit codes** — `FAILS` drives verdict; hook-installer failure, update failure, carrier failure, manifest invalid, and missing nested submodules all flow into `chk bad` → non-zero exit (3 on update failure, else 5). Indexing failures are warnings by design (documented). Reproduced exit-1 on foreign-repo/no-upstream/`--ref`-miss, exit-3 on pre-existing-path refusal, exit-0 on a clean install.
9. **Empty variables near rm/mv** — all `rm -rf/-f`, `rmdir`, `mv` uses are guarded (`:?`, case patterns, non-empty guards, or `pu_lock_mine`); grep'd every instance in both files.
10. **Codegraph "finished" honesty** — `hs_run_codegraph` probes the writer's own `--help` for `--wait`; without it the run is reported "not claimed finished"; a timeout (124/137) is "gave up WAITING … not claimed finished". `--wait` is a real flag in `scripts/codegraph/codegraph_safe.sh` (header line 51, parser line 269), and `HS_CG_EXIT_DOC` matches the writer's documented exit codes.
11. **Spaces in paths** — installed successfully into a project dir named "proj with spaces"; gitlink (160000) and `.gitmodules` correct.

## UNCONFIRMED

- F2 could not be reproduced as an end-to-end failure (this host allows the file protocol); it is reported as a code inconsistency.
- I did not run the repo's own test suites, did not exercise the legacy-mode hook installer end-to-end against the real constitution (needs its own hooks; the hook-scope checks live in `scripts/lib/hook_install.sh`, out of scope), and did not test live network/update paths against real remotes.
- The identity marker is textual (a forged "Helix Constitution" header passes) — a documented design limit, not a cryptographic signature; worth restating, not a defect.

SUBSTRATE: deepseek/deepseek-v4-pro (not Opus; recorded per D28)
