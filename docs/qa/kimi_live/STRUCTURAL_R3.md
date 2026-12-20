# Kimi Code live matrix: structural round 3

**Revision:** 3
**Last modified:** 2026-12-18T07:14:07Z

| Field | Value |
| --- | --- |
| Vehicle | `wt-kimi-matrix2`, branch `vehicle/kimi-live-matrix2`, new commit on `a3c933c0` (round 2) |
| Review answered | Independent review round 2, NO-GO (findings R2-01 to R2-14, reviewer mutants N01 to N23) |
| Status | PROVISIONAL. Not reviewed. No GO is claimed by the author. |
| Roadmap item | UNFILED, owed (§11.4.302 / §11.4.293(A)) |
| Evidence | committed: this file; measured runs are in scratch only (paths in the hand-back), not in `docs/qa` |

## Threat boundary this round was re-derived from

The kimi binary is untrusted code. Anything it can write (its fixture home, its session wires, its hook log) is
attacker-controlled when the host reads it back. Anything it prints is attacker-controlled when it reaches the
evidence. Every kernel interface reachable from inside the sandbox is a possible side channel. The round-2 fixes
were layered on a design that trusted those three surfaces; round 3 replaces them:

| Surface | Round 2 | Round 3 (replacement) |
| --- | --- | --- |
| host reads of sandbox-written files | `pathlib` reads, symlinks followed | one primitive, `read_beneath()` / `_subdirs()` / `walk_wires()`: every component opened relative to its parent with `O_NOFOLLOW` (`O_DIRECTORY` for directories, `O_NONBLOCK` for the leaf), then `fstat` must say regular file, size capped at 8 MiB, at most 256 directory entries. Equivalent to `openat2(RESOLVE_BENEATH \| RESOLVE_NO_SYMLINKS)`. Any refusal makes K6/K7 BLIND with the refusal class |
| config copied into the fixture | denylist redaction (parser walk) | allowlist snapshot: a typed schema of the keys kimi needs (`default_model`, the `managed:kimi-code` provider's `type`, `base_url`, `oauth.key`/`oauth_host`/`storage`, `[models."<alias>"]` with the non-secret fields of kimi's `ModelAliasBaseSchema`, `[mcp_servers]` names only); `mcp.json` servers copy `command`, `args`, `type` only; region must be a bare word. Every kept string leaf, list item and wildcard key must also fail `secretish()`, except `oauth.key`, a credential-file NAME whose exact shape (`oauth/kimi-code` or `oauth/kimi-code-env-` + 16 hex) is read from the kimi 2.9.1 bundle. A path-aware `leak_check()` over PARSED values runs after writing |
| kimi text in evidence | first lines and free text copied | closed vocabulary: versions only when in the validated set, model/request/error fields only when they fit a fixed shape, other MCP server names counted not copied |
| K7 "is the server resolvable" | host-side listing of hidden directories | decided inside the SAME sandbox by `resolve_in_sandbox()` (`/bin/sh` with the tokens as positional parameters, never interpolated) with the canary's own tokens as control needle |
| side channels | not enumerated | UTS namespace + fixed hostname, cgroup namespace, nested user namespaces disabled, seccomp filter (keyring syscalls EPERM, x32 ABI EPERM, foreign arch killed), `/proc/keys` and `/proc/key-users` emptied; each with a probe needle |
| when kimi may run | probe could fail and K0 `--version` still ran | `Run.kimi()` raises `IsolationNotProven` until the probe passed; on a failed probe every check is BLIND "kimi was not run" and zero kimi processes start |

## Finding closure

