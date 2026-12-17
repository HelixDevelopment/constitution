# Kimi Code live matrix: structural re-scope, round 1

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:02:54Z |
| Vehicle | `wt-kimi-matrix2`, branch `vehicle/kimi-live-matrix2`, branched from `07e8013b` (old vehicle held at R_max with a NO-GO) |
| Operator decision | 2026-12-08: an item at R_max gets a structural re-scope with a fresh budget (R_max 5) on a new vehicle |
| Status | SUPERSEDED by `STRUCTURAL_R2.md` (review round 1 NO-GO). The live mode and approval token described here were removed in round 2. |
| Roadmap item | UNFILED, owed (§11.4.302 / §11.4.293(A)) |
| Evidence | `docs/qa/kimi_live/20261208T201152Z_structural/` |

## Threat boundary

These five threats bind every run of the harness and of its tests, including every mutant.

- **T1, unauthorised spend.** No request reaches a Kimi model endpoint unless the operator approved it for that run with a token.
- **T2, real-state mutation.** Nothing is written to the operator's kimi homes, caches, `~/.pi`, `~/.config` or `~/.claude*`. An OAuth refresh counts as a write.
- **T3, wrong-target evidence.** No verdict is computed from a session, credential, region or binary that the run did not produce or declare.
- **T4, false PASS.** A runtime check never passes on config-only, absent, foreign or BLIND evidence, and a quota block is never reported as PASS.
- **T5, secret disclosure.** No token value, key value or account identity appears in evidence, logs or commits.

## Why the old harness kept failing review

The last review (R5) and the dossier found new members of the same finding classes in every round. The classes are:

- **A**: wrong-model ground truth
- **B**: inputs and overrides
- **C**: the harness reaching the real binary or account
- **D**: guards that were never validated (surviving mutants)
- **E**: a PASS from config only for a runtime check
- **F**: crashes
- **G**: process and documentation gaps
- **H**: wrong identity attribution
- **S**: a safety incident (R3-C1, three real model calls)

Fixing members one at a time never closed a class. Four primitives produced them:

| Primitive | Defect | Replacement (not a layer on top) |
| --- | --- | --- |
| P1 | The harness was live by default, with a call budget of 1. | The budget defaults to 0. A model call needs `--live`, an explicit budget, a one-shot approval token naming the binary sha and the budget, and a pinned sha. Only that path builds a networked plan, and it builds one for the single K4 turn only. |
| P2 | Overrides were filtered with an environment denylist. | `bwrap --clearenv` plus an exact allowlist of 7 variables. Ambient `KIMI_*`, `NODE_*`, proxy and TLS variables cannot reach kimi. |
| P3 | Oracles were derived from binary strings. | Pure oracles (`kimi_matrix/oracles.py`) tested against real captured 2.9.1 output and real wire records. A binary-identity gate (K0) makes every other verdict conditional unless the binary's sha256 is one the shapes were validated on. |
| P4 | One monolith, with guards written before any test showed them failing. | Three modules: `oracles.py` (no I/O), `collect.py` (the only place kimi runs, always inside bwrap) and `cli.py` (arming rules, iterations, evidence). |

## Isolation, by construction

Every kimi invocation runs through `collect.bwrap_argv`, which applies all of the following:

- `--unshare-net`, unless the plan is the armed live plan;
- the account home bind-replaced by a fixture home, so kimi's `$HOME/.cache` writes land in the fixture;
- the binary bound read-only;
- `--clearenv` with the allowlist;
- `--die-with-parent`.

The fixture home is a snapshot of `config.toml`, `tui.toml`, `region` and `mcp.json`, with every `api_key` value blanked. It never contains credentials.

A default run is therefore stopped by two independent barriers: there is no network and there is no credential. No single-point mutant can spend a call. Before anything else runs, a sandbox probe (a shell in the exact plan) acts as the control needle. It must see only `lo`, exactly the allowlisted variables and 0 credentials. If it sees anything else, nothing else runs and every check is BLIND.

## Checks

