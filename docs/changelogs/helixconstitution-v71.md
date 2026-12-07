# Release log — helixconstitution-v71

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (13)](#features-13)
  - [Fixes (41)](#fixes-41)
  - [Performance (1)](#performance-1)
  - [Documentation (7)](#documentation-7)
  - [Tests (7)](#tests-7)
  - [Chores and maintenance (2)](#chores-and-maintenance-2)
  - [Other changes (13)](#other-changes-13)
- [Full commit list (84 commits, newest first)](#full-commit-list-84-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v71` |
| Commit | `0b94dfce9c46ac997bdc6b4684ae52aae3bcb50a` |
| Date | 2026-10-23T23:30:51+02:00 |
| Previous release | `helixconstitution-v70` |
| Commits in range | 84 |
| Footprint | 295 files changed, 43476 insertions(+), 8738 deletions(-) |

## Changes by type

### Features (13)

- **constitution**: Jev decision layer — §11.4.279–286, gates, bootstrap, tests (helixconstitution-v71 candidate) (`089f789444`)
- **deps**: mandatory helix-deps.yaml in every own-org repo — canonical engine, gates, docs; hub engines resolve flat (§11.4.31, §11.4.28(C)) (`1a21952ee1`)
- **skills**: label-sync skill (live label prefix rule, alias switching, troubleshooting) + register.sh (`4237c00a48`)
- **label-sync/adapters**: CLI-agent adapters (kimi, opencode, crush, aider, codex, gemini, qwen) + generic wrapper + idempotent install_adapters.sh, hermetic + real-agent tests, 15-mutant proof, CM-LABEL-SYNC-ADAPTERS gate, ADAPTERS.md (`7c77547c1f`)
- **label-sync/mcp**: read-after-write ordering for pipelined calls, launcher, mcp config, 11-mutant proof, CM-LABEL-SYNC-MCP gate + mutation test, MCP.md (`51c2d64b6d`)
- **label-sync**: idempotent settings.json installer + post_update_hook step 4c (dry-run default) (`9efc914492`)
- **label-sync**: Claude Code hooks (SessionStart/UserPromptSubmit/Agent register/Subagent*/Stop/SessionEnd), alias-switch signal, request-ledger auto-capture, toolkit wrapper (`f9e833e5ac`)
- **label-sync/mcp**: label-mcp stdio JSON-RPC server (protocol 2024-11-05) on the CORE packages, tests-first (`5bc50a3380`)
- **label-sync/render**: labelrun exec-free supervisor (exact exit codes, signal forward, cleanup) (`4913d99acb`)
- **label-sync/render**: shell integration (bash tested; zsh/fish UNCONFIRMED) + secret-safe hook worker (`b267610c0f`)
- **label-sync/render**: statusline + title + tmux-status + watch-labels + shared lib (`ecb0283a98`)
- **label-sync**: wrapper, CONTRACT/README, mutation proof, CM-LABEL-SYNC-CORE gate (`a478e6e836`)
- **label-sync**: Go core — state store, bus, label grammar, labelctl + label-busd (tests-first) (`5f3be373d5`)

### Fixes (41)

- **helix-deps**: re-sync anti_bluff, token_optimizer, llmctl refs to the gitlinks main advanced in cascade 94b8836 (`4c5ae2326c`)
- **label-sync/adapters**: a signal is forwarded only after the child reports ready (USR1) — the spawn-window TERM was lost 11/300 (root cause of the unexplained adapter-prover control failure) (`a4a210ea5d`)
- **label-sync/core prover**: sweep_ignores_age retargeted — 9c75e88 renamed the sweep age to `age`, the mutant's anchor rotted (NOT-APPLIED, prover exit 2) (`75581fc124`)
- **post-update-hook**: step-1 changed-file list NUL-safe — git diff -z (no quotePath), glob-free dedupe, no echo|cut (re-review 3 finding 8, whole class) (`cbba97732a`)
- **label-sync/render**: coalesce cd storms to one refresh worker per shell; refresh state goes with the swept shell (re-review 3 finding 9; reviewer R03/R04) (`7920cc24c7`)
- **label-sync/hooks**: content-digest binary staleness; MCP walk-up needs .mcp.json; array/NUL-safe keys and dedupe; every skill attempted, hook-install failure is an ERROR (re-review 3 findings 2-6, 8; reviewer R01/R02/R06) (`53bdf52363`)
- **label-sync/core**: upgrade path — unknown fields carried through, `labelctl repair`, bounded sweep for unknown/foreign PID namespaces (re-review 3 finding 1) (`9c75e882a5`)
- **label-sync/mcp prover**: a non-compiling mutant is UNDETERMINED with exit 2, like the other four provers (re-review finding 8) (`06e2b02b39`)
- **label-sync/adapters**: a signal in the spawn window reaches the agent (re-review finding 7) (`256979b307`)
- **label-sync/render**: shell refreshes are ordered and retried once (re-review finding 6) (`d7a76bb942`)
- **label-sync/hooks,post-update,launchers**: errexit inside every step, MCP launcher finds the project root, <synthetic> never a model, staleness keyed on the source tree, inert fault seams (re-review findings 1, 3, 4, 5, 11) (`4bf3cfc9b2`)
- **label-sync/core,busd**: never sweep an entity from another PID namespace; busd address guards tested; gofmt (re-review findings 2, 9, 10) (`e41d76d8c5`)
- **label-sync/hooks**: 12 mutants for the review-2 fixes, run_step isolation proven, equivalent post-hook mutants retargeted, hook kills need an assertion (`359db9cba8`)
- **label-sync/mcp**: pid range checked at the argument layer; prover M8 re-proven, M12-M14 added, kill needs a FAIL line (`4597875ecf`)
- **label-sync/prove_mutations**: a kill needs a failing assertion; non-compiling mutants are UNDETERMINED (review-2 finding 5) (`318affb781`)
- **label-sync/render**: shell label follows cd / git checkout; statusline session preference tested; C2 deterministic (review-2 findings 8, 11, C2) (`564276d396`)
- **label-sync/adapters,skill**: idempotent exact-rollback config edits, 0600 backups, Ctrl-C reaches the agent once, traps before register, quoted paths, no option hang, truthful skill (adapters review A, B, F, H, I, K + N8/N9) (`c2f6b3cb15`)
- **label-sync/hooks,labeler,post-update**: ')' branches, honest pinned wording, model switch survives, step isolation, MCP path, adapters step, per-checkout cache, gate exit 2 (review-2 findings 1, 2, 3, 10, 13, L; adapters review C, D, E, L) (`47353b6e08`)
- **helix-deps**: refs equal their gitlinks (continuum 4639347, docs_chain 8e0abe0, design-toolkit 4ddc964) + CM-HELIX-DEPS-REF-MATCHES-GITLINK gate (adapters review finding G) (`fd3f71ca9a`)
- **label-sync/core,mcp**: bounded stale sweeper, explicit alias pins, patch ids + pid range validated, MCP line cap (review-2 findings 4, 7, 9, 12; adapters review J, N1) (`89d8f715e4`)
- **label-sync/busd**: bind before recording bus.addr, no stale addr, hello size limit, exit 3 for a second instance (review-2 findings 6, 14) (`edb66153a2`)
- **post_update_hook**: step 4b never aborts the hook before step 4c (`c4b74082ba`)
- **label-sync/installer**: preserve operator customisation, symlinks, mode; refuse unsafe paths and double scopes; locked RMW (review findings 8, 5, 7) (`dcf3ef8e13`)
- **post_update_hook**: install_hooks never aborts the run; real hooks dir; only git hook names (review finding 6) (`3811c36fde`)
- **label-sync/render**: a user's DEBUG trap is really chained (was silently dropped); D13b decision test (findings 6, 9) (`137318d0f4`)
- **label-sync/hooks**: SessionStart's own model field wins; zsh-safe wrapper probe (review finding 11) (`d9ef36afcd`)
- **label-sync/ledger**: no silent loss of large prompts; opt-in path; secrets redacted; bounded twin (review findings 2, 7, 11) (`361cb9dc25`)
- **label-sync/hooks**: no guessed subagent pairing; idempotent under double firing (review findings 4, 5) (`4764a3b40e`)
- **gates**: CM-LABEL-SYNC-RENDER exits 2 when jq/go/python3 is absent (was PASS rc 0); structural-only says so; ARGV0-ONLY policy checks (finding 10) (`b5434000e4`)
- **label-sync/hooks**: pin each session to its derived alias; bounded lock wait (review findings 1, 9) (`1d880f0c06`)
- **label-sync/render**: labelrun child no longer inherits SIGINT/SIGQUIT ignored; no double Ctrl-C (finding 4) (`b8480a2c4c`)
- **label-sync/render**: argv0-only secret policy, $_/errexit-safe hooks, no exported salt, plain terminals follow the active alias (findings 3, 6, 7 + core FIX-A) (`a2fc0e13ab`)
- **label-sync/render**: one strict locale-independent sanitiser for every renderer output (review finding 2) (`db5a1e52f7`)
- **label-sync/hooks**: validate stdin ids, never rm a stdin-derived path (review finding 3) (`eca0894bb7`)
- **gates**: CM-LABEL-SYNC-CORE exits 2 when go/grep/find absent (was PASS rc 0); e2e asserts derived binding + injection stripping (finding 10) (`84d8b489ea`)
- **label-sync/bus**: socket fallback also tries /tmp when $TMPDIR is long; tests resolve the socket instead of assuming <dir>/bus.sock (`5615407f5a`)
- **labelctl**: sanitised output, id validation rc1, --lock-timeout rc2, update --clear, --derive pins without reading active (findings 1,2,11) (`d3b83e1baf`)
- **label-sync/bus,busd**: one shared hub subscription, short socket fallback + bus.addr, 0600-from-birth socket, busd tests (findings 5(iv),9,10) (`7fe49fbca9`)
- **label-sync/state**: derived binding, compaction, offset-indexed reads, reaping, pid start-time, bounded lock, fsync seam (findings 1,5,8,9,10) (`e15cd0bfa1`)
- **label-sync/label**: strip C0/DEL/C1/bidi/invalid UTF-8, cap fields at 128 runes, ValidID grammar (review finding 2) (`b2ab381390`)
- **label-sync/adapters**: real-agent test no longer leaks the opencode server (exec so the recorded pid is opencode itself) (`a466333133`)

### Performance (1)

- **label-sync/hooks**: drop redundant spawns from the hot path (`77d8f31d8a`)

### Documentation (7)

- **label-sync**: re-run battery recorded (REVIEW-FIXES review 4); finding-8 class extension, prover anchor rot and the adapter control-failure root cause documented; HOOKS 530 assertions / 69 mutants (`4ea4d74b60`)
- **label-sync**: re-review 3 recorded (REVIEW-FIXES review 4, commits table), RENDERERS 185 cases, MCP.md client re-measurement, CONTRACT/HOOKS rev 5; reviewer R05 mutant bincache_always_stale (re-review 3 finding 7) (`7663dda92c`)
- **label-sync**: re-review round recorded (REVIEW-FIXES review 3, finding-12 correction, upstream 5082389 note); MCP/CONTRACT/HOOKS/RENDERERS/ADAPTERS/README updated (`32f02a937f`)
- **label-sync**: HOOKS.md revision 2 — confirmed payloads, binding, ledger policy, installer flags, findings table (review finding 11) (`988cb5b117`)
- **label-sync**: RENDERERS.md rev 2 — claims match tested behaviour (finding 11) (`c79c28f185`)
- **label-sync**: CONTRACT rev 2 — derived binding rule, sanitising + id grammar, compaction/base.json, bus.addr fallback, real staleness bound, kill -9 leftovers, lock timeout, update --clear (finding 11) (`2377200e82`)
- **label-sync**: RENDERERS.md install instructions (text only) + honest boundary (`81d406e0ab`)

### Tests (7)

- **label-sync**: step 4c refusal asserted as a warning (kills posthook_4c_aborts_hook); adapter prover prints its control FAILs; re-run battery recorded (`720cad88bf`)
- **label-sync/hooks**: 36-mutant paired proof incl. the six review survivors (review finding 10) (`158d1ddc1c`)
- **label-sync/render**: 23-mutant proof incl. every review survivor; 23/23 KILLED (finding 9) (`643166b404`)
- **label-sync/render**: review-finding cases G0-G30, D12-D13, C11-C14; honest labeler stub (findings 2,3,4,6,7 + FIX-A C4) (`a9e8b8d39b`)
- **label-sync**: 37-mutant paired-mutation proof (original 6 + review survivors + every new mechanism); bounded legacy-watch test (`9d37b3e8bb`)
- **label-sync/render**: 8-mutant paired-mutation proof + CM-LABEL-SYNC-RENDER gate with its mutation test (`09fd7d8be6`)
- **label-sync/render**: tests-first suite for statusline/title/shell/labelrun/watch/tmux renderers (78 cases) (`682c90307d`)

### Chores and maintenance (2)

- **pin**: claude_toolkit -> adae02d (claude_toolkit-1.32.0); ships the jev-* scripts the §11.4.281 bootstrap wires (`f72b8a31fd`)
- **pin**: claude_toolkit -> 1f6dad3 (flat, helix-deps.yaml); hub and manifest gates green; text matches measured state (`5f8503b4f4`)

### Other changes (13)

- release(helixconstitution-v71): README badge row at fixed point (twins 7/7 current) + README twins (`0b94dfce9c`)
- release(helixconstitution-v71): computed badges, final CHANGELOG, regenerated .html/.pdf/.docx twins (§11.4.65) (`aa5072ae50`)
- merge: origin/main (4c5ae23, label-sync) into feat/hub-engines-single-source (`a3d80ce94b`)
- merge: github/main (4bcb512) into feature/label-sync — helix-deps.yaml: identical refs on both sides (8e0abe0, 4639347, 4ddc964), kept main's re-synced comments (`511c5d44ea`)
- Auto-commit 1792533304281 (`4bcb512361`)
- Auto-commit 1792533202350 (`1624c1609d`)
- Auto-commit 1792532800249 (`a52190f4cc`)
- Auto-commit 1792532237054 (`8a604628eb`)
- Auto-commit 1792531360277 (`0876bb213b`)
- cascade: chore(submodules): fast-forward 12 behind-only submodules to their remotes (Containers, anti_bluff, token_optimizer, HelixQA + 8 helixqa siblings) and commit the pointers; operator request: ATM-1316 exports (`94b8836731`)
- docs(label-sync)+provers: review-2 fix record (REVIEW-FIXES.md), contract/hooks/adapters/MCP/renderers revisions; render and adapter kills need an assertion (`6dfc57abf2`)
- merge: integrate upstream main (2e70099) into feature/label-sync (`3d002e62d6`)
- test+docs(label-sync): hooks suite (205 assertions), 10-mutant proof, CM-LABEL-SYNC-HOOKS gate + mutation test, HOOKS.md (`c79d378870`)

## Full commit list (84 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `0b94dfce9c` | 2026-10-23 | release(helixconstitution-v71): README badge row at fixed point (twins 7/7 current) + README twins |
| `aa5072ae50` | 2026-10-23 | release(helixconstitution-v71): computed badges, final CHANGELOG, regenerated .html/.pdf/.docx twins (§11.4.65) |
| `f72b8a31fd` | 2026-10-23 | chore(pin): claude_toolkit -> adae02d (claude_toolkit-1.32.0); ships the jev-* scripts the §11.4.281 bootstrap wires |
| `089f789444` | 2026-10-23 | feat(constitution): Jev decision layer — §11.4.279–286, gates, bootstrap, tests (helixconstitution-v71 candidate) |
| `5f8503b4f4` | 2026-10-22 | chore(pin): claude_toolkit -> 1f6dad3 (flat, helix-deps.yaml); hub and manifest gates green; text matches measured state |
| `a3d80ce94b` | 2026-10-22 | merge: origin/main (4c5ae23, label-sync) into feat/hub-engines-single-source |
| `1a21952ee1` | 2026-10-22 | feat(deps): mandatory helix-deps.yaml in every own-org repo — canonical engine, gates, docs; hub engines resolve flat (§11.4.31, §11.4.28(C)) |
| `4c5ae2326c` | 2026-10-21 | fix(helix-deps): re-sync anti_bluff, token_optimizer, llmctl refs to the gitlinks main advanced in cascade 94b8836 |
| `511c5d44ea` | 2026-10-21 | merge: github/main (4bcb512) into feature/label-sync — helix-deps.yaml: identical refs on both sides (8e0abe0, 4639347, 4ddc964), kept main's re-synced comments |
| `4bcb512361` | 2026-10-20 | Auto-commit 1792533304281 |
| `1624c1609d` | 2026-10-20 | Auto-commit 1792533202350 |
| `a52190f4cc` | 2026-10-20 | Auto-commit 1792532800249 |
| `8a604628eb` | 2026-10-20 | Auto-commit 1792532237054 |
| `0876bb213b` | 2026-10-20 | Auto-commit 1792531360277 |
| `94b8836731` | 2026-10-20 | cascade: chore(submodules): fast-forward 12 behind-only submodules to their remotes (Containers, anti_bluff, token_optimizer, HelixQA + 8 helixqa siblings) and commit the pointers; operator request: ATM-1316 exports |
| `4ea4d74b60` | 2026-10-15 | docs(label-sync): re-run battery recorded (REVIEW-FIXES review 4); finding-8 class extension, prover anchor rot and the adapter control-failure root cause documented; HOOKS 530 assertions / 69 mutants |
| `a4a210ea5d` | 2026-10-15 | fix(label-sync/adapters): a signal is forwarded only after the child reports ready (USR1) — the spawn-window TERM was lost 11/300 (root cause of the unexplained adapter-prover control failure) |
| `75581fc124` | 2026-10-15 | fix(label-sync/core prover): sweep_ignores_age retargeted — 9c75e88 renamed the sweep age to `age`, the mutant's anchor rotted (NOT-APPLIED, prover exit 2) |
| `cbba97732a` | 2026-10-15 | fix(post-update-hook): step-1 changed-file list NUL-safe — git diff -z (no quotePath), glob-free dedupe, no echo\|cut (re-review 3 finding 8, whole class) |
| `7663dda92c` | 2026-10-15 | docs(label-sync): re-review 3 recorded (REVIEW-FIXES review 4, commits table), RENDERERS 185 cases, MCP.md client re-measurement, CONTRACT/HOOKS rev 5; reviewer R05 mutant bincache_always_stale (re-review 3 finding 7) |
| `7920cc24c7` | 2026-10-15 | fix(label-sync/render): coalesce cd storms to one refresh worker per shell; refresh state goes with the swept shell (re-review 3 finding 9; reviewer R03/R04) |
| `53bdf52363` | 2026-10-15 | fix(label-sync/hooks): content-digest binary staleness; MCP walk-up needs .mcp.json; array/NUL-safe keys and dedupe; every skill attempted, hook-install failure is an ERROR (re-review 3 findings 2-6, 8; reviewer R01/R02/R06) |
| `9c75e882a5` | 2026-10-15 | fix(label-sync/core): upgrade path — unknown fields carried through, `labelctl repair`, bounded sweep for unknown/foreign PID namespaces (re-review 3 finding 1) |
| `720cad88bf` | 2026-10-15 | test(label-sync): step 4c refusal asserted as a warning (kills posthook_4c_aborts_hook); adapter prover prints its control FAILs; re-run battery recorded |
| `32f02a937f` | 2026-10-14 | docs(label-sync): re-review round recorded (REVIEW-FIXES review 3, finding-12 correction, upstream 5082389 note); MCP/CONTRACT/HOOKS/RENDERERS/ADAPTERS/README updated |
| `06e2b02b39` | 2026-10-14 | fix(label-sync/mcp prover): a non-compiling mutant is UNDETERMINED with exit 2, like the other four provers (re-review finding 8) |
| `256979b307` | 2026-10-14 | fix(label-sync/adapters): a signal in the spawn window reaches the agent (re-review finding 7) |
| `d7a76bb942` | 2026-10-14 | fix(label-sync/render): shell refreshes are ordered and retried once (re-review finding 6) |
| `4bf3cfc9b2` | 2026-10-14 | fix(label-sync/hooks,post-update,launchers): errexit inside every step, MCP launcher finds the project root, <synthetic> never a model, staleness keyed on the source tree, inert fault seams (re-review findings 1, 3, 4, 5, 11) |
| `e41d76d8c5` | 2026-10-14 | fix(label-sync/core,busd): never sweep an entity from another PID namespace; busd address guards tested; gofmt (re-review findings 2, 9, 10) |
| `6dfc57abf2` | 2026-10-14 | docs(label-sync)+provers: review-2 fix record (REVIEW-FIXES.md), contract/hooks/adapters/MCP/renderers revisions; render and adapter kills need an assertion |
| `359db9cba8` | 2026-10-14 | fix(label-sync/hooks): 12 mutants for the review-2 fixes, run_step isolation proven, equivalent post-hook mutants retargeted, hook kills need an assertion |
| `4597875ecf` | 2026-10-14 | fix(label-sync/mcp): pid range checked at the argument layer; prover M8 re-proven, M12-M14 added, kill needs a FAIL line |
| `318affb781` | 2026-10-14 | fix(label-sync/prove_mutations): a kill needs a failing assertion; non-compiling mutants are UNDETERMINED (review-2 finding 5) |
| `564276d396` | 2026-10-14 | fix(label-sync/render): shell label follows cd / git checkout; statusline session preference tested; C2 deterministic (review-2 findings 8, 11, C2) |
| `c2f6b3cb15` | 2026-10-14 | fix(label-sync/adapters,skill): idempotent exact-rollback config edits, 0600 backups, Ctrl-C reaches the agent once, traps before register, quoted paths, no option hang, truthful skill (adapters review A, B, F, H, I, K + N8/N9) |
| `47353b6e08` | 2026-10-14 | fix(label-sync/hooks,labeler,post-update): ')' branches, honest pinned wording, model switch survives, step isolation, MCP path, adapters step, per-checkout cache, gate exit 2 (review-2 findings 1, 2, 3, 10, 13, L; adapters review C, D, E, L) |
| `fd3f71ca9a` | 2026-10-14 | fix(helix-deps): refs equal their gitlinks (continuum 4639347, docs_chain 8e0abe0, design-toolkit 4ddc964) + CM-HELIX-DEPS-REF-MATCHES-GITLINK gate (adapters review finding G) |
| `89d8f715e4` | 2026-10-14 | fix(label-sync/core,mcp): bounded stale sweeper, explicit alias pins, patch ids + pid range validated, MCP line cap (review-2 findings 4, 7, 9, 12; adapters review J, N1) |
| `edb66153a2` | 2026-10-14 | fix(label-sync/busd): bind before recording bus.addr, no stale addr, hello size limit, exit 3 for a second instance (review-2 findings 6, 14) |
| `c4b74082ba` | 2026-10-14 | fix(post_update_hook): step 4b never aborts the hook before step 4c |
| `3d002e62d6` | 2026-10-14 | merge: integrate upstream main (2e70099) into feature/label-sync |
| `988cb5b117` | 2026-10-14 | docs(label-sync): HOOKS.md revision 2 — confirmed payloads, binding, ledger policy, installer flags, findings table (review finding 11) |
| `158d1ddc1c` | 2026-10-14 | test(label-sync/hooks): 36-mutant paired proof incl. the six review survivors (review finding 10) |
| `dcf3ef8e13` | 2026-10-12 | fix(label-sync/installer): preserve operator customisation, symlinks, mode; refuse unsafe paths and double scopes; locked RMW (review findings 8, 5, 7) |
| `c79c28f185` | 2026-10-12 | docs(label-sync): RENDERERS.md rev 2 — claims match tested behaviour (finding 11) |
| `643166b404` | 2026-10-12 | test(label-sync/render): 23-mutant proof incl. every review survivor; 23/23 KILLED (finding 9) |
| `77d8f31d8a` | 2026-10-12 | perf(label-sync/hooks): drop redundant spawns from the hot path |
| `3811c36fde` | 2026-10-12 | fix(post_update_hook): install_hooks never aborts the run; real hooks dir; only git hook names (review finding 6) |
| `137318d0f4` | 2026-10-12 | fix(label-sync/render): a user's DEBUG trap is really chained (was silently dropped); D13b decision test (findings 6, 9) |
| `d9ef36afcd` | 2026-10-12 | fix(label-sync/hooks): SessionStart's own model field wins; zsh-safe wrapper probe (review finding 11) |
| `361cb9dc25` | 2026-10-12 | fix(label-sync/ledger): no silent loss of large prompts; opt-in path; secrets redacted; bounded twin (review findings 2, 7, 11) |
| `4764a3b40e` | 2026-10-12 | fix(label-sync/hooks): no guessed subagent pairing; idempotent under double firing (review findings 4, 5) |
| `b5434000e4` | 2026-10-12 | fix(gates): CM-LABEL-SYNC-RENDER exits 2 when jq/go/python3 is absent (was PASS rc 0); structural-only says so; ARGV0-ONLY policy checks (finding 10) |
| `1d880f0c06` | 2026-10-12 | fix(label-sync/hooks): pin each session to its derived alias; bounded lock wait (review findings 1, 9) |
| `a9e8b8d39b` | 2026-10-12 | test(label-sync/render): review-finding cases G0-G30, D12-D13, C11-C14; honest labeler stub (findings 2,3,4,6,7 + FIX-A C4) |
| `b8480a2c4c` | 2026-10-12 | fix(label-sync/render): labelrun child no longer inherits SIGINT/SIGQUIT ignored; no double Ctrl-C (finding 4) |
| `a2fc0e13ab` | 2026-10-12 | fix(label-sync/render): argv0-only secret policy, $_/errexit-safe hooks, no exported salt, plain terminals follow the active alias (findings 3, 6, 7 + core FIX-A) |
| `db5a1e52f7` | 2026-10-12 | fix(label-sync/render): one strict locale-independent sanitiser for every renderer output (review finding 2) |
| `eca0894bb7` | 2026-10-12 | fix(label-sync/hooks): validate stdin ids, never rm a stdin-derived path (review finding 3) |
| `9d37b3e8bb` | 2026-10-12 | test(label-sync): 37-mutant paired-mutation proof (original 6 + review survivors + every new mechanism); bounded legacy-watch test |
| `2377200e82` | 2026-10-12 | docs(label-sync): CONTRACT rev 2 — derived binding rule, sanitising + id grammar, compaction/base.json, bus.addr fallback, real staleness bound, kill -9 leftovers, lock timeout, update --clear (finding 11) |
| `84d8b489ea` | 2026-10-12 | fix(gates): CM-LABEL-SYNC-CORE exits 2 when go/grep/find absent (was PASS rc 0); e2e asserts derived binding + injection stripping (finding 10) |
| `5615407f5a` | 2026-10-12 | fix(label-sync/bus): socket fallback also tries /tmp when $TMPDIR is long; tests resolve the socket instead of assuming <dir>/bus.sock |
| `d3b83e1baf` | 2026-10-12 | fix(labelctl): sanitised output, id validation rc1, --lock-timeout rc2, update --clear, --derive pins without reading active (findings 1,2,11) |
| `7fe49fbca9` | 2026-10-12 | fix(label-sync/bus,busd): one shared hub subscription, short socket fallback + bus.addr, 0600-from-birth socket, busd tests (findings 5(iv),9,10) |
| `e15cd0bfa1` | 2026-10-12 | fix(label-sync/state): derived binding, compaction, offset-indexed reads, reaping, pid start-time, bounded lock, fsync seam (findings 1,5,8,9,10) |
| `b2ab381390` | 2026-10-12 | fix(label-sync/label): strip C0/DEL/C1/bidi/invalid UTF-8, cap fields at 128 runes, ValidID grammar (review finding 2) |
| `a466333133` | 2026-10-12 | fix(label-sync/adapters): real-agent test no longer leaks the opencode server (exec so the recorded pid is opencode itself) |
| `4237c00a48` | 2026-10-12 | feat(skills): label-sync skill (live label prefix rule, alias switching, troubleshooting) + register.sh |
| `7c77547c1f` | 2026-10-12 | feat(label-sync/adapters): CLI-agent adapters (kimi, opencode, crush, aider, codex, gemini, qwen) + generic wrapper + idempotent install_adapters.sh, hermetic + real-agent tests, 15-mutant proof, CM-LABEL-SYNC-ADAPTERS gate, ADAPTERS.md |
| `51c2d64b6d` | 2026-10-12 | feat(label-sync/mcp): read-after-write ordering for pipelined calls, launcher, mcp config, 11-mutant proof, CM-LABEL-SYNC-MCP gate + mutation test, MCP.md |
| `c79d378870` | 2026-10-12 | test+docs(label-sync): hooks suite (205 assertions), 10-mutant proof, CM-LABEL-SYNC-HOOKS gate + mutation test, HOOKS.md |
| `9efc914492` | 2026-10-12 | feat(label-sync): idempotent settings.json installer + post_update_hook step 4c (dry-run default) |
| `f9e833e5ac` | 2026-10-12 | feat(label-sync): Claude Code hooks (SessionStart/UserPromptSubmit/Agent register/Subagent*/Stop/SessionEnd), alias-switch signal, request-ledger auto-capture, toolkit wrapper |
| `5bc50a3380` | 2026-10-12 | feat(label-sync/mcp): label-mcp stdio JSON-RPC server (protocol 2024-11-05) on the CORE packages, tests-first |
| `81d406e0ab` | 2026-10-12 | docs(label-sync): RENDERERS.md install instructions (text only) + honest boundary |
| `09fd7d8be6` | 2026-10-12 | test(label-sync/render): 8-mutant paired-mutation proof + CM-LABEL-SYNC-RENDER gate with its mutation test |
| `4913d99acb` | 2026-10-12 | feat(label-sync/render): labelrun exec-free supervisor (exact exit codes, signal forward, cleanup) |
| `b267610c0f` | 2026-10-12 | feat(label-sync/render): shell integration (bash tested; zsh/fish UNCONFIRMED) + secret-safe hook worker |
| `ecb0283a98` | 2026-10-12 | feat(label-sync/render): statusline + title + tmux-status + watch-labels + shared lib |
| `682c90307d` | 2026-10-12 | test(label-sync/render): tests-first suite for statusline/title/shell/labelrun/watch/tmux renderers (78 cases) |
| `a478e6e836` | 2026-10-12 | feat(label-sync): wrapper, CONTRACT/README, mutation proof, CM-LABEL-SYNC-CORE gate |
| `5f3be373d5` | 2026-10-12 | feat(label-sync): Go core — state store, bus, label grammar, labelctl + label-busd (tests-first) |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v71^{commit}
git log --oneline helixconstitution-v70..helixconstitution-v71 | wc -l
git diff --shortstat helixconstitution-v70..helixconstitution-v71
python3 scripts/release/release_changelog.py . helixconstitution-v71 --print | diff - docs/changelogs/helixconstitution-v71.md
```