| Finding | Class | Disposition | Proof |
| --- | --- | --- | --- |
| R2-01 host follows sandbox-written symlinks | source-defect | closed by replacement (table above) | tier A `TierASafeReads` (a symlink at every component of every read path, 0 inotify opens of the target with a positive control of 1); tier A `TierAGuards.test_planted_symlinks_never_followed` (fake kimi plants a link at a host secret for the wire and the hook log: K6/K7 BLIND `refused=symlink`, witness 0 opens after control 1); tier B `test_planted_symlinks_are_never_followed_by_the_host` (real bwrap); mutants C33, C34, C35, C36, L20 |
| R2-02 denylist leaves 16 secret shapes | source-defect | closed by replacement (allowlist); the first allowlist dropped two things kimi needs, found by the real-kimi run and fixed (section below) | tier A `TierASnapshotAllowlist` (the reviewer's shapes as fake `RVNEEDLE` values, quotes, backslashes and non-ASCII, plus a false-positive guard; the scoped `oauth.key` and the `default_model` entry survive; typed leaves refuse wrong types and secret items); mutants C19 to C25, C40 to C48 |
| R2-03 probe does not gate K0 | source-defect | closed | `assert_nothing_ran`: no kimi call, no resolver call, K0..K10 BLIND with "kimi was not run", for a failed stage-1 and a failed stage-2 probe; `Run.kimi()` refuses before the probe and marks its fixture tainted, and `Run.plan()` refuses a tainted fixture (corrected in round 4, review finding F-I: `Run.kimi()` itself does not refuse a tainted fixture); the old test that asserted `["--version"]` ran is inverted; mutants L08, L18, L21 |
| R2-04 K7 false FAIL outside the account home | source-defect | closed by replacement (in-sandbox resolver) | tier B `test_resolution_is_decided_inside_the_sandbox` (`/opt`, `/snap`, `/var`, `/mnt`, another home, `/run`, bare names, `~/`, `$HOME/`, `${HOME}/`, relative, key=value); K7 oracle tests for every class; mutants O31, O32, O36, C38, C39, L15 |
| R2-05 side channels | source-defect | closed for keyring, UTS, cgroup, nested userns, seccomp; two decided residuals (below) | probe stage 2 needles; tier B `test_side_channels_closed_on_real_sandbox`; `bpf_eval` tests of the filter; mutants C26 to C32 |
| R2-06 surviving reviewer mutants | test-instrumentation | N01, N09, N11, N13 adopted verbatim | killing tests: `test_seal_refuses_a_symlinked_source`, the region bare-word test, `test_two_own_wires_are_blind`, the `remove_tree` sibling test |
| R2-07 K8 false FAIL without config | source-defect | closed | `k8_acp(config_present=False)` is BLIND; mutant O37 |
| R2-08 harness crash exits 1 | source-defect | closed | `main()` maps any exception to exit 2 "no verdict is claimed"; `test_unexpected_error_is_exit_2`; mutant L23 |
| R2-09 FAIL not shape-gated | source-defect | closed | `shape_gate` demotes PASS and FAIL; iterations compare `effective_verdict`; ShapeGate tests |
| R2-10 empty `--approval ""` / `--pin-sha ""` | source-defect | closed | `is not None` checks; `test_empty_flag_values_refused`; mutant L19 |
| R2-11 source sha not compared with sealed sha | source-defect | closed | source sha read `O_NOFOLLOW` (`sha_path_nofollow`), mismatch makes K0 BLIND; `test_sealed_sha_mismatch_is_blind`; mutant L22 |
| R2-12 instrument has no producer | process-doc | closed for new records; the round-2 record's producer is UNCONFIRMED (marked in STRUCTURAL_R2.md) | `scripts/testing/tests/fixtures/kimi_credential_open_instrument.py` (moved there 2026-12-18; the round-3 text named `scripts/testing/tests/`; control needle first, refuses with exit 2 when blind, writes a sha256 sidecar) |
| R2-13 tier-B temp dirs leak | test-instrumentation | closed | the runner makes every tier-B scratch root with `mktemp`, removes it in an EXIT trap (`${VAR:?}` and a name pattern), counts what is left (must be 0), and gives the host-socket test a mktemp directory instead of the tree under test; the two leftovers were removed (command and counts in the hand-back) |
| R2-14 "Removed 24 temp dirs" | process-doc | **withdrawn** | the claim (round-2 hand-back only) had no log or command; it is withdrawn as UNCONFIRMED. No such count is claimed |

## Class: host-side reads (R2-01), enumerated

Instrument: a grep over `cli.py` and `collect.py` for every read primitive (`read_text`, `read_bytes`, `open(`,
`os.open`, `listdir`, `scandir`, `glob`, `is_file`, `is_dir`, `exists`, `stat`, `read_beneath`, `_subdirs`,
`walk_wires`, `rmtree`, `remove_tree`). Control needle: the same pattern counts 1 on a planted `p.read_text()`
line and 0 on a clean line. 52 sites, each classified by who wrote the file the site reads:

| Writer | Sites | Treatment |
| --- | --- | --- |
| kimi (sandbox-written) | `zero_call_iteration` wire discovery and wire/hook-log reads; `relabel_k4` wire reads | `walk_wires` / `read_beneath` / `_subdirs` only |
| kimi (sandbox-written), deletion | `Run.cleanup` → `remove_tree` | refuses unless strictly inside its mktemp root (N13) and unless `shutil.rmtree.avoids_symlink_attacks` is true |
| the operator (real kimi home, never mounted in the sandbox) | config/region/mcp.json reads, `stat` tripwire, sibling glob, snapshot source | not reachable by kimi: the account home is replaced by the fixture inside every sandbox |
| the harness itself, before kimi runs in that fixture | snapshot re-parse, `add_canaries`, `plant_needles` | a fixture kimi has run in is tainted and is never prepared or written again |
| the harness's own files | `sha_file` of its sources and evidence | not reachable by kimi |

**P17 corrected.** Round 2 said "the harness reads a real credential: CLOSED". That was wrong: host reads
followed symlinks, so kimi could make the harness open any file the uid can read, and the round-2 real run
planted no link, so its "0 opens" did not exercise that path. Round 3 closes it by the primitive above and
proves it with a witness on the link target (0 opens, positive control 1).

## Side channels (R2-05)

| Channel | Hardening | Needle (probe stage 2, `/usr/bin/python3 -I`) |
| --- | --- | --- |
| hostname (UTS) | `--unshare-uts --hostname kmsandbox` | `HOST=kmsandbox` |
| kernel keyring | seccomp EPERM on `add_key` 248, `request_key` 249, `keyctl` 250; `/proc/keys` and `/proc/key-users` replaced by empty memfds | `KEYCTL=EPERM`, `ADDKEY=EPERM`, both files length 0; `GETPID=OK` proves the syscall instrument works |
| nested user namespace | `--unshare-user --disable-userns` | `unshare(CLONE_NEWUSER)` fails |
| cgroup | `--unshare-cgroup-try` | `/proc/self/cgroup` is `0::/` |
| abstract Unix sockets | `--unshare-net` (already) | `/proc/net/unix` lists none |
| x32 ABI / foreign arch | seccomp: x32 EPERM, non-x86_64 killed; the filter refuses to build on a non-x86_64 host | `bpf_eval` tests |

Decided residuals (each needs an operator decision; recorded, not hidden):

1. **Time namespace shared.** bubblewrap 0.11.1 has no time-namespace option. Impact: kimi sees the host's
   clocks, which reveal nothing the evidence does not already carry. Operator decision owed: accept, or
   require a bubblewrap with time-namespace support.
2. **`/etc/passwd` names readable.** `/etc` is bound read-only because kimi's runtime needs it. Impact: user
   names are visible inside a sandbox with no network and closed-vocabulary evidence, so there is no path out.
   Operator decision owed: accept, or bind a synthetic `/etc` (costs compatibility testing on the real binary).

## Regression found by the real-kimi run, and its fix

The first round-3 compatibility run (real kimi 2.9.1, sealed, offline, fixture home, probe passed, zero model
calls) gave K1 BLIND and K2 FAIL where round 2 gave PASS. Root cause, established by a decisive experiment and
not by the hardening (dropping each side-channel flag in turn changed nothing; the snapshot did): the allowlist
kept a leaf only when `secretish()` was false, and `oauth.key` (`oauth/kimi-code-env-` + 16 hex, a digest of
host and base URL in the kimi bundle, not a secret) has a 12+ hex run. The key was dropped and kimi rejected
the provider ("expected string, received undefined"; `provider list`: no providers). Fix: a `name` leaf kind
for that one key, kept by its exact shape only, and the leak check allows it only at its own path.

The second run then gave K6/K7 BLIND: kimi exited with "Model ... is not configured in config.toml" before it
wrote a session wire. The test fixture had no `[models]` entry for its `default_model`; a snapshot of a real
config that has one would have lost it too, because the schema had no `models` table. Fix: `models` entries
with the typed, non-secret fields of kimi's `ModelAliasBaseSchema` (`api_key`, `base_url`, `upgrade` are not
copied). Whether the operator's real `config.toml` carries `[models]` entries is UNCONFIRMED (the real home is
not read by this round). Tier A tests for both now exist; neither was caught before because nothing checked
the snapshot against what kimi requires. Recorded as a §11.4.238 coverage escape: the tier A fake kimi accepts
any config, so only the real binary could find it.

