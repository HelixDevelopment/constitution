# live_agent_harness.py

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-08 |
| Last modified | 2026-12-18T07:14:07Z |
| Status | active (PROVISIONAL: round 4, structural, after review NO-GO rounds 1 to 3; not yet re-reviewed) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Retiring the unguarded matrix](#retiring-the-unguarded-matrix)
- [Owed items](#owed-items)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Guarded, call-bearing LIVE harness that sends ONE minimal real prompt per agent (Pi, OpenCode, Kimi Code, and
Claude Code only when explicitly enabled) through that agent's own headless CLI and judges the answer with a
mechanical closed-form oracle (`17 + 25` must be answered `42`). Every call is gated by the window config
`scripts/testing/live_window.json` (window 2026-12-08 20:50 to 2026-12-09 00:50 CET, USD 20.00 total, per-agent
sub-caps and maximum call counts, approved model ids, allowed providers, provider endpoints, evidence base), the
cheap-tier classifier `scripts/lib/model_cost_policy.sh` (§11.4.301) run in a clean environment, and a help-flag
preflight. The guard library is `scripts/testing/live_guard.py`; the same library guards
`scripts/testing/live_model_matrix.py`, and both tools share ONE ledger.

## Prerequisites

- Python 3.11+ (uses `tomllib`), bash (for the cost-policy classifier), Linux `/proc` (endpoint sampler),
  `timedatectl` (live mode refuses an unsynchronised clock).
- Run from THIS vehicle checkout only; the main checkout still carries the unguarded matrix (see below).
- The agent binaries are ONLY those declared in `agent_binaries` of `live_window.json` (absolute or `~/`, where
  `~` is the passwd home, never `$HOME`); `$PATH` and `LH_<AGENT>_BIN` are never used in live mode. The tracked
  paths are UNCONFIRMED and every `sha256` is `null` (UNPINNED): an unpinned binary is at most `PROVISIONAL`.
  To pin, record `sha256sum <path>` in `agent_binaries.<agent>.sha256` through a reviewed change. Pi is a shell
  wrapper that execs `node`; the socket is then held by node, so node's realpath and sha256 must be listed in
  `agent_binaries.pi.attested_exes`, otherwise the identity check fails and the verdict is `PROVISIONAL`.
- The evidence base declared in `live_window.json` must be outside every repository (refused otherwise).
- In live mode every `LH_*` / `LM_*` / `LIVE_*` variable outside the live set (`LH_CALL_TIMEOUT`,
  `LH_CLAUDE_ALIAS`, `LH_CLAUDE_ALIAS_SCOPE`, `LH_MODEL_PI`, `LH_MODEL_OPENCODE`, `LH_MODEL_CLAUDE`, `LM_N_ITER`,
  `LM_TIMEOUT`, `LM_PI_AUTH`, `LM_PROXY_URL`, `LM_PROXY_KEY`) is refused before anything runs, and so is
  `HELIX_ALLOW_EXPENSIVE_MODELS=1`. Kimi's model always comes from its own `config.toml`.
- The window ledger is anchored in `<passwd home>/.local/state/helix-live-harness/` (created 0700).
- The Claude leg additionally needs `LH_CLAUDE_ALIAS` (exactly one of `claude1..claude5`) and
  `LH_CLAUDE_ALIAS_SCOPE` (the operator-approved list containing it); without both it is `BLOCKED_BY_DESIGN`
  and nothing is executed. D20 has not reached GO, so it stays closed for this window.

## Usage examples

```bash
cd /mnt/DATA7TB/claude-tmp/wt-live-harness
# start from an EMPTY environment: nothing of the calling shell (proxies, BASH_ENV, credentials) reaches the run
CLEAN="env -i PATH=/usr/bin:/bin LANG=C.UTF-8"

# plan only: starts no agent binary, makes no model call and no network access; it DOES run the local
# classifier (bash) and timedatectl, and prints the projected cost per agent
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi --dry-run

# the real run (operator, inside the window)
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi

# optional: lower (never raise) a sub-cap, fewer repeats
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi --agent-cap pi=1.00 --repeats 1
```

There is no `--ledger` or `--evidence-dir` option: the ledger is `<evidence_base>/spend.jsonl`, shared with the
matrix. Kimi's single call is ONE call across both tools: whichever tool runs FIRST spends it; the other then
reports Kimi as refused by the ledger. Run the harness first if the agent-level answer is wanted, the matrix
first if the HTTP-level probe is wanted.

## Outputs

`<evidence_base>/agents/run_<UTC>_<pid>/`: one `<agent>_call_<i>.json` per call (argv, binary realpath and
sha256, start/end UTC, rc, TCP endpoints the process tree held and the local listener behind a loopback endpoint,
the model ids, response ids and usage the agent REPORTED, answer, comparator verdict, identity match, cost basis),
the redacted stdout/stderr of each call, `summary.json` and `SHA256SUMS`. The ledger receives one `reserve` line
before and one `settle` line after every call. Credential values are never stored or printed.

## Exit codes

`0` all agents PASS, `1` any FAIL, `2` BLIND, `3` refused / stopped / cancelled, `4` only BLOCKED / PROVISIONAL /
SKIP. Precedence `1 > 2 > 3 > 4 > 0`. A dry-run exits `0` only when no row is BLIND: a BLIND row makes it `2`,
a startup refusal `3`.

## Edge cases

- Kimi is fixed at one call; one call cannot meet the §11.4.50 N=3 bar, so a correct Kimi answer is
  `PROVISIONAL`, never `PASS`.
- A correct answer without a reported model id, a provider response id, a pinned binary, or an observed TCP
  endpoint inside the provider's declared endpoint set HELD by an attested executable is `PROVISIONAL`
  (§11.4.289(D)). A loopback endpoint counts only when its listener's executable hash is in
  `registered_proxies_sha256` (empty for this window). Declared endpoint literals must be globally routable, and
  in live mode every DNS answer for a declared host must be global, else the run is refused.
- UNCONFIRMED (N13): whether each real CLI holds the provider socket itself or through a helper process; if a
  helper holds it, attestation fails and the verdict is `PROVISIONAL`, never `PASS`.
- Executed program (round 4, P1/P5): the binary is resolved ONCE to its realpath, hashed from an `O_NOFOLLOW`
  descriptor of that realpath, and the realpath (never the declared name) is executed; after the call the file must
  still be the same inode with the same metadata and content, otherwise the call is `BLIND`. When the socket holder
  is an interpreter (`node`, `python*`, `bash`, `sh`, `perl`, `ruby`, `deno`, `bun`, ...), the SCRIPT it runs (first
  non-option argument, resolved against the holder's cwd) must also be pinned: the pinned agent binary itself, or an
  `agent_binaries.<agent>.attested_scripts` entry `{path, sha256}`. An inline program (`-c`, `-e`, `--eval`, ...) or
  an unpinned script is not attested. Honest boundary: only the entry script is pinned; the modules it loads (for
  pi, its `node_modules` tree) are NOT pinned, and only the socket holder is checked, not its ancestors.
- A responder that reports an unapproved or non-cheap model ends the agent with `FAIL_COST_TIER`; quota and auth
  refusals end it with `BLOCKED_QUOTA` / `BLOCKED_AUTH`; nothing is retried.
- Every call charges max(reported usage cost summed over all usage records, projection); usage that is absent or
  not a finite non-negative count charges the projection; usage that cannot be priced (beyond the token ceiling)
  charges the projection and the call is `FAIL`, the run continues.
- Overshoot bound: the cap refuses the NEXT call, so the window total can exceed USD 20 by at most the actual cost
  of the last call. That cost is bounded by the price row (at most 1000 USD per Mtok) times the reported tokens
  (at most 1e9), and in practice by `LH_CALL_TIMEOUT` and the one-line prompt. It is not bounded tighter: an agent
  decides its own token use.
- Every call runs under `timeout -k 10 <ceil(LH_CALL_TIMEOUT)+2>` (absolute coreutils path); the window check
  reserves `LH_CALL_TIMEOUT + 15 s`. If the harness itself is SIGKILLed, the kernel-held `timeout` still ends the
  agent.
- SIGINT / SIGTERM / SIGHUP kill the in-flight call's process group and record `CANCELLED`; the reservation stays
  charged. A stop that arrives after the reservation but before the process starts starts nothing (P8). A file
  `<ledger>.STOP` refuses every further call of both tools.
- One settle path for both tools (P2): an unpriceable usage report (for example more than 1e9 tokens) never raises;
  the reservation is settled at its projection, the call records `cost_error`, and the call (harness) or the model row
  (matrix, whose `matrix.json` is still written) is `FAIL`.
- Live mode refuses a `timeout`, `git`, `curl` or `timedatectl` that is not root-owned or is group/other-writable (P9).
- Pi / OpenCode may only use an allowed provider (deepseek); any Anthropic / Claude route is refused there. The
  child environment is built from an allowlist (passwd HOME/USER/LOGNAME, `LANG`/`LC_ALL` `C.UTF-8`, `TERM=dumb`,
  `PATH` from `child_path`, and only the credential names in `child_credential_env.<agent>`, all empty in the
  tracked config). Nothing else of the caller reaches an agent or curl; curl also gets `-q` first.
- Evidence, ledger and anchor files are written 0600 with `O_NOFOLLOW`, directories 0700. Every anchor row carries
  `"strength": "policy"` (P6): the registry is an append-only file of the same uid, so no mechanism prevents a
  rewrite (§11.4.268(C)).
- `--hermetic-test` (tests only) confines every binary to `tests/testing/fixtures` and is the only mode honouring
  `LH_FAKE_NOW_UTC`, `LH_FAKE_CLOCK_FILE` and `LIVE_WINDOW_CONFIG`. The hermetic fake clock is deterministic (P10):
  it moves only by the seconds the fixtures append to the clock file, never by real elapsed time.

## Internal behaviour

All numbers (prices, caps, timeouts, usage counts) pass one strict decimal validator: NaN, Infinity, zero (where a
positive value is needed), negatives and out-of-range values are refusals. Prices come from
`scripts/testing/live_harness_prices.json` (every row UNCONFIRMED); a model without a row is costed at a
conservative default, and every estimate is multiplied by 1.25. Argv forms live in
`scripts/testing/live_harness_agents.json` and are UNCONFIRMED until the help preflight confirms each flag.

## Retiring the unguarded matrix

The main checkout's `scripts/testing/live_model_matrix.py` is the unguarded matrix (committed in `bdc162a4`,
plus uncommitted edits there: the review cited blob 5b7952b3, re-measured 2026-12-08 as a2135923, so it is still
changing): no window, no ledger, no tier check, Claude probes in its default list, headers passed as `-H` in curl
argv. It is not touched by this vehicle. Proposal: when this vehicle lands, the guarded file here replaces it;
the main checkout's uncommitted edits are backed up (§9.2) and their owner decides keep or drop (§11.4.122).
Until then the matrix must be run only from this vehicle.

## Owed items

- Turn bound for OpenCode and Kimi: no confirmed turn-limit flag; an operator decision is owed.
- Every argv form, price row, provider name and endpoint host is UNCONFIRMED against the real CLIs and providers;
  `KIMI_URL` in the matrix is the endpoint observed in earlier ad-hoc use, UNCONFIRMED.
- Binary pins (`agent_binaries.*.sha256`) and the attested node interpreter for pi are owed by the operator.
- Whether the Kimi `--help` preflight itself touches the network is UNCONFIRMED.
- N13: socket-holder identity of the real CLIs is UNCONFIRMED (see Edge cases). For pi the operator owes an
  `attested_scripts` entry for the JavaScript entry file node runs; without it pi is at most `PROVISIONAL`. What the
  real pi actually executes was NOT re-derived in round 4 (agent homes were not read); it rests on the reviewer's
  round-3 observation, UNCONFIRMED by the author.
- Module-tree pinning (the files an interpreter loads after the entry script) and checking the holder's ancestors are
  not done; both are owed.
- P4: `assert_outside_repo` refuses only this repository, not every git work tree; the scratch directory is checked
  for any work tree separately. Widening the evidence-base check is owed.
- N14 / F15: the main checkout's unguarded `scripts/testing/live_model_matrix.py` (uncommitted edits there) is not
  touched by this vehicle; its replacement is owed (see Retiring the unguarded matrix).
- Auxiliary model calls an agent makes on its own (title generation, summaries) are not counted by the ledger
  unless the agent reports them in its usage records.
- The policy library is trusted as shipped; the control needles detect a broken classifier, not a subtly edited one.
- Redaction substitutes text in the serialised JSON. A credential-named environment value that equals a bare JSON
  number (found in round 4: a fixture variable `FAKE_IN_TOKENS=2000000000` matched the `TOKEN` name rule) is
  replaced by an unquoted placeholder and `matrix.json` no longer parses. The fixture variable was renamed; making
  redaction JSON-safe (redact string values only, or re-validate the document after redaction) is owed.
- The Claude leg waits for the D20 GO.

## Related scripts

- `scripts/testing/live_guard.py` — window config, ledger, window, tier, provider, confinement, identity, redaction.
- `scripts/testing/live_model_matrix.py` — HTTP-level availability matrix (default: the single Kimi call, no Claude).
- Tests (hermetic, fake CLIs and a fake curl only, PATH-jail canary; §11.4.289(C)(2)):
  `tests/testing/test_live_guard.py`, `tests/testing/test_live_agent_harness.py`,
  `tests/testing/test_live_model_matrix_guarded.py`; mutation runner `tests/testing/run_live_harness_mutants.py`
  (runs without arguments: its own temp work directory and the sandbox below; an empty `--sandbox` is
  refused); sandbox `tests/testing/fixtures/hermetic_sandbox.sh` (bwrap `--unshare-net`, tmpfs
  over the real evidence base, the anchor registry directory and every agent home, canaries over curl, ssh and the
  agent binaries, `env -i`; it self-checks the masks before running anything).

## Last verified

2026-12-09 (round 4; the sandbox script was `tests/testing/hermetic_sandbox.sh` then, moved to `tests/testing/fixtures/` on 2026-12-18): hermetic suites only, run inside `tests/testing/fixtures/hermetic_sandbox.sh` (bwrap `--unshare-net`,
tmpfs over the real evidence base, the anchor registry and the agent homes, canary binaries): 178 tests, three GREEN
runs with TMPDIR on disk and three with TMPDIR on tmpfs, 0 canary hits. Mutation runner: baselines GREEN before and
after, 99 mutants, 96 killed, 3 recorded EQUIVALENT with their reason in the runner (R14, V06b, B24), 0 survivors;
the reviewer's round-3 mutants X1, X2, X3, X5, X6, X7, X9, X10, X11, X15 and X21 are in the runner and killed. The
real ledger, genesis and anchor files were hashed before and after and are unchanged. No live run has been made
with this harness, and nothing here proves a live call works.
