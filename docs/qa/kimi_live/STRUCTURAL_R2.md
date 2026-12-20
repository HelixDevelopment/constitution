# Kimi Code live matrix: structural re-scope, round 2

**Revision:** 2
**Last modified:** 2026-12-18T06:14:46Z

| Field | Value |
| --- | --- |
| Vehicle | `wt-kimi-matrix2`, branch `vehicle/kimi-live-matrix2`, new commit on `1d059bd2` (round 1) |
| Review answered | Independent review round 1, NO-GO (findings F1 to F15, reviewer mutants R01 to R12) |
| Status | PROVISIONAL. Not reviewed. No GO is claimed by the author. |
| Roadmap item | UNFILED, owed (§11.4.302 / §11.4.293(A)) |
| Evidence | `docs/qa/kimi_live/20261208T205841Z_structural_r2/` (real kimi 2.9.1, offline, zero calls) |

## What changed, in one paragraph

Round 1 kept a live mode behind an approval token. Round 2 removes it. The harness now has no code path that
builds a networked sandbox, copies a credential, or opens a file under any kimi home's `credentials/` directory.
`--live`, `--budget > 0`, `--approval` and `--pin-sha` are refused with exit 3 before anything runs. K4 (model
turn), K5 (quota) and K9 (credential expiry) are recorded `NEEDS_OPERATOR`. The kimi binary is copied once
into a sealed memfd and every invocation runs that copy. The sandbox root is minimal (`/usr`, `/etc`, the lib
links, `/dev`, `/proc`, a private `/tmp`, the fixture home): no `/run`, `/home`, `/mnt`, `/var`, `/sys`, `/opt`.
Secrets in the copied config are blanked by a parser, not a line regex.

## Operator decision owed (F2, F14)

A real K4 turn needs the real login inside the sandbox. kimi may refresh its OAuth token on its own, which
rewrites the credential file (UNCONFIRMED for 2.9.1: not observed here, and not tested, because testing it is
the risk itself). Round 1 copied the credential into a throwaway fixture: a refresh there would
rotate the token server-side and leave the real file holding a dead refresh token. No design that keeps the
real login away from kimi can run K4, and the round-1 approval token was a text any agent with the operator's
uid could write (F14). So the live path is blocked by design. The operator has to choose one of:

1. **Run K4 by hand.** The operator runs one prompt in a terminal, and the harness only rescores the session
   wire afterwards (`relabel-k4 --kimi-home DIR OLD SID`, offline, already tested). No agent touches the login.
2. **A dedicated test account.** A second Kimi subscription used only for this test, whose credential may be
   refreshed or lost. The harness could then bind that account's home read-write. Needs a spend decision.
3. **Keep K4 out of scope.** K4/K5/K9 stay `NEEDS_OPERATOR` on every run.

Until a choice is recorded, any change that brings back a live path is out of scope for this vehicle.

## Finding disposition