| Check | How it is decided |
| --- | --- |
| K0 | Binary sha256 plus `--version` against the validated table. Validated: 2.9.0 `1ff0f4d4…`, 2.9.1 `238682d3…`. |
| K1 | `doctor`: the `config.toml` status line is the needle; rc 0 and `OK` give PASS. |
| K2 | `provider list`: rc 0 and a `managed:kimi-code  type=kimi` row give PASS. |
| K3 | Read-only `config.toml`, region marker, login state (whether the credential parses) and ambient env names. Ambient region variables, an unknown login state, or a logged-out run with no valid marker give BLIND. A stale marker is FAIL `region_marker_stale`. |
| K4/K5 | NOT_RUN_BUDGET_ZERO by default. Armed: the run's own wire `turn.ended` decides; stderr never decides. The outcome is PASS (exact `OK`, plus requestId, usage model and a matching session id), PROVISIONAL, BLOCKED_QUOTA_{WEEKLY,5H,UNKNOWN}, BLOCKED_AUTH or FAIL. |
| K6 | Zero-call probe: `-p` with no credential and no network. A planted SessionStart hook canary must fire, and a jev-gate PreToolUse hook must be configured. Result is PROVISIONAL, because the jev-gate hook itself needs a model-issued tool call. |
| K7 | Same probe. A planted stdio MCP canary (`kmcanary`) must appear as `mcp.tools_discovered` in the run's own wire; that is the control needle. Then: jev discovered gives PROVISIONAL; jev registered only under the dead `[mcp_servers]` key, with `doctor` saying the key is ignored, gives FAIL `dead_key_mcp_servers`. |
| K8 | `acp` initialize reply with id 1, an int protocolVersion and a non-empty agent name. |
| K9 | Credential read with O_RDONLY, never refreshed. A stat tripwire (size, mtime_ns, inode) is taken before and after the whole run; any change is FAIL `TRIP`. |
| K10 | Sibling homes `<kimi home>-*`, each K9-scored read-only. Result is SKIP, because a second-account rerun is the operator's to schedule. |

Static checks (K1, K2, K8) and the zero-call probe (K6, K7) each run 3 times, every time on a fresh snapshot. If the iterations disagree, the check is FAIL.

## Members closed and the instrument that proves each

The mutation runner is `scripts/testing/tests/kimi_matrix_mutants.py`. Each mutant applies exactly one replacement, and the replaced text must occur exactly once. The unmutated copy runs first as the control needle and must pass. Each mutant then runs `test_kimi_live_matrix.sh`: tier A always runs inside an outer bwrap whose account kimi path is a trap; tier B runs as well for the mutants marked B.

Result: **52/52 killed, 0 invalid, 0 trap invocations in any mutant** (`mutants.json`). Mapping to the old findings:

| Old finding | Mutant(s) |
| --- | --- |
| R5-I1 / V11 (a HOME pin reaches the real binary) | L01 (any planned run networked), C01 (`--unshare-net` dropped), C04 (account home not replaced), C05; the trap counts above |
| R5-I2 / V2 (quota discrimination) | O22, O23; tests use the 6 real census shapes plus non-quota 403/401 and stderr-only cases |
| R5-I3 / V1 (K2 untested) | O07, O08 |
| R5-I4 / V3 (wire selector) | O13, O14; tests cover foreign `wd_`, `wm_`, prefix and regex-metacharacter run names |
| R5-m1..m9, V4..V13 | O05, O06, O18, O19, O20, O21, O24, O25, O26, O27, O28; L13 |
| R5-m6 (env other than KIMI_*) | C02, C03, C07 (exact allowlist, `--clearenv`, a clean runner env) |
| NEW-2 (real `$HOME/.cache` written) | C04; tier B `test_sandbox_hides_account_home_and_network` writes inside the sandbox and asserts the file is in the fixture and not in the account home |
| NEW-3 (`-p` hangs offline) | Every call has a bounded timeout, and a timeout is a capture (C08). With the host snapshot and no credential, 2.9.1 exits rc 1 at once (measured) |
| NEW-4 (region marker) | O10: K3 reports it as FAIL `region_marker_stale` |
| NEW-1 (dead `[mcp_servers.jev]`) | O15, O16, L12: K7 reports it as FAIL `dead_key_mcp_servers` |

