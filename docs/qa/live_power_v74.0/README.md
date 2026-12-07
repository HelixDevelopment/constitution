# Live power-feature validation — v74.0, against a real consumer

**Revision:** 2
**Last modified:** 2026-12-05T15:30:01Z

**Roadmap-Item:** CON-694 · **Branch:** `feat/live-power-v74-qa-evidence`

End-to-end, deterministic validation of the constitution's "power features" **in a real consumer
project**: `/mnt/DATA1TB/projects/llm_catalog` (Go/Python, own build, constitution at
`submodules/constitution`, HEAD `52248269f22d`). Every verdict below is backed by captured output in
`raw/`; a step that could not be run is `SKIP` with a closed reason, never a PASS.

Nothing in the constitution's source was modified. `--yes` was never passed to the release engine.
No destructive probe ran outside a `/tmp` sandbox. The consumer's `git status --porcelain` was
verified byte-identical to its pre-test baseline after every mutating step.

## BROKEN — lead findings

1. **`workable-items validate` anchors evidence paths to the process CWD, not to the DB's root.**
   The *same* DB, the *same* binary: `OK — 616 items, all invariants satisfied` (exit 0) from the
   constitution root, and `173 violation(s)` (exit 1) from the consumer root, every one of them
   `… "docs/qa/con-636/VERIFICATION.md" does not resolve … resolved to
   "/mnt/DATA1TB/projects/llm_catalog/docs/qa/…"`. 173 fabricated closure-evidence failures that
   outrank the real ones — a §11.4.201(1) false-positive refusal. Details: `02_tracker.md`.
2. **`cm_doc_reachability --root <consumer>` cannot run in a consumer (exit 3).** It consumes a
   Python instrument but resolves it **under `--root`**, so pointing it at a consumer yields
   `USAGE — instrument missing: <consumer>/scripts/testing/doc_reachability_report.py`. Without
   `--root` it silently measures the constitution and prints PASS. There is no invocation in which
   it validates a consumer. Exit `3` is also undocumented (header documents 0/1/2). Details:
   `03_gate_suite.md`.
3. **No PreToolUse guard is registered in the consumer.** `guard-destructive-paths.py`,
   `guard-forbidden-commands.sh` and `guard-track-branch-label.sh` are all shipped in the submodule,
   but the consumer has **no settings file at all** (`.claude/` holds `skills/` only). Per §11.4.287
   "shipped, not registered" — the guard protects nothing until an operator wires it.

## Verdicts