| Finding | Disposition | Proof |
| --- | --- | --- |
| F1 binary check-vs-use | Fixed. `seal_binary` copies the source (`O_NOFOLLOW`) into a memfd sealed with write/grow/shrink/seal, hashes the copy. Every call opens a fresh fd via `/proc/self/fd`, re-hashes it, refuses on mismatch, passes it with `--perms 0555 --file FD`. | `TierASealing`; tier B `sealed bytes still run after the source is swapped`; mutants C10, C11, C12, L16 |
| F2 live K4 copies the real credential | Removed. No live mode exists. | `test_no_live_mode_exists`, `test_no_approval_token_api`, `TierASourceAudit`; mutants L01, L03 |
| F3 surviving reviewer mutants | Re-run unchanged: 10 KILLED, 2 INVALID (R01, R10 target the removed live-mode code). See "Mutation results". | `review_mutants.py`, unchanged |
| F4 tier B read real sibling credentials | Fixed. Tier B uses a fixture account home with planted siblings; K10 records directory names only; K3 and the tripwire use `stat()` only. A control-needled audit hook proves zero credential opens. | `CredentialOpenInstrument` (tier A and B); mutant L04 |
| F5 K3 without captured ground truth | Every non-BLIND K3 result is `PROVISIONAL`, carrying the source-derived verdict as evidence. | `K3.test_never_pass_or_fail_without_capture`; mutant O30 |
| F6 shapes not captured on 2.9.1 | Per-check `SHAPES_VALIDATED`; a PASS for any other version becomes `PROVISIONAL` with `unvalidated_verdict`. K4/K5 list no version. | `ShapeGate`, `TierAValidatedShapes`; mutants O29, L05 |
| F7 sockets and side channels | Closed by the minimal root and an extended probe. See the class table. | probe needle tests; mutants C13 to C18 |
| F8 regex blanking | Replaced by a TOML/JSON parser walk (secret-named keys, `env` and `headers` maps, secret-shaped values), a TOML writer that must round-trip, unparseable files skipped, a post-write leak check. | `TierARedaction`; mutants C19 to C22 |
| F9 K7 false FAIL when jev lives in the hidden home | `hidden_root`: a server whose command or args live under the account home is `BLIND`. | oracle and tier B tests; mutants O31, O32, L15 |
| F10 K5 claims "did not hit a quota limit" on a BLIND K4 | K5 is `BLIND` for a BLIND K4 and `NEEDS_OPERATOR` for a blocked one. | `K5` tests; mutants O33, O34 |
| F11 TMPDIR dependence | Tier B runs twice, under the inherited `TMPDIR` and `TMPDIR=/tmp`. The `/tmp` run found that a host path under `/tmp` is shadowed by the sandbox's own tmpfs; the socket control needle now lives outside `/tmp`, and a new test asserts the shadowing. | runner output |
| F12 `relabel-k4` untested, read the real home | Needs an explicit `--kimi-home`; tested on fixture wires. | `TierARelabel` |
| F13 docstrings | Corrected in `cli.py`, `oracles.py`, `kimi_live_matrix.py`. | |
| F14 approval token not authenticated | Removed with the live mode. | as F2 |
| F15 fixture provenance | `scripts/testing/tests/fixtures/kimi_matrix/README.md` lists every hand edit found (`SCRUBBED*`, `<HOME>`, `<SCRATCH>`) and the `canary_tool` name. | |

New in round 2, found while testing: the sandbox probe records paths under the account home, which would put
the account name into evidence. Evidence now writes that path as `<HOME>` (`mask_home`; mutant L17).

## Class "the harness may reach a real provider or real credentials"

Instrument: two halves, each with a control needle. Runtime: the sandbox probe (`collect.sandbox_probe`) runs
`/bin/sh` in exactly the plan's sandbox and is `ok` only if the planted socket and the planted `credentials/`
file are seen and are the only ones, interfaces are `lo` only, env equals the allowlist, every mount point is
one the plan made, the pid namespace is private and the session is new; an audit hook counts every `open()` of
a path containing `/credentials/` under the kimi homes. Static: `TierASourceAudit` scans `cli.py` and
`collect.py` for network libraries, `net=True`, `--share-net`, `shutil.copy`, credential reads; a planted
snippet must be flagged first.

| # | Member | Round 2 status |
| --- | --- | --- |
| P1 | default run makes a model call | CLOSED: no networked plan exists; `--unshare-net` unconditional |
| P2 | budget without live | CLOSED: refused (L01, L02) |
| P3 | `--live` with budget 0 | CLOSED: refused (`test_no_live_mode_exists`) |
| P4 | forged or wrong approval | CLOSED: no approval path exists (F14) |
| P5 | token reuse | CLOSED: no token |
| P6 | a different binary runs | CLOSED: sealed copy, hash per call (F1) |
| P7 | more than one call in a live turn | CLOSED for the harness: no live turn. Owed in any future operator design |
| P8 | MCP servers or hooks get network in a live plan | CLOSED: no networked plan; in offline plans they run without network |
| P9 | IP network in an offline plan | CLOSED: probe interfaces `lo` only |
| P10 | pathname Unix sockets | CLOSED: no `/run`, `/home`, `/mnt`, `/var`; probe requires exactly the planted socket (C13, C15, C18) |
| P11 | ambient env | CLOSED: `--clearenv` + allowlist; probe env check (R02) |
| P12 | `api_key` reaches the child | CLOSED: parser redaction + leak check (F8). **Corrected in round 3:** not closed; 16 secret shapes survived (review r2, R2-02). See STRUCTURAL_R3.md |
| P13 | probe passes on a broken sandbox | CLOSED at test level: needles for socket, credential, mounts, pids, session (C13 to C17, R02 to R04, R08, R12) |
| P14 | tests run the real kimi | CLOSED: tier A trap count 0; tier B fake kimi and fixture account only |
| P15 | `relabel-k4` reaches the real home | CLOSED: explicit `--kimi-home` only (F12) |
| P16 | auto-update over the network | CLOSED: no network; `KIMI_CODE_NO_AUTO_UPDATE=1` |
| P17 | the harness reads a real credential | CLOSED: stat only; audit hook shows 0 opens on the real run. **Corrected in round 3:** not closed. Host reads of sandbox-written files followed symlinks, so kimi could point a session wire at any file the uid can read; the real run planted no link, so its 0 opens said nothing about that path (review r2, R2-01). See STRUCTURAL_R3.md |
| P18 | host files visible through the root | CLOSED: minimal root, mounts checked by the probe |
| P19 | account name in evidence | CLOSED: `mask_home` (L17); leak scan of the committed evidence |