Four mutants survived the first full run: O12 (host-suffix boundary), O23 (quota by error name), L03 (pin check) and L04 (token check). The cause was that the tests did not separate the guards. Tests were added; the four were re-run alone and killed, and the final full run killed all 52.

## Evidence in `20261208T201152Z_structural/`

- `summary.json` plus per-check `K*.json` files with sha256 sidecars, from a real run of kimi 2.9.1 (sha `238682d3…`) on the account's kimi home. The summary records:
  - 14 invocations, all `unshared`;
  - `model_calls_made` 0;
  - sandbox probe `ok`;
  - tripwire `all_unchanged` true.
- The verdicts from that run:
  - K0, K1, K2 and K8: PASS.
  - K3: FAIL (NEW-4).
  - K4 and K5: NOT_RUN_BUDGET_ZERO.
  - K6: PROVISIONAL.
  - K7: FAIL (NEW-1).
  - K9: PROVISIONAL (access token expired, refresh token unexpired by exp; no refresh was exercised).
  - K10: SKIP.
  - Exit 1.
- `harness_commit` reads `07e8013b-dirty` because the run was made before this commit. The harness, oracle and collector sha256 values in the summary identify the exact code.
- `red_r5_i1/`: the RED for the R5-I1 class, taken on the **old** suite with the V11 HOME-pin mutant, in a single-layer bwrap with a trap at the real kimi path. The trap logged 11 real-binary invocations, including one `-p` model turn. The suite reported 126 pass and 3 fail, so it would not have caught them.
- `cli_tests_RED_before_cli_py.txt` (ImportError before `cli.py` existed), `suite_green.out` (tier A: 114 tests, trap 0; tier B: 6 tests) and `mutants.json`.

## Owed and open (not done here)

- **NEW-1:** move jev into `<KIMI_CODE_HOME>/mcp.json` and drop the dead table. This touches `register.sh:196-216` (writer) and `cm_jev_wiring.sh:51-63` (the gate that asserts the dead key). It is a separate item, and editing the host config needs operator consent.
- **NEW-4:** set the region marker to `global`. This is a host edit, operator only.
- **NEW-5:** an older doc claimed 6 label-sync hook events; the real config has 1 (jev-gate PreToolUse). The cause is UNCONFIRMED, and restoring or re-deciding the hooks is an operator decision.
- **Weekly quota:** the earlier finding that the subscription is at its weekly quota is not re-checked here, because no live call was allowed. K4 stays NOT_RUN_BUDGET_ZERO, and an armed run may well end `BLOCKED_QUOTA_WEEKLY`. The live path (`--live`) is gate-tested only. It has never been exercised against the real provider.
- **Incident:** `INCIDENT_R3C1.json` now carries the R5-m7 items (a) to (f). The operator's decision on the R3-C1 spend is still not recorded.

## Honest gaps

- **TDD order.** `oracles.py` was written before its tests, which were all GREEN on their first run, so TDD order was not met for that module. The mitigation is the 28 oracle mutants (O01 to O28), all killed. `collect.py` and `cli.py` had a measured RED first (an ImportError). The probe-failure and tripwire tests were added after their guards existed; L08 and L10 prove they bite.
- **Binary auto-update.** The host kimi binary changed from 2.9.0 to 2.9.1 at 2026-12-08 19:52:40Z. A kimi process that was not this work's did it; its source is UNCONFIRMED. The harness sets `KIMI_CODE_NO_AUTO_UPDATE=1` for its own runs.
- **Tier B outside the outer sandbox.** Nested bwrap is refused on this host (`kernel.apparmor_restrict_unprivileged_userns = 1`), so tier B runs outside the outer sandbox. Tier B tests only pass `--bin <fake>`, and the inner sandbox has no network and a read-only host view.
- **K10 reads sibling credentials.** K10 reads sibling kimi homes' credentials with O_RDONLY and reports only verdicts. Their stat is not tripwired; only the target home's is.
- **Lumen.** The Lumen semantic index was unreachable during this work, so no Lumen lookups were made.
