# live_agent_harness.py

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T23:00:00Z |
| Status | active (PROVISIONAL: round 6, structural replacement after the round-5 NO-GO; not yet re-reviewed) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Retiring the unguarded matrix](#retiring-the-unguarded-matrix)
- [Guard-to-test inventory](#guard-to-test-inventory)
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
  `agent_binaries.pi.attested_exes`, otherwise the identity check fails and the verdict is `PROVISIONAL`. Even
  with every pin and attestation in place, pi is capped at `PROVISIONAL` (operator decision option A, round 5;
  see Edge cases).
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
  an unpinned script is not attested. Only `--` and a fixed list of argument-free flags PER INTERPRETER FAMILY may
  precede the script (round 6, F-6): python `-I`, `-B`, `-s`, `-S`, `-u`, `-q`, `-O`, `-OO`; node `--no-warnings`,
  `--no-deprecation`, `--enable-source-maps`; every other family (bash, sh, perl, ruby, deno, bun, ...) none, because
  `-s` / `-S` there read the program from stdin or search `PATH`. Any other option (`--require=...`, `-r`,
  `--import`, a glued `-cCODE`) makes the holder unattested (fail closed). An attested executable that is neither the
  agent's own pinned binary nor a recognised interpreter is not attested, and an interpreter is never the agent's
  own native binary even when its path is the pinned one (round 6, F-7): it must then run a pinned script.
- Option A (operator decision, round 5): `PASS` needs the process holding the provider socket to BE the agent's own
  pinned binary (same realpath, sha256 read after the call equal to the pin). A socket held by an attested
  interpreter running a pinned entry script (pi under node), or by a registered loopback proxy, satisfies the
  identity check but caps the verdict at `PROVISIONAL`, because the modules the interpreter loads (for pi, its
  `node_modules` tree) are not pinned. This holds until a release-tree manifest pin exists (owed). Honest scope
  (round 6, F-10): option A pins the FILE of the natively pinned binary only; plugins, extensions, configuration
  files and any other code that binary loads in-process at run time are outside the pin and are not proven.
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
  (matrix, whose `matrix.json` is still written) is `FAIL`. Round 5 (Q2): an `OSError` (read-only ledger, full disk,
  I/O error) or a `UnicodeError` (a ledger byte that is not UTF-8) in either settle attempt is also caught and
  recorded with its real reason; the call is then `FAIL` and the run continues. The chained reader turns an
  undecodable or unreadable ledger into a refusal.
- Live mode refuses a `timeout`, `git`, `curl` or `timedatectl` that is not root-owned or is group/other-writable (P9).
  Both the given path (the link itself, by `lstat`) and its realpath are checked.
- Post-call envelope (round 6, F-1): the call record exists before the call. Every exception after the ledger
  reservation (a decode fault, a read fault such as a directory where kimi's wire log should be, an evaluation or
  redaction fault) is recorded as `post_call_error` and makes the call `BLIND`; the settle and the call record are
  written in a `finally` block, so a reserved call is never left unsettled or unrecorded. Agent output is decoded as
  UTF-8 with replacement. A fault in one agent never stops the next agent; a `summary.json` that cannot be written
  makes the exit code `2`. The matrix applies the same envelope per probe (a non-string reported model is BLIND).
  Round 6b (author findings while finishing the replacement, not reviewer findings): the call record is built BEFORE
  the ledger reservation, so nothing that can fault sits between the reservation and the envelope; the settle
  preamble itself never raises (a call identity that is not a mapping settles at the reservation and is BLIND); in
  the matrix every provider-controlled field later hashed, joined or used as an id (`error_type`, `response_id`,
  `text`, `reported_model`) must be a string, else the probe is BLIND and the poisoned value is replaced by a
  `<non-string TYPE>` marker so nothing downstream (the determinism set, matrix.json) can fault on it. The invariant
  tested: every `reserve` row of the ledger has its `settle` row.
- Redaction (round 6, F-1/F-2/F-8): redaction never raises. JSON evidence is redacted as an OBJECT: string values
  are redacted, numbers and booleans are never rewritten, a non-finite number becomes its name as a string, and a
  KEY that holds a credential value is replaced by a unique `<REDACTED:key:N>` marker (no value is dropped). One
  case-insensitive matcher per secret set covers the raw value, its JSON-escaped forms (ASCII and non-ASCII, one and
  two levels), per-character `\u` / `\x` / `%HH` / hex / HTML-entity spellings, base64 and URL-safe base64 at
  every byte alignment, and a line break (real or `\n`) between any two characters. A secret split across string
  leaves, across NDJSON events (also with other fields interleaved) or between a text line and a JSON line is found
  on the concatenation and every covered part is replaced. The serialised result is re-checked; a document that
  still leaks, or cannot be serialised, is replaced by a `{"_redaction_failed": ...}` document (fail closed).
  Honest limits: base64 fragments shorter than 8 characters, and up to 2 bytes at each end of a base64-encoded
  secret (encoded together with their neighbours), are not matched. Desktop-session and socket-path variables
  (`XDG_SESSION_*`, `DESKTOP_SESSION`, `DBUS_SESSION_BUS_ADDRESS`, `XAUTHORITY`, `SSH_AUTH_SOCK`, ...) are not
  treated as credentials.
- `child_credential_env.<agent>` (round 6, F-3) accepts only names that END in a credential suffix
  (`_API_KEY`, `_KEY`, `_TOKEN`, `_ACCESS_TOKEN`, `_AUTH_TOKEN`, `_SECRET`, `_SECRET_KEY`, `_PASSWORD`, `_PASSWD`,
  `_CREDENTIAL(S)`) and do not start with a behaviour-changing prefix (`LD_`, `NODE_`, `NPM_`, `SSL`, `SSH_`,
  `DBUS_`, `XDG_`, `XAUTH`, `PYTHON`, `GIT_`, `GPG`, `HTTP`, `KRB5`, ...). `NODE_TLS_REJECT_UNAUTHORIZED`,
  `SSLKEYLOGFILE`, `SSH_AUTH_SOCK`, `DBUS_SESSION_BUS_ADDRESS`, `XAUTHORITY`, `NODE_AUTH_TOKEN`, `NODE_OPTIONS`,
  `PYTHONPATH` and `HTTPS_PROXY` are refused.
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

## Guard-to-test inventory

One row per guard that has a paired mutant: the mutant removes or weakens the guard, and the named test is the
first test that failed against it (machine-generated from the mutation runner's result,
`tests/testing/run_live_harness_mutants.py`; ids and descriptions are the runner's own). R01..R20, X.. and RV.. are
independent reviewers' mutants; A.., B.., C.., D.. and V.. are the author's (V.. re-express round-2 reviewer
survivors). RV12..RV14 are the round-4 reviewer's controls. V06b is no longer listed as equivalent: it is killed by
`test_untrusted_timedatectl_is_never_run`. Three mutants are recorded EQUIVALENT with their argument in the runner
(R14, B24, both accepted by the round-4 review; RW02, round 6, argued with a 3000-case check and a control needle,
not yet reviewed). E.. are the author's round-6 mutants, RW.. the round-5 reviewer's, S<file><line> the generated
per-guard-site mutants (file G = live_guard.py, H = live_agent_harness.py, M = live_model_matrix.py).

Round 6 (F-4/F-5): the reviewer's census method (one recorder before every guard statement plus a negative-control
recorder nobody calls) was re-run on the round-6 tree with the site pattern widened to `TierRefused` and
`ProviderRefused`: 174 guard sites, 153 reached, 21 unreached, negative control not hit. The 21 got one test each
(`CensusGuardUnitTests`, `CensusLiveInitTests`, `CensusRunTests` in `tests/testing/test_live_round6.py`).
`tests/testing/gen_guard_site_mutants.py` writes one mutant per guard site (raise/refuse disabled with
`if False:`, `return False,` turned into `return True,`, a downgrading verdict turned into `"PASS"`); the runner
takes them with `--extra`. The 21 site mutants of the formerly unreached sites were all KILLED (see Last verified).
The site mutants of the other 153 sites have NOT been run (owed; see Owed items); those sites are reached by a test,
which is necessary but not sufficient for a kill.

| Mutant | File | Guard (its negation) | Killed by (first test) | Status |
| --- | --- | --- | --- | --- |
| R01 | guard | window: drop the start-of-window check | `test_before_start_refused` | KILLED |
| R02 | harness | harness: drop the PER-CALL window re-check | `test_window_rechecked_before_every_call` | KILLED |
| R03 | guard | ledger: settle accepts negative/NaN | `test_settle_negative_or_nan_refused_and_none_keeps_projection` | KILLED |
| R04 | guard | ledger: lock is a no-op | `test_concurrent_reservations_never_exceed_the_cap` | KILLED |
| R05 | harness | harness: per-agent maximum call count ignored | `test_dry_run_kimi_repeats_three_still_plans_one` | KILLED |
| R06 | harness | harness: timeout/cancel does not kill the process group | `test_sigterm_kills_child_group_and_records_cancelled` | KILLED |
| R07 | guard | config: evidence base (and ledger) may live inside the repo | `test_evidence_base_inside_repo_refused` | KILLED |
| R08 | matrix | matrix: drop the per-probe window check | `test_outside_window_sends_nothing` | KILLED |
| R09 | matrix | matrix: drop the responder tier check | `test_responder_expensive_model_fails_and_stops` | KILLED |
| R10 | harness | harness: drop the responder tier check | `test_responder_reporting_expensive_model_stops_agent` | KILLED |
| R11 | harness | harness: hermetic mode no longer confines binaries (F2) | `test_non_fixture_binary_refused` | KILLED |
| R12 | guard | tier: drop the explicit fable refusal | `test_fable_refused_even_when_listed_and_classified_cheap` | KILLED |
| R13 | guard | settle: every call settled at 0 USD (round 4: the one settle_usage path) | `test_settle_usage_never_raises` | KILLED |
| R14 | harness | harness: fake clock honoured in live mode | `none (recorded equivalent in the runner)` | EQUIVALENT |
| R15 | harness | harness: scratch inside a git work tree allowed | `test_scratch_inside_git_tree_is_blind_before_reserving` | KILLED |
| R16 | matrix | matrix: dead proxy listener probed anyway | `test_proxy_not_listening_is_blind_and_not_probed` | KILLED |
| R17 | guard | window: may be EXTENDED | `test_window_cannot_be_extended` | KILLED |
| R18 | guard | ledger: --agent-cap may RAISE a sub-cap | `test_lower_caps_only_lower` | KILLED |
| R19 | guard | tier: unknown ids accepted | `test_expensive_unknown_and_fable_refused_even_when_listed` | KILLED |
| R20 | harness | harness: Claude PASS no longer capped at PROVISIONAL | `test_claude_passes_are_provisional_without_d20` | KILLED |
| A01 | guard | numbers: NaN/Infinity accepted (F3) | `test_lower_caps_only_lower` | KILLED |
| A02 | guard | numbers: zero/negative accepted (F1/F3) | `test_corrupt_nan_and_negative_rows_fail_closed` | KILLED |
| A03 | guard | usage: only the first record counted (F4) | `test_usage_extraction_variants` | KILLED |
| A04 | guard | ledger: usage absent charges 0 (F4) | `test_tamper_truncation_edit_reorder_and_deletion_refused` | KILLED |
| A05 | guard | tier: classifier inherits the caller environment (F5) | `test_environment_cannot_subvert_the_classifier` | KILLED |
| A06 | guard | tier: control needles ignored (F5) | `test_control_needles_detect_a_broken_classifier` | KILLED |
| A07 | guard | provider: Anthropic route allowed via Pi/OpenCode (F6) | `test_allowlist_and_anthropic_refusal` | KILLED |
| A08 | guard | provider: allowlist ignored (F6) | `test_allowlist_and_anthropic_refusal` | KILLED |
| A09 | guard | env: the caller's environment reaches the child (F6/N5: allowlist replaced by pass-through) | `test_child_env_is_an_allowlist` | KILLED |
| A10 | matrix | matrix: secrets in curl argv (F8) | `test_gate_open_probes_only_approved_claude_and_unregistered_proxy_is_provisional` | KILLED |
| A11 | guard | ledger: STOP file ignored | `test_stop_file_refuses` | KILLED |
| A12 | guard | ledger: deleted ledger silently reset (F9) | `test_ledger_and_anchor_both_lost_still_refused_by_genesis` | KILLED |
| A13 | guard | identity: any loopback endpoint accepted (F11) | `test_declared_ip_matches_and_loopback_needs_registration` | KILLED |
| A14 | guard | confine: binary outside the fixture root accepted (F2) | `test_hermetic_only_fixture_root` | KILLED |
| A15 | matrix | matrix: hermetic curl not confined (F2) | `test_hermetic_curl_outside_fixtures_refused` | KILLED |
| A16 | matrix | matrix: signal ignored (F10) | `test_sigterm_kills_curl_and_records_cancelled` | KILLED |
| A17 | harness | harness: cancel does not kill the child (F10) | `test_sigterm_kills_child_group_and_records_cancelled` | KILLED |
| V03 | guard | ledger load: a settle below its reservation accepted | `test_charge_below_reservation_row_refused` | KILLED |
| V04a | guard | ledger load: a second reservation row for one call id accepted | `test_duplicate_reservation_row_refused` | KILLED |
| V04b | guard | ledger reserve: duplicate call id accepted | `test_duplicate_reserve_call_refused_by_reserve` | KILLED |
| V06a | guard | clock: NTP check always passes | `test_only_exact_yes_with_rc0_counts` | KILLED |
| V06b | guard | clock: timedatectl found on the caller's PATH | `test_trusted_timedatectl_is_run` | KILLED |
| V06c | guard | clock: timedatectl inherits the caller environment | `test_clean_env_for_timedatectl` | KILLED |
| V11 | harness | harness: no cancel re-check after Popen (signal race) | `test_cancel_after_popen_kills_at_once` | KILLED |
| V13 | harness | harness: PASS without a reported model id | `test_reported_model_absent_is_provisional` | KILLED |
| V17 | harness | harness planning: window budget 5 s instead of timeout + kill grace | `test_planning_window_budget_includes_timeout_and_grace` | KILLED |
| V18 | harness | harness per call: window budget 5 s instead of timeout + kill grace | `test_window_rechecked_before_every_call` | KILLED |
| V21 | matrix | matrix: LM_CURL_BIN etc. honoured in live mode | `test_live_mode_refuses_curl_override_before_anything` | KILLED |
| V24 | guard | config: a private / link-local endpoint literal accepted | `test_live_dns_answers_must_be_global` | KILLED |
| B01 | guard | chain: seq/prev not verified (N4) | `test_tamper_truncation_edit_reorder_and_deletion_refused` | KILLED |
| B02 | guard | anchor: truncation below the anchor accepted (N4) | `test_tamper_truncation_edit_reorder_and_deletion_refused` | KILLED |
| B03 | guard | anchor: rewritten anchored head accepted (N4) | `test_tamper_truncation_edit_reorder_and_deletion_refused` | KILLED |
| B04 | guard | anchor: deleted ledger silently reset (N4) | `test_tamper_truncation_edit_reorder_and_deletion_refused` | KILLED |
| B05 | guard | anchor: rows appended outside the guard accepted (N4) | `test_crash_between_append_and_anchor_is_recovered` | KILLED |
| B06 | guard | anchor: unanchored ledger accepted (N4) | `test_unanchored_ledger_refused` | KILLED |
| B07 | guard | anchor: evidence_base edit resets the cap (N4) | `test_editing_evidence_base_cannot_reset_the_cap` | KILLED |
| B08 | guard | anchor: new window id over the same range restarts spend (N4) | `test_editing_evidence_base_cannot_reset_the_cap` | KILLED |
| B09 | guard | dns: non-global answers accepted (N1) | `test_live_dns_answers_must_be_global` | KILLED |
| B10 | guard | identity: socket holder not attested (N1) | `test_holder_must_be_attested` | KILLED |
| B11 | guard | live env: redirect variables honoured (N1) | `test_every_env_read_is_classified` | KILLED |
| B12 | guard | repo check: dangling symlink into the repo accepted (N3) | `test_dangling_symlink_into_repo_refused` | KILLED |
| B13 | matrix | matrix: curl reads ~/.curlrc (N9) | `test_curl_q_is_the_first_argument` | KILLED |
| B14 | matrix | matrix: PASS on N < 3 (N10) | `test_defaults_send_one_kimi_call_and_no_claude` | KILLED |
| B15 | guard | prices: zero price accepted (N11) | `test_known_unknown_and_bad_prices` | KILLED |
| B16 | guard | numbers: no finite ceiling (N11) | `test_corrupt_nan_and_negative_rows_fail_closed` | KILLED |
| B17 | harness | binary: sha256 pin mismatch runs (N1) | `test_pin_mismatch_is_blind_before_any_invocation` | KILLED |
| B18 | harness | binary: unpinned binary may PASS (N1) | `test_unpinned_binary_is_at_most_provisional` | KILLED |
| B19 | harness | harness: no kernel-held kill bound (N8) | `test_cancel_after_popen_kills_at_once` | KILLED |
| B20 | harness | harness: window budget ignores the kill grace (N8) | `test_window_rechecked_before_every_call` | KILLED |
| B21 | guard | settle: an unpriceable usage raises out of settle_usage (N8 / P2) | `test_settle_usage_never_raises` | KILLED |
| B22 | harness | harness: dry-run with a BLIND row exits 0 (N12) | `test_dry_run_with_a_blind_row_exits_two` | KILLED |
| B23 | guard | files: evidence directories world-readable (N12) | `test_evidence_ledger_and_anchor_files_are_private` | KILLED |
| B24 | guard | files: evidence files world-readable (N12) | `none (recorded equivalent in the runner)` | EQUIVALENT |
| B25 | guard | env: every *_API_KEY reaches the child (N5) | `test_child_env_is_an_allowlist` | KILLED |
| X1 | harness | live binary inside the repository accepted | `test_live_binary_inside_the_repository_is_blind` | KILLED |
| X2 | harness | unpinned binary attested | `test_unpinned_binary_is_at_most_provisional` | KILLED |
| X3 | guard | Claude credential passed to a non-Claude agent | `test_child_credential_env_validated` | KILLED |
| X5 | guard | only an identical range counts as overlap | `test_partially_overlapping_new_window_id_refused` | KILLED |
| X6 | guard | two unanchored rows accepted | `test_crash_between_append_and_anchor_is_recovered` | KILLED |
| X7 | harness | N=2 reaches PASS | `test_two_passes_are_provisional` | KILLED |
| X9 | harness | no kernel-held SIGKILL bound | `test_cancel_after_popen_kills_at_once` | KILLED |
| X10 | guard | socket holder hash mismatch accepted | `test_holder_must_be_attested` | KILLED |
| X11 | guard | evidence-base change under the same window id accepted | `test_editing_evidence_base_cannot_reset_the_cap` | KILLED |
| X15 | guard | pre-existing loose file never tightened | `test_private_modes` | KILLED |
| X21 | guard | anchor dir nested in the evidence base accepted | `test_live_config_may_not_name_an_anchor_dir_and_hermetic_must` | KILLED |
| C01 | guard | P1: an interpreter holder needs no pinned script | `test_interpreter_holder_needs_its_pinned_script` | KILLED |
| C02 | guard | P1: swapped script accepted | `test_interpreter_holder_needs_its_pinned_script` | KILLED |
| C03 | guard | P1: an inline program's argument taken as a script | `test_inline_programs_are_named` | KILLED |
| C04 | guard | P5: a file changed during the call passes as unchanged | `test_pin_file_and_unchanged` | KILLED |
| C05 | harness | P5: a changed binary is not BLIND | `test_binary_changed_during_the_call_is_blind` | KILLED |
| C06 | harness | P5: the declared name is executed instead of the hashed realpath | `test_symlinked_binary_is_executed_by_its_hashed_realpath` | KILLED |
| C07 | harness | P8: a stop before Popen still starts | `test_cancel_before_popen_starts_nothing` | KILLED |
| C08 | guard | P10: the fake clock ignores its advance file | `test_fake_clock_is_deterministic_and_moves_only_by_the_advance_file` | KILLED |
| C09 | guard | P2: an unpriceable usage leaves the call unsettled | `test_unpriceable_usage_fails_and_charges_projection_without_crashing` | KILLED |
| C10 | matrix | P2: an unpriceable usage is not a FAIL in the matrix | `test_unpriceable_usage_is_fail_with_matrix_json_not_a_traceback` | KILLED |
| C11 | guard | P9: a non-root-owned system tool is trusted | `test_harness_live_refuses_an_untrusted_timeout` | KILLED |
| C12 | guard | P6: anchor strength not declared | `test_anchor_rows_declare_policy_strength` | KILLED |
| C13 | harness | P1: the pinned binary is not accepted as the script it is | `test_kimi_pass_is_provisional_because_n_is_one` | KILLED |
| C14 | guard | P1: an interpreter option before the script hides the script | `test_interpreter_holder_needs_its_pinned_script` | KILLED |
| RV01 | guard | P5: pin ignores mtime/ctime (in-place swap-and-restore) | `test_curl_changed_during_probe_is_never_pass` | KILLED |
| RV02 | guard | P5: pin hashes the declared name, follows symlinks | `test_the_realpath_is_what_is_hashed` | KILLED |
| RV03 | guard | P9: a root-owned symlink to a user-writable tool is trusted | `test_dangling_or_foreign_link_refused` | KILLED |
| RV04 | harness | P9: harness live mode never checks timeout/git ownership | `test_harness_live_refuses_an_untrusted_timeout` | KILLED |
| RV05 | matrix | P9: matrix live curl not checked | `test_matrix_live_refuses_an_untrusted_curl` | KILLED |
| RV06 | harness | harness live mode skips the NTP gate | `test_harness_live_refuses_an_unsynchronised_clock` | KILLED |
| RV07 | matrix | P5: matrix ignores a curl changed during the probe | `test_curl_changed_during_probe_is_never_pass` | KILLED |
| RV08 | guard | redaction: only *KEY* env names redacted | `test_credential_names_accepted` | KILLED |
| RV09 | guard | P1: only -c recognised as an inline program | `test_inline_programs_are_named` | KILLED |
| RV10 | guard | P1: node/bash/sh... not treated as interpreters | `test_every_interpreter_name_needs_its_pinned_script` | KILLED |
| RV11 | guard | X5 boundary: touching windows refused (false-positive direction) | `test_adjacent_windows_are_accepted` | KILLED |
| RV12 | harness | control: pin_unchanged never consulted after the call | `test_binary_changed_during_the_call_is_blind` | KILLED |
| RV13 | guard | control: LM_* no longer refused in live mode | `test_every_env_read_is_classified` | KILLED |
| RV14 | guard | control: a vanished pinned file is unchanged | `test_pin_file_and_unchanged` | KILLED |
| D01 | harness | Q1 option A: an interpreter-held agent reaches PASS | `test_claude_enabled_runs_but_is_provisional_without_d20_go` | KILLED |
| D02 | guard | Q1: a native holder swapped after the pin counts as native | `test_native_holder_function` | KILLED |
| D03 | guard | Q1: a native-pin mismatch accepted | `test_native_pin_mismatch_is_refused` | KILLED |
| D04 | guard | Q1(b): an unknown interpreter option before the script fails open | `test_unknown_option_before_the_script_fails_closed` | KILLED |
| D05 | guard | Q1(c): an attested non-interpreter non-native exe accepted on its hash alone | `test_attested_non_interpreter_non_native_fails_closed` | KILLED |
| D06 | guard | Q1(e): a non-credential name (NODE_OPTIONS) passes as a credential | `test_non_credential_name_refused` | KILLED |
| D07 | harness | Q1: the pinned binary is never native (option A never PASS) | `test_attested_returns_native_only_for_a_matching_pin` | KILLED |
| D08 | guard | Q2: OSError in the first settle attempt raises | `test_first_attempt_fails_second_settles_projection` | KILLED |
| D09 | guard | Q2: OSError/UnicodeError in the second attempt raises | `test_oserror_in_both_attempts` | KILLED |
| D10 | guard | Q2: a ledger decode fault reported as a malformed usage | `test_unicode_error_is_a_ledger_fault_not_a_usage_fault` | KILLED |
| D11 | guard | Q2: the chained reader lets a decode fault escape | `test_real_ledger_with_a_non_utf8_byte` | KILLED |
| D12 | guard | Q3: the post-serialisation re-check is skipped | `test_a_secret_surviving_serialisation_fails_closed` | KILLED |
| D13 | guard | Q3: string leaves not redacted | `test_deleted_ledger_with_genesis_refused` | KILLED |
| D14 | harness | Q3: harness evidence redacted as serialised text | `test_harness_write_redacts_the_object` | KILLED |
| D15 | matrix | Q3: matrix.json redacted as serialised text | `test_number_equal_to_a_credential_value_survives_in_matrix_json` | KILLED |
| D16 | guard | Q3: the JSON-escaped spelling of a secret not redacted | `test_free_text_escaped_form_redacted` | KILLED |
| D17 | guard | Q3: self-check ignores the structured path | `test_self_check_covers_the_structured_path` | KILLED |
| D18 | harness | Q3: wire error truncated before redaction | `test_wire_error_is_redacted_before_truncation` | KILLED |
| D19 | guard | Q3: NDJSON stdout redacted as text | `test_ndjson_stays_parseable` | KILLED |
| D20 | guard | RV03 fix: a symlink's own 0777 mode refuses a safe tool (false refusal) | `test_trusted_tool_must_be_root_owned_and_not_writable` | KILLED |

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
- Release-tree manifest pinning (a hash over every file an interpreter can load from the release directory, checked
  with stat after the call) and checking the holder's ancestors are not done; both are owed. Until the manifest pin
  exists, pi (and any interpreter-held agent) is at most `PROVISIONAL` (option A).
- P4: `assert_outside_repo` refuses only this repository, not every git work tree; the scratch directory is checked
  for any work tree separately. Widening the evidence-base check is owed.
- N14 / F15: the main checkout's unguarded `scripts/testing/live_model_matrix.py` (uncommitted edits there) is not
  touched by this vehicle; its replacement is owed (see Retiring the unguarded matrix).
- Auxiliary model calls an agent makes on its own (title generation, summaries) are not counted by the ledger
  unless the agent reports them in its usage records.
- The policy library is trusted as shipped; the control needles detect a broken classifier, not a subtly edited one.
- Minor-class follow-ups of review round 4 (not fixed here, to be filed as tracked items): Q6 (P4 above), Q7 (a
  pre-`Popen` cancel keeps the reservation charged; conservative direction), Q8 (the quarantine README does not
  record that a test run wrote the real ledger header and anchor row), the window-config / price-schema / "other"
  guard groups of the round-4 census that no test reaches, N7 (Kimi `default_model` key UNCONFIRMED), N13, and the
  enumerated (not whole-home) masks of `hermetic_sandbox.sh`.
- The Claude leg waits for the D20 GO.
- Mutation-runner measurement (round 6b, author finding, §11.4.273): until round 6 the runner counted every
  non-zero suite exit as KILLED. Measured 2026-12-09 on this host under saturated disk I/O (PSI io full avg10
  about 50): a full suite run took 4863 s and 18 tests errored only with their own 180 s `TimeoutExpired`; the
  same 19 tests passed alone in 78 s. Such a run would have reported a surviving mutant as KILLED. `classify()`
  now needs at least one non-timeout test failure for KILLED; a timeout-only run, a run that never printed
  `Ran N tests` (sandbox refusal, import crash, a wrapper exiting 0), and a run over `SUITE_WALL_S` (7200 s) are
  INCONCLUSIVE and make the runner exit 1. A baseline is GREEN only with `Ran N tests` and an `OK` line.
  A timeout-only INCONCLUSIVE mutant is settled by `--confirm RESULTS.json`: it re-runs only the timed-out
  tests (`-k` filters from `killed_by`) in the order control, mutant, control, mutant from the same frozen tree;
  `confirm_decision()` gives KILLED only when both controls are GREEN and both mutant runs fail (a failure or
  a timeout), SURVIVED when any mutant run passes, and INCONCLUSIVE otherwise (a control hit by load, a run
  that never ran).
  Tests: `tests/testing/test_mutation_runner_classify.py` (16 pure unit tests; 4 paired mutants of `classify`
  and `baseline_status` and 6 of the confirmation logic all KILLED, see Last verified). The suites' 180 s per-subprocess limit is itself
  load-sensitive: on a saturated host a full suite run can go RED by timeouts alone (owed: a load-scaled limit).
- Round 6 owed (honest gaps, not done in this round): the generated site mutants of the 153 guard sites the census
  reached were not run (only the 21 formerly unreached ones were); no fresh census was run after the 23 census tests
  were added (the 21 kills show each of those sites is now executed); the fake agent holds its socket 1.5 s so the
  0.1 s holder sampler sees it under heavy host load (a timing assumption, not a proof); F-10 (option A scope) is a
  documentation note only; base64 redaction covers the three alignments of fragments of at least 8 characters, so a
  shorter base64 fragment of a secret is not found; three post-call fault paths have no paired mutant: the
  never-raising `except` of `redact`, the `_kill_current()` in the `finally` of `call`, and the failed summary write
  (exit 2).

## Related scripts

- `scripts/testing/live_guard.py` — window config, ledger, window, tier, provider, confinement, identity, redaction.
- `scripts/testing/live_model_matrix.py` — HTTP-level availability matrix (default: the single Kimi call, no Claude).
- Tests (hermetic, fake CLIs and a fake curl only, PATH-jail canary; §11.4.289(C)(2)):
  `tests/testing/test_live_guard.py`, `tests/testing/test_live_agent_harness.py`,
  `tests/testing/test_live_model_matrix_guarded.py`, `tests/testing/test_live_round5.py`, `tests/testing/test_live_round6.py`;
  mutation runner `tests/testing/run_live_harness_mutants.py` (`--extra`, `--suites`, `--failfast`) with the
  per-guard-site generator `tests/testing/gen_guard_site_mutants.py`
  (refuses to run without `--sandbox`); sandbox `tests/testing/hermetic_sandbox.sh` (bwrap `--unshare-net`, tmpfs
  over the real evidence base, the anchor registry directory and every agent home, canaries over curl, ssh and the
  agent binaries, `env -i`; it self-checks the masks before running anything).

## Last verified

2026-12-09 (round 5): hermetic suites only (`test_live_guard`, `test_live_agent_harness`,
`test_live_model_matrix_guarded`, `test_live_round5`), run inside `tests/testing/hermetic_sandbox.sh`: 244 tests,
GREEN in every full run, 0 canary hits. RED-first: the new and changed round-5 tests run against tip 8f533277 gave
29 failures and errors of 89 (among them the option-A test: a pi whose socket is held by the attested interpreter
running a pinned entry script was PASS there). Mutation runner: 133 mutants (99 of round 4, RV01..RV14 verbatim,
D01..D20 new), baselines GREEN before and after; 130 killed, 2 recorded EQUIVALENT (R14, B24), 1 survivor (D18) in
the first run. D18 exposed a test whose secret lay wholly past the 400-character cut; the test was fixed and D18
re-run alone between two GREEN baselines: KILLED. The test fix landed while the first run was still going (after
about 120 mutants), so the last mutants of that run saw the fixed test. No live run, network or model call was made,
and nothing here proves a live call works.