| Feature | Exact command (cwd) | Exit | Verdict | Evidence |
| --- | --- | --- | --- | --- |
| Git hooks installed | `ls -l .git/hooks` (consumer) | 0 | PASS — `post-merge` only, sha256 identical to source; submodule `post-checkout` | `raw/01_hooks_inventory.log` |
| Commit-time hook fires | `git commit --only docs/README.md -m …` | 0 | NONE INSTALLED — no `pre-commit`/`commit-msg`; fires nothing by design | `raw/01a_commit_hooks.log` |
| `post-merge` fires under git | `git merge --no-ff` moving the constitution gitlink (linked worktree, shared hooks) | 0 | PASS — hook's own `[post-merge] WARNING:` captured | `raw/01c_postmerge_control.log` |
| `post-merge` → `post_update_hook.sh` body | as above, with an initialized checkout | — | SKIP (`no initialized checkout` in probe worktree; hook states it) | `raw/01c_postmerge_control.log` |
| Consumer tracker exists | `ls docs/workable_items.db` | n/a | ABSENT — no tracker, no `Issues.md`/`Fixed.md` | `raw/02_tracker_discovery.log` |
| Tracker `validate` from consumer cwd | `bin/workable-items validate --db submodules/constitution/docs/workable_items.db` | 1 | **FAIL — instrument defect** (173 fabricated violations) | `raw/02a_validate_full_consumer_cwd.log` |
| Tracker `validate` control (own root) | same command, cwd = constitution | 0 | PASS — 616 items | `raw/02a_validate_control.log` |
| Tracker `add` → `validate` | `add Task normal --db /tmp/scratch.db …`; `validate` | 0 / 0 | PASS — 616 → 617 items; live DB untouched | `raw/02b_add_validate.log` |
| `cm_doc_reachability` default | `bash cm_doc_reachability.sh` | 0 | PASS but **measures the constitution** (`root=…/submodules/constitution`) | `raw/03_gates_cwd_consumer.log` |
| `cm_doc_reachability --root <consumer>` | `bash cm_doc_reachability.sh --root <consumer>` | 3 | **BROKEN** — instrument resolved under `--root` | `raw/03b_gate_root_seam.log` |
| `cm_script_docs_ratchet` default | `bash cm_script_docs_ratchet.sh` | 0 | PASS (constitution scope) | `raw/03_gates_cwd_consumer.log` |
| `cm_script_docs_ratchet --root <consumer>` | `--root <consumer>` | 1 | FAIL — `RATCHET_BASELINE_MISSING` (consumer config gap) | `raw/03c_gates_root_consumer.log` |
| `cm_docs_composite_sync` | `bash cm_docs_composite_sync.sh [--root <consumer>]` | 2 | SKIP (UNVERIFIED) — export switch OFF (`constitution-default`) | `raw/03_gates_cwd_consumer.log`, `raw/03c_gates_root_consumer.log` |
| `cm_gate_ledger_ratchet` | `bash cm_gate_ledger_ratchet.sh` | 0 | PASS — `unimplemented=0 baseline=0` | `raw/03_gates_cwd_consumer.log` |
| `cm_python_lint_ratchet` default | `bash cm_python_lint_ratchet.sh` | 0 | PASS — `2755 <= 2980` (312 files) | `raw/03_gates_cwd_consumer.log` |
| `cm_python_lint_ratchet --root <consumer>` | `--root <consumer>` | 1 | FAIL — `RATCHET_BASELINE_MISSING`; `submodules/` correctly fenced | `raw/03c_gates_root_consumer.log` |
| Release engine, no flags | `bash release_all.sh </dev/null` (consumer) | 2 | PASS — refuses: no version tag to derive from | `raw/04_release_dryrun.log` |
| Release engine requires `--yes` | `bash release_all.sh --release </dev/null` (no `--yes`, no TTY) | 2 | PASS — derives `v73.9`, prints DRY RUN, refuses `re-run with --yes`; HEAD + tag count unchanged | `raw/04b_release_refuses_without_yes.log` |
| `safe_rm_rf` empty variable | `safe_rm_rf ""` (sandbox) | 2 | PASS — REFUSED (empty) | `raw/05_safe_rm_sandbox.log` |
| `safe_rm_rf` `$HOME` | `safe_rm_rf "$HOME"` (sandbox home) | 2 | PASS — REFUSED (home directory) | `raw/05_safe_rm_sandbox.log` |
| `safe_rm_rf` ancestor of `$HOME` | `safe_rm_rf "$(dirname "$HOME")"` | 2 | PASS — REFUSED (ancestor of a home) | `raw/05_safe_rm_sandbox.log` |
| `safe_rm_rf` `/`, `/usr` | `safe_rm_rf "/"` / `"/usr"` | 2 / 2 | PASS — REFUSED | `raw/05_safe_rm_sandbox.log` |
| `safe_rm_rf` relative path | `safe_rm_rf reltest/sub/deeper` | 99 | PASS — resolved then judged (spec-conformant, not refused) | `raw/05b_relative_precise.log` |
| `safe_rm_rf` control | `safe_rm_rf /tmp/lpv74/sbx/victim` | 99 | PASS — reaches `rm` (fake), so refusals are real | `raw/05_safe_rm_sandbox.log` |
| CodeGraph wrapper present + `--no-watch` | `ARGS=(serve --mcp --no-watch --no-telemetry …)` | — | PASS — contract, not default | `raw/06a_codegraph_lumen_inventory.log` |
| CodeGraph MCP live | stdio `initialize` + `tools/list` via the wrapper | 0 | PASS — `codegraph_explore`, v1.6.4; 228 MB consumer index | `raw/06b_codegraph_handshake.log` |
| Lumen registered for the consumer | `cat .mcp.json` | — | ABSENT — `codegraph` only | `raw/06a_codegraph_lumen_inventory.log` |
| Lumen backend health | `ory-lumen health_check` | OK | PASS — ollama + jina-embeddings-v2-base-code | transcript in `06_codegraph_lumen.md` |
| Lumen search over the consumer | `lumen search "<q>"` | 124 | SKIP — timeout; control root also 124, so no discrimination | `raw/06h_lumen_search2.log` |
| Lumen index status | `ory-lumen index_status` | — | UNVERIFIED — self-contradictory (`Files: 0` vs `Indexed: 184`, `Last indexed: never`) | `06_codegraph_lumen.md` |
| Consumer update check | `bash submodules/constitution/scripts/update_constitution.sh --check` | 0 | PASS — `UPDATE_AVAILABLE=no`, reason given | `raw/07_update_check.log` |