## Real offline runs (scratch evidence, not committed)

| Run | Fixture | K0 | K1 | K2 | K3 | K6 | K7 | K8 | rc |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| before fix | `realfx` | PASS | BLIND | FAIL | PROVISIONAL | BLIND | BLIND | PASS | 1 |
| `name` leaf | `realfx` (no `[models]`) | PASS | PASS | PASS | PROVISIONAL | BLIND | BLIND | PASS | 2 |
| `name` leaf + `models` | `realfx2` (`realfx` + one `[models]` entry) | PASS | PASS | PASS | PROVISIONAL | PROVISIONAL | FAIL | PASS | 1 |

K4/K5/K9 NEEDS_OPERATOR, K10 SKIP in every run. Probe stage 1 and 2 passed with every side-channel needle.
Credential-open instrument: control needle seen, 0 opens under the fixture account root, in every run.
K7 FAIL in the last run is about the FIXTURE: its `jev` entry is a bare `python3`, which is not an MCP server,
so kimi does not list it. The K7 reason text no longer says "kimi did not load it": it says kimi did not list
it, and that the run cannot tell a load failure from a command that does not answer as an MCP server.

## Mutation results

Own mutants (`tests/kimi_matrix_mutants.py`, 113: the 72 of round 2, retargeted where the code was replaced, plus
the adopted reviewer mutants N01, N09, N11, N13 and new C/O/L mutants for this round). Each runs on a fresh copy
of the tree in scratch; the unmutated control must pass tiers A and B with 0 trap invocations first.