## Real offline run (evidence above)

kimi 2.9.1 (sha256 `238682d3...6d87aee`), sealed, offline, fixture home from a redacted snapshot. Probe `ok`.
Zero model calls. Tripwire (stat only): config, credential and credentials directory unchanged.
`credential_open_instrument.json`: control needle seen; 0 opens under the real kimi homes; 1 open of the
harness's own planted probe needle in its scratch fixture. **Round 3 note (R2-12):** the command that produced
this file is not in the repository and it has no sha256 sidecar, so its producer is UNCONFIRMED. Round 3 adds
the producer `scripts/testing/tests/fixtures/kimi_credential_open_instrument.py` (moved there 2026-12-18), which writes the sidecar.

| K0 | K1 | K2 | K3 | K4 | K5 | K6 | K7 | K8 | K9 | K10 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PASS | PASS | PASS | PROVISIONAL | NEEDS_OPERATOR | NEEDS_OPERATOR | PROVISIONAL | FAIL | PASS | NEEDS_OPERATOR | SKIP |

K7 FAIL is the known `dead_key_mcp_servers` defect (NEW-1: jev registered only under `config.toml
[mcp_servers]`, which kimi 2.9.1 ignores). Exit code 1.

## Mutation results (2026-12-08, frozen copy of this tree, scratch only)

Own mutants (`tests/kimi_matrix_mutants.py`, 72): the unmutated control passes tiers A and B (rc 0, traps 0).
Full run: 71 KILLED, 1 SURVIVED (C22, the post-write leak check). A new test
(`test_secret_copied_under_a_plain_key_is_refused`: the same value under `api_key` and a plain key) was added,
observed RED on a C22-mutated copy, GREEN on this tree; re-run of C19 to C22 and L17 on a fresh copy:
5/5 KILLED. Result: 72/72 KILLED, 0 INVALID, 0 trap invocations.

C18 (bind host `/`) is KILLED in 0.5 s by tier A (`test_minimal_root_never_binds_host_root_or_run`, checked
by a tier-A-only run on a mutated copy). The full mutant run records it as `rc=timeout` because the runner goes on
to tier B after a tier-A failure, and there each `sandbox_probe` waits its 120 s timeout (it fails closed,
`ok=false`) while its socket walk crosses the host filesystem; the mutant runner now treats a timeout as
KILLED and kills the runner's own process group (group id checked `> 1`, §11.4.263). Known limit: with a
host `/` bound, tier B is slow to fail rather than fast.

Reviewer mutants (`kimi2_review_r1/tools/review_mutants.py`, 12, re-run unchanged on the same frozen copy,
before the C22 test was added): R02 to R09, R11, R12 KILLED (10); R01 and R10 INVALID (their old text no longer
exists: the live-mode arming and the live credential copy were removed; L01, L02, L03 guard the replacement).

## Owed

- Operator decision on live K4 and credential handling (above).
- NEW-1: register jev in `mcp.json` (K7 FAIL).
- NEW-4: region marker; K3 stays PROVISIONAL until a captured 2.9.1 run exists.
- NEW-5, the weekly quota, the R3-C1 spend decision (carried from round 1).
- Roadmap item: UNFILED.
- Capture of 2.9.1 K4/K5 shapes, only after the operator decision.