## What is NOT wired in a consumer

Measured, not inferred (`raw/08_setup_seeded.log`, `raw/09_guards_registration.log`):

- **No PreToolUse guards**: no `.claude/settings.json`, no `.claude/settings.local.json`. The
  destructive-path, forbidden-command and track/branch-label guards are shipped but unregistered —
  they fire on nothing in this consumer.
- **No tracker**: no `docs/workable_items.db`, no `docs/Issues.md`, `docs/Issues_Summary.md`,
  `docs/Fixed.md`. Every CLI verb requires an explicit `--db`; there is no consumer default and no
  project-root discovery. `add` therefore has no consumer database to write to.
- **No ratchet baselines**: `docs/findings/script_docs_ratchet.tsv` and
  `docs/findings/python_lint_ratchet.tsv` are absent, so both ratchets FAIL in a consumer with
  `RATCHET_BASELINE_MISSING`.
- **No `scripts/testing/`**, which is why `cm_doc_reachability --root` refuses (exit 3) — the
  instrument it consumes is not there, and it does not fall back to the constitution's copy.
- **No `docs/context/doc_export.policy`**, so `cm_docs_composite_sync` is permanently
  `SKIPPED (UNVERIFIED)` in a consumer.
- **No `docs/qa/`** directory of its own — this evidence lives in the constitution repository.
- **Lumen is not registered** in the consumer's `.mcp.json` (CodeGraph is), and its consumer index is
  not usable: searches time out and `index_status` contradicts itself.
- **No commit-time hook**: the install set is `post-merge` (parent) + `post-checkout` (submodule)
  only. A consumer wanting a commit-time gate must wire the shipped
  `pre-commit-submodule-pin-not-downgraded` callable itself.
- **CLI surface differs from the published documentation**: `scripts/workable-items/workable-items`
  does not exist (the binary is `bin/workable-items`) and there is no `list` subcommand
  (`report --db` is the read verb).

## Method and safety

- All commands ran in the consumer; mutating steps were reverted and verified byte-identical
  (`git status --porcelain` diffed against the pre-test baseline after each one).
- The merge/hook test ran in a linked worktree of the consumer (shared `.git/hooks`), so the real
  hook was exercised without touching the consumer's branch or history; worktree and probe branches
  removed and verified.
- The `safe_rm_rf` probe used a PATH-shadowed fake `rm` (logs, exits 99) and a sandbox home, so no
  deletion could occur even under a library bug.
- The tracker mutation ran on a `/tmp` copy; the live DB's sha256 is unchanged.
- `release_all.sh --yes` was never passed; `~/.pi`, `~/.claude` and `~/.config` were never touched.