| Run | Control | Result |
| --- | --- | --- |
| full sweep | rc 0, traps 0 | 110/113 KILLED, 0 INVALID; SURVIVED C21, C24, C26 |
| re-run after new tests | rc 0, traps 0 | C18, C21, C24, C26: 4/4 KILLED |

The three survivors were real test gaps. C26 survived because the seccomp test looped over the code's own
`DENIED_SYSCALLS` table, so a smaller table passed it (a tautology); the test now uses the kernel's x86_64
numbers 248, 249, 250. C21 (the 20+ character random-segment rule of `secretish()`) and C24 (a secretish
`mcp.json` argument dropped) had no test that only they decide; both now have one. Each new test was observed
GREEN on this tree and the mutant KILLED on a fresh copy.

C18 (bind host `/` into the sandbox) is KILLED only by the 900 s timeout, so its trap count is UNKNOWN (the
runner was killed before it wrote the count). The sweep therefore reports it under "nonzero traps". Whether a
host-root sandbox ran the trap kimi before hanging is not measured; recorded for the reviewer.

Correction (round 4, review finding F-F): the statement above is wrong. Measured by the round-3 reviewer, tier A
alone kills C18 in about 1.2 s (`test_minimal_root_never_binds_host_root_or_run`). The 900 s timeout came from
the runner, which continued into tier B after tier A had failed, and tier B with the host root bound hangs. Round 4
stops the runner after a tier-A failure; see STRUCTURAL_R4.md.

## Owed

- Operator decision on live K4 and credential handling (STRUCTURAL_R2.md, unchanged).
- Operator decisions on the two residuals above.
- Roadmap item (§11.4.302).
- Independent review of this round.
