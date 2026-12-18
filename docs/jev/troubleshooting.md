# Jev Decision Layer — Troubleshooting

| Field | Value |
| --- | --- |
| Revision | 14 |
| Created | 2026-10-23 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |
| Status summary | Symptom, cause, action, and the command that shows which it is. |
| Authority | Constitution §11.4.279–§11.4.286. The canonical anchor texts and the scripts govern where this document and they disagree. |
| Scope | Universal (§11.4.17). |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation |
| Fixed summary | — |
| Continuation | none |

Related: [governance guide](governance-guide.md) · [bootstrap reference](bootstrap-reference.md) · [diagrams](diagrams.md)

## Table of contents

- [Bootstrap](#bootstrap)
- [Detection](#detection)
- [Gate and MCP](#gate-and-mcp)
- [Calibration](#calibration)
- [Hosted credit and failover](#hosted-credit-and-failover)
- [Placement](#placement)
- [Status](#status)
- [Why was the decision layer not active?](#why-was-the-decision-layer-not-active)

## Bootstrap

| Symptom | Cause | Action |
| --- | --- | --- |
| Exits 2 at once, "refusing to hang" | No TTY and no `--non-interactive` | Re-run with `--non-interactive` or from a terminal. |
| Exits 2, "jq is a hard prerequisite" | `jq` not on PATH | Install `jq`, re-run. A pending stamp `missing-prerequisite:jq` was written. |
| Exits 3, "operator-required stop" | A managed clone under `$JEV_BOOTSTRAP_HOME` has local changes | Resolve it by hand (commit, stash or move it), re-run. Nothing was overwritten. |
| Exits 5, `RESULT rc 5: no usable decision endpoint` | Every detected endpoint was probed and answered non-2xx or was unreachable | Read the `WARNING:` lines and `jev-status.sh` "Endpoint health": `no_credit` (HTTP 402) means add credit on that provider; `401`/`403` means the key is refused; `rate_limited` (429) means wait. A local `llmctl-*` endpoint that is unreachable means no gateway runs (see Placement below). |
| Exits 5, `RESULT rc 5: detected, not wired` | Endpoints exist but no agent is wired: no consent, or a placeholder key so default-on did not engage | Run `bootstrap.sh --default-on` with a real key in the keys file, or `--yes`. The log line `default-on not engaged: <why>` names the reason. |
| `RESULT rc 0: detected, NOT wired - the operator opted out` | `$JEV_CONFIG_DIR/wiring.disabled` exists or `JEV_WIRING=off` | Intended. Remove the marker to wire again. Nothing is served while opted out. |
| Wiring reads `not wired` although `jev-gate.sh` appears in `settings.json` | The command mentions the gate without running it: as an assignment value (`X=/x/jev-gate.sh`), in a comment, as an argument of another command (`echo /x/jev-gate.sh`), as a renamed file (`jev-gate.sh.disabled`), or with an unterminated quote | Wiring is decided structurally: a PreToolUse hook command counts only when one of its simple commands runs a file named exactly `jev-gate.sh`, directly, through `env`/`exec`, through `sh`/`bash`/`zsh`/`dash`, or through such an interpreter's `-c` script (3 levels deep). Variables, `$(...)`, aliases and a script fed on stdin are not expanded. Point the command at the gate itself. |
| Post-update hook prints `jev-bootstrap: rc 5 ...` | Same as the two rc 5 rows above | It is a warning, not a deferral; the pull completed. |
| Stage 2 shows `source=unavailable`, pending `provision requires consent` | Cloning is consent-gated; the default (and the post-update hook) never touches the network | Re-run with `--allow-clone` (or `--yes`), or provide `LLMCTL_DIR` / `CLAUDE_TOOLKIT_DIR`, or recurse submodules (`git submodule update --init submodules/llmctl submodules/claude_toolkit`), re-run. |
| Stage 2 `source=unavailable` with reason `git clone failed` | Offline, no SSH key, or host unreachable | Fix access and re-run; the stage is retried automatically (it is never cached as done). |
| Stage 2 shows `ref_status=pin-not-reachable` | The manifest ref is not in that clone | `git -C <clone> fetch`, or fix the ref in `helix-deps.yaml`. |
| Stage 4 `skipped toolkit-unavailable` | The toolkit checkout has no `scripts/jev-setup.sh` (true at pin `1f6dad3`) | Move the pin to a toolkit commit that ships the Jev scripts, or point `CLAUDE_TOOLKIT_DIR` at one. |
| Stage 4 `pending-consent` | Agent homes not allowed to be edited | Read the printed audit lines, then re-run with `--yes`. |
| Stage 4 `failed jev-setup rc=N` | The toolkit installer refused or failed | Run `jev-setup.sh --check --agents <agent>` and read its output; rc 3 means consent was missing. |
| Pending stamp does not clear | The last run recorded outstanding reasons | `jev-status.sh` prints the reason; resolve it and re-run — a clean run removes the file. |
| Second run rewrites files | A managed file was hand-edited, or an input changed | Check which stage printed `running`; its inputs differ. Delete `bootstrap.stamp` only to force a full re-evaluation. |

## Detection

| Symptom | Cause | Action |
| --- | --- | --- |
| `endpoints: []` with a reason | No decide profile running and no cache entries | Lawful (§11.4.279(B)). Start a profile (`llmctl start decide-tiny`, `llmctl decide serve`) or add a hosted key, then `claude-providers sync-jev` and re-run. |
| `reachable=null` on a cache entry | The cache records resolution, not a probe | Probe with `CMA_JEV_LIVE=1 claude-providers sync-jev` (this contacts the provider), or call `jev_models`. |
| `reachable=false` on `llmctl-<profile>` | The profile runs but the gateway does not | `llmctl decide serve --status`, then `llmctl decide serve`. |
| Native profile `decide-kev-*` answers 503 | Gateway started without `LLMCTL_DECIDE_NATIVE=1` | Restart the gateway with it set. |
| Downloaded a profile but still no endpoint | Download does not start it | Start it, then re-run bootstrap. |

## Gate and MCP

| Symptom | Cause | Action |
| --- | --- | --- |
| Rows show `fallback":"timeout"` | `JEV_GATE_TIMEOUT` (2 s) shorter than the engine's latency | Raise it, or use a faster profile. On CPU the gateway budget can be 120 s. |
| Rows show `endpoint_error` | Endpoint unset or unreachable; TLS or CA problem on `https://` | Check `JEV_BASE_URL`, `JEV_CA_FILE`, and that the key variable NAME in `JEV_KEY_VAR` is set; `curl --cacert` the `/healthz` path by hand. |
| HTTP 401 / 429 from the gateway | Missing or wrong bearer key; repeated failures are throttled | Check `JEV_KEY_VAR` names a set variable. Do not print its value. |
| HTTP 422 `readout_failed` | The model did not answer an option letter | Not retryable for that input; reword the question or use another profile. |
| Nothing is blocked | Mode is shadow, or `JEV_GATE=off` | `jev-status.sh` shows the mode; `gate-off.log` shows kill-switch uses. |
| opencode does not gate an MCP or subagent call | Platform limitation | Recorded in `~/.config/opencode/jev-coverage-gaps.md`. |
| `jev_ask` returns `isError` | Endpoint unreachable or key unresolved | Same checks as `endpoint_error`; the server never hangs. |
| Route result has `degraded:true` | No candidate met `min_confidence`, or candidates disagreed | Inspect the candidates; the answer returned is the highest-priority live one. |

## Calibration

| Symptom | Cause | Action |
| --- | --- | --- |
| "nothing calibratable" (rc 1) | Rows lack question, criteria and state text | Needs a logging schema that records them (governance guide, limitations). rc 1 has exactly two meanings: no decisions were logged, or none was calibratable; in both cases the status file was written, except under `--dry-run`, which writes nothing. Since round 5 (2026-12-15) every other failure is rc 3, never rc 1 (see the rc 3 rows below), so the scheduler can treat rc 1 as "ran, nothing to do". |
| rc 2 "no label command" | No `JEV_CALIBRATE_ALIAS_CMD` and no toolkit alias file | Set the command, or install the toolkit aliases. |
| Many `label_errors` | Read `per_type.<t>.label_error_classes` in `jev-thresholds.json`: `timeout` (the call outlived its timeout), `cmd_failed` (non-zero exit, no label: quota, auth, missing tool), `unparseable` (no `{"label": …}` object), `invalid_label` (a label that is not one of the question's criteria keys) | `timeout`: the adaptive timeout grows from the measured latency (`labeller.latency_p90_s` in the status file); raise `JEV_CALIBRATE_LABEL_TIMEOUT_MAX` if p90 sits at the ceiling. `cmd_failed`: fix the labeller (quota, login); `labeller_unavailable: true` means the run stopped after `JEV_CALIBRATE_FAIL_FAST` consecutive failures. `unparseable`/`invalid_label`: use a command that emits bare JSON with a criteria key. Errors are never counted as agreement or disagreement. |
| `not_attempted` > 0, `labeller.budget_exhausted: true` | The run hit `JEV_CALIBRATE_RUN_BUDGET_S` (default 3300 s, under the units' 3600 s) | Allow parallel labelling (memory/thread headroom permitting, `labeller.parallelism_inputs`), lower `--sample`, or raise the budget together with `TimeoutStartSec`. |
| Calibration never runs; `calibration-schedule.log` shows only `host-busy` | The host stays above the load gate | After `JEV_CALIBRATE_MAX_BUSY_SKIPS` (default 16) busy windows that had work, the next window runs anyway as `starvation-bound(...) low-priority serial` (nice 19, idle IO, P=1). Memory PSI above `JEV_CALIBRATE_HARD_MEM_PSI` (default 20) is never overridden and skips the run even when `JEV_CALIBRATE_MAX_MEM_PSI` is set above it; the counter is in `calibration-schedule.state.json` and is reset only by a run that really happened (calibrator rc 0 or 1), never by a skip (rc 75), a refusal (rc 2) or a failure. |
| `calibration-schedule.log` and the unit's stdout show `psi-unreadable` or `loadavg-unreadable`, or `skipped (memory pressure cannot be measured: fail closed ...)` (rounds 9-10) | The scheduler could not read a host-load input: a PSI file (`/proc/pressure/cpu`, `/proc/pressure/memory`) missing, empty, a directory, or without a `some avg10=<number>`, or the load average file (`/proc/loadavg`) missing, empty or not a number. The line says which input. **Memory PSI unusable: the run is REFUSED (fail closed, operator decision 2026-12-16)**: nothing is calibrated, exit 2 so the systemd unit shows `failed` (operator decision 2026-12-16; every other skip is exit 0; `systemctl --user reset-failed` clears the state), `skip ... reason=fail-closed-memory-ceiling` in the log, on every window until the file is readable; the starvation bound never overrides it. **CPU PSI or load average unusable: logged, the run continues** (that input does not apply) | Check `ls -l /proc/pressure/` (a kernel without PSI, or `psi=0` on the kernel command line, has no such files; so does a restricted container): re-enable PSI, or calibrate by hand with `jev-calibrate.sh --now` (not gated by the scheduler). A host whose inputs are all readable prints no such line. Policy and the defined behaviour on the quiet / busy-skip / forced paths: `docs/findings/jev_scheduler_unreadable_psi_policy.md` |
| `jev-calibrate-schedule: warning: could not disable <unit>` on `--uninstall --apply` (round 8) | `systemctl --user disable --now` failed for that timer (it was never loaded, or the user manager is not reachable). The unit file is still removed and the exit status stays 0 | If the timer is still active, run the command the warning names: `systemctl --user disable --now <unit>`. The warning goes to stderr; stdout carries no such text |
| stderr `HOST OVER ITS CEILING: no labelling call started (...)`, `labeller.host_refused: true` | Before a wave the host had less available RAM than its reserve (`JEV_CALIBRATE_RAM_RESERVE_PCT`, default 40% of total) plus one call's ESTIMATED size (`JEV_CALIBRATE_LABEL_MEM_MB`, default 600), or less thread headroom than one call (`JEV_CALIBRATE_THREAD_SHARE_PCT`, default 50%, of `RLIMIT_NPROC` minus used threads, over `JEV_CALIBRATE_LABEL_THREADS`, default 64). Rows left are `not_attempted`, never errors. `labeller.host_refusal` names the measurement | Run again when the host is quieter. The check is an admission check against an estimate at the start of each wave, not a cap on what a running call uses (UNCONFIRMED whether 600 MB is right for your labeller; the only measurement is one 540 MB whole-run peak). |
| rc 75 `another calibration run holds ...; this run labels nothing` | A second calibrator started while one holds the run lock (`jev-calibrate.lock` in the state dir) | Nothing was read or written; the scheduler logs it as a skip and exits 0. Wait for the first run. A lock is held only while its process lives (flock), so a crashed run never leaves a stale lock. |
| rc 3 `internal error: a step failed with status N outside this script's own exits` | A step the calibrator did not expect to fail did (an unwritable or missing state, config or evidence directory, a path that is a file, a failing tool such as `jq`). An exit trap maps every exit the script did not choose to rc 3 | Nothing was changed: both copies of `jev-thresholds.json` and the status file are staged first and renamed only when all are staged, so they are left as they were. Fix the directory or tool named on stderr and re-run. The scheduler treats rc 3 as a failure (the unit fails) and does not reset its busy-skip counter. |
| rc 3 `COMMIT INCOMPLETE: could not rename into <file>; already replaced: <files>` | A rename failed after the first one succeeded (the directory became unwritable between the renames) | The named files are new and the rest are old, so they disagree. Make the directory writable and re-run; the next run rewrites all of them. |
| rc 3 `cannot create <config dir> or <evidence dir>` / `cannot open the run lock` / `cannot create the state dir` | The directory cannot be created or is a file | Nothing was labelled or written. Fix the path and re-run. |
| rc 3 `internal error: missing or unreadable result record` | A labelling call's worker died before it wrote its result (killed from outside, out of memory) | Nothing is written. Look for an OOM kill or a signal in the system log at that time, then re-run. |
| rc 2 `the reply cap reader failed its behaviour probe (...)` | Before the first call the calibrator tests the reader that caps a reply (single-byte writes, each awaited, then a write across a 6-byte cap) and the reader did not keep exactly the cap or did not stop by itself. In production the reader is `python3 -I`; this means python3 is missing or broken, or the scratch directory could not hold the probe's FIFOs | Check `python3 -I -c 'import os'` as the user the unit runs as and that `TMPDIR` is writable. Nothing was labelled or written. |
| rc 2 `cannot read this run's own process group (...)` | Neither `/proc/<pid>/stat` nor `ps -o pgid=` gave a plain integer above 1 | The calibrator refuses before any call, because a reap without knowing its own group could signal itself (§11.4.263). Check that `/proc` is mounted and `ps` works in the unit's environment. |
| rc 2 `this host's mv cannot rename with -T` | The startup probe found an `mv` that cannot do `mv -fT` (not GNU coreutils), or one that accepts `-T` but moves a file into a directory instead of failing | The calibrator refuses before any labelling call, because its commit step relies on `mv -T` failing when a directory is in the way. Put GNU coreutils `mv` first on PATH and re-run. |
| `warning: could not remove the scratch dir` / `could not remove the staged copy` (stderr, exit status unchanged) | The cleanup at exit could not delete its scratch directory (under `$TMPDIR`) or a staged `.jev-stage.*` copy next to a thresholds or status file | Nothing is wrong with the result; delete the named path by hand. A leftover `.jev-stage.*` file holds a copy of the new thresholds or status. |
| rc 130/143 with `the commit was completed first` (`stopped by a signal during the commit` or, since round 7, `stopped by a signal after the commit`) | INT/TERM arrived while the commit renames ran (the signal waited for the last rename), or later, while the old backups were pruned or the report was printed | The whole set (both copies of `jev-thresholds.json` and the status) is from this run; nothing to repair. rc 130/143 without that line means the run was stopped before the commit and nothing was written (a signal during a commit whose rename fails is rc 3 with the `COMMIT INCOMPLETE` line above, not 130/143). |
| Scheduler exit 2 `could not take the schedule state lock or write busy_skips; cannot determine` | In a busy window the scheduler could not count the skip (state directory unwritable, or the lock held for 30 s) | The calibrator was not run and the count was not changed. Fix the state directory permissions; a count that cannot be stored would otherwise starve calibration forever. A failed reset after a run is logged as `write busy_skips to reset it` and the run's own exit code is kept. |
| rc 3 `internal error: the run clock (date +%s%N) did not answer with digits` (or `answered N digits`) | The calibrator measures the run budget with `date +%s%N`. A `date` that does not print `%N` as nanoseconds, a different `date` first on PATH, or an answer with a leading zero or more than 19 digits cannot be used for the budget arithmetic, so the run stops before any call | `date +%s%N` must print only digits (19 today). Check which `date` is first on the unit's PATH (`command -v date`) and run `date +%s%N`. |
| rc 2 `...TIMEOUT_MIN/MAX=... plus 2 x JEV_CALIBRATE_KILL_GRACE_S=... is not below JEV_CALIBRATE_RUN_BUDGET_S` (or `JEV_CALIBRATE_LABEL_TIMEOUT=...` for a fixed timeout) | A call lasts at most its timeout plus twice the kill grace (TERM grace, then the reap grace or the output reader's deadline). A timeout bound for which that sum is at or above the run budget would let the run pick a timeout with which no call can start: some time always passes before the first call (since 2026-12-15 a sum EQUAL to the budget is refused too; before, it was accepted and then labelled nothing whenever a second boundary fell in the first fraction of a second) | Lower `JEV_CALIBRATE_LABEL_TIMEOUT_MAX` (or `_MIN`, or the fixed timeout) below budget minus 2 x grace (by at least the few seconds the run needs before its first call), or raise the budget together with the unit's `TimeoutStartSec`. The calibrator does not read `TimeoutStartSec`; keep budget + 120 s under it (the shipped units: 3300 s + 120 s under 3600 s, pinned by a test). |
| Tuning knobs (all strictly validated; a bad value is rc 2 and names the knob) | `JEV_CALIBRATE_PARALLEL_MAX` (default 4, 1..64) caps calls per wave; `JEV_CALIBRATE_TIMEOUT_GROWTH` (default 2) multiplies the timeout after a wave with a timeout; `JEV_CALIBRATE_KILL_GRACE_S` (default 5) is the grace between TERM and KILL for a call (and for what it leaves behind) | A call lasts at most timeout + 2 x grace; a wave starts only while elapsed time + timeout + 2 x grace still fits the budget. Each call's reply is capped at 2 MiB, counted in bytes, while it is written: a python3 reader keeps at most 2 MiB and stops reading, so a labeller that keeps writing gets SIGPIPE or EPIPE (usually `cmd_failed`; `unparseable` if it exits 0 anyway); at most 1 MiB of what was kept is parsed (a label after that is `unparseable`). |
| Type stays shadow with `insufficient-sample` | Fewer labeled rows than `JEV_CALIBRATE_MIN_SAMPLE` | Collect more shadow decisions. |
| A type was DEMOTED | It was promoted before and now misses the floor | Intended; it reverts to shadow. The previous file is `jev-thresholds.<epoch>.json`. |
| Banner/report says `Calibration: UNREADABLE SCHEMA` | `jev-calibration-status.json` lacks `last_run_ts` / `per_type` (written by another tool, or a producer/consumer drift) | Re-run `jev-calibrate.sh --now`; schema and the drift check: `docs/jev/calibration-state-schema.md`. |
| The sample-size trigger never fires | Fewer than `JEV_CALIBRATE_TRIGGER_N` calibratable sample rows newer than `samples_watermark_ts`, counted with the calibrator's own selection (`lib_calibrate_rows.sh`) | `jev-calibrate-schedule.sh --run trigger` logs `below-threshold(new=<n><N)` to `calibration-schedule.log`; a truncated or malformed line is skipped, later rows still count. |

## Hosted credit and failover

| Symptom | Cause | Action |
| --- | --- | --- |
| OpenRouter shows `reachable=false usable=false class=no_credit` | The key is valid but the account has no credit (HTTP 402) | Add credit, then re-run the bootstrap: it re-probes every endpoint of the previous record before it decides whether the detection stage changed, so the record is rewritten to `2xx` (and to `no_credit` again if credit runs out). `bash scripts/jev/jev-probe.sh` only checks the endpoint (exit 0 on 2xx); it does not rewrite the record, and `jev-status.sh` makes no probe at all. Until the credit is there, gate calls sent to that endpoint are NOT moved to another one: measured 2026-11-12 (T4, `docs/qa/jev_s3s4_20261112/README.md`), a gate pinned to `jev-openrouter` logged `fallback: endpoint_error` and allowed the call (fail-open) without trying `jev-typesafe`. Point the session at a working endpoint (`CMA_JEV_ENDPOINT_ID`, `JEV_BASE_URL`) until then. |
| Decisions keep going to a hosted endpoint although a local model fits | The local gateway entry is absent from the endpoint cache | `bash scripts/jev/jev-place.sh status`. Since round 6 (2026-11-13) the `llmctl-local` entry (priority 10) is DERIVED from the lease registry at every registry write: it is present only while a set holds a lease, carries no `starting`/`stopping` mark, no failed start and no owed stop, and its own unit was read `ok` by an observation newer than its start (`status` shows `health`). Right after a start the entry appears at the observation that follows it. The toolkit's `claude-providers sync-jev` rewrites the cache and may drop that entry (integration point, owned by claude_toolkit). |
| Failover order looks wrong | The cache order (priority, lower first: TypeSafe 5, OpenRouter 8, local 10, LAN 20) is written by the claude_toolkit and read by its gate and MCP server. Since the 2026-12-01 hotfix (toolkit working tree, review pending) the gate classifies each hop (`out_of_credits`, `rate_limited`, `auth_rejected`, `server_error`, `timeout`, `unreachable`, `tls_untrusted`, `endpoint_error`), cascades to the next hop and cools down an endpoint after 402/429/401/403; an older toolkit pin does not, and the T4 run (2026-11-12) showed a pinned session that did not move on | Inspect `~/.local/share/claude-multi-account/providers/jev-endpoints.json`, `endpoint-health.json` in the state directory (ids, reasons, epoch seconds; never key material) and the gate rows (`jev-status.sh` "Endpoint health" counts each attempt; a cooled-down endpoint shows `COOLDOWN(<reason>, <n>s left)` in the banner). This repository writes the local entry only. No live failover run is claimed (GATE-LOGIC tests only, UNCONFIRMED live). |

## Placement

| Symptom | Cause | Action |
| --- | --- | --- |
| `jev-place.sh acquire` exits 5, verdict `undetermined` | `llmctl capacity --json` answered outside the contract (wrong schema, a required field of the §11.4.291(C) table absent or of the wrong type, `measurement.critical_inputs_unreadable` non-empty, timeout, unmeasured RLIMIT_NPROC headroom; round 7 checks every row of the table and the reason names the field) | The reason is in `placement.json` and on stderr. Undetermined never starts a model. |
| Exits 5, `does_not_fit` | Not enough RAM/CPU with the host reserve kept, pressure high, or the unit is degraded | Wait or free resources; the route is `cloud` with a hosted key, else `none`. |
| Exits 4, `lease_lock_timeout` | Another session holds the placement lock | Retry; no lease was taken. |
| `release` exits 6, `stop_failed` | The last release's `llmctl stop` failed or ran past `JEV_LLMCTL_START_TIMEOUT` | The model may still run, so the lease set is kept (`constitution_started`, `stop_failed {at, rc}`) and the cache entry stays. The next `release` retries the stop once the stop mark is cleared (the stopper process has exited, or the mark is older than `MARK_TTL` = the start/stop timeout + 2 s + `JEV_RECORD_RETRIES` × `JEV_LOCK_TIMEOUT` + 30 s, round 7; before round 7 it was the stop timeout + 30 s, which could clear the mark of a live stopper still waiting for its record lock); an `acquire` meanwhile joins the running model. |
| `acquire` logs `disposing <p>: no lease left, constitution-started, ...` | Every holder of a model this producer started was reaped, and the next acquire found its own unit `degraded` (llmctl reports a unit status of only `ok` or `degraded`) or gone (no own unit in the capacity answer). A lease-less set whose unit is `ok` is joined again, never stopped | The acquire stops that model (bounded `llmctl stop`), drops the set and its cache entry, and does not restart the profile in the same call; the next acquire evaluates it afresh. If the stop fails the set is kept as `stop_owed` + `stop_failed`, is never joined, and every later acquire and release retries the stop. A set that still has a live lease is never stopped this way, and a reap alone never stops a model. |
| `placement.json` shows `event: start_failed` with `verdict: fits` | Capacity said the profile fits, but `llmctl start` failed | The verdict is what was measured; the event is what happened. See the next row for the measured cause. |
| Exits 5 with `llmctl start <p> failed rc=1 ... still starting after 20s ... never answered .../health` | The unit was started but its start gate or model load did not finish in llmctl's own wait (measured 2026-11-12 on the reference host at load average about 30 on 16 CPUs: the unit sat in `Starting` for about 83 s with a 9 MB memory peak, so the model never loaded) | `jev-place.sh` sends one bounded `llmctl stop <p>` for a profile it asked to start, so no unit is left running without a lease, and routes to `cloud`/`none`. The unit then shows `failed`; that record is left for the operator. Retry when the host is quieter. |
| `llmctl` warns that the unit file `changed on disk` and asks for `daemon-reload` | The unit file was rewritten outside this run (seen 2026-11-12) | The constitution never runs `daemon-reload`; the operator decides. |
| A decide unit was already running before `acquire` | Someone else started it | It is joined with `constitution_started=false`: it is never started again and the last release never stops it. llmctl 3.4.1 reports a unit status of only `ok` or `degraded`; a degraded unit is neither joined nor started again. "Starting" is the producer's own mark: while any set carries a `starting` or `stopping` mark a new acquire is refused (`refused_starting` / `refused_stopping`, reason code `endpoint_starting` / `endpoint_stopping`) and no second start is made. |
| `acquire` logs `endpoint_gone: the unit of <p> is gone ...` and exits 5 | A held set's own unit disappeared (crashed, or stopped outside the producer) | Every lease of that set is released (the holders are named), the route moves to the fallback, and the producer does not restart the profile in the same call (no restart loop, §11.4.291(J)(6)); a constitution-started set is disposed with one bounded `llmctl stop`. The next acquire evaluates the profile afresh. A session whose lease was released gets exit 3 from `heartbeat` and must `acquire` again. |
| Verdict `undetermined`, reason_code `stale_answer` | The lease registry changed (another session started, stopped, joined or released) between this acquire's capacity read and its plan, or between the plan and the start mark, `STALE_MAX` (3) times in a row | Round 7 freshness rule: a start is decided only on a capacity answer read after the last registry change (token = generation + sha256 of `leases.json`). A stale answer is read again; after 3 stale reads the acquire starts nothing and routes to the fallback. Retry later; it is a sign of heavy contention, not a fault. |
| `acquire` logs `candidate <p>: not started: the lease of <holder> on <q>, taken by this acquire, is gone` | With `JEV_PLACE_MAX` > 1, the lease this acquire took on its first start was released (or the set dropped) before the next start | Round 7: a further start needs the lease this acquire took; nothing more is started. Expected when a `release` runs concurrently. |
| `reap` logs `cleared the starting mark of <p> ...` and the set is not routed yet | The starter died (or its mark is older than `MARK_TTL`, counted from the mark's own `at`, stamped when the mark was written: round 8); round 7 sets the set's health to `pending` at the current observation counter (a floor) | The set is judged by the next observation that begins after the clear; an older capacity answer can never mark it gone. Run `status` or the next `acquire`. |
| `acquire` / `release` logs `stop of <p> (<kind>) not run at its turn: <reason>` | Between planning the stop and its own turn the set changed: another session joined it, another process marked or started it, a disposal candidate was observed `ok` again, or it is gone | Round 9: each set is marked and judged again immediately before its own `llmctl stop`. Nothing to do; `release` exits 0 for it. The set is judged again by the next acquire or release. |
| `llmctl stop <p> rc=0 ..., but the set holds N lease(s) or another stopper's mark: the set is KEPT` | A lease or another stopper's mark appeared on the set while its stop ran (an older constitution pin writing the shared registry, or a crafted state) | Round 9 (R8-2): the set is never deleted with a lease; `stopped_while_held` is recorded and the set is not routed until an observation newer than the stop. If the unit is gone, that observation releases every lease as `endpoint_gone`; the sessions get exit 3 from `heartbeat` and acquire again. |
| Exit 2: `the monotonic clock could not be read (JEV_MONO_FILE ...)` | A test run (`JEV_TEST=1`) set `JEV_MONO_FILE` to an unreadable file or a non-number | A config error of the test seam; never seen outside `JEV_TEST=1`. Without `/proc` the producer judges ages on wall time and says so in its header. |
| `acquire` logs `the result of llmctl start <p> (rc N) found the set held by M other lease(s) ...: only this acquire's own lease is dropped` | Another session joined the set while this acquire's start ran (its starting mark was cleared as older than `MARK_TTL`, for example after SIGSTOP or a host suspend), or another process marks the set | Round 10 (R9-1): the set is kept for its holders, `start_kept {rc, leases, claim}` is recorded and health is `pending`; nothing is stopped under the other holders and the set stays constitution-started, so their last release stops the model. The acquire exits 5 (rc 0: not placed for this holder; other rc: `start_failed`). Show it: `jq '.sets["<p>"].start_kept' "$JEV_STATE_DIR/leases.json"`. |
| `heartbeat` exits 3 | The holder holds no lease (released, reaped, released because its endpoint is gone, or never taken) | A lease is never assumed: route locally only after a new `acquire`. |
| `acquire` exits 2: `lease TTL ... is not greater than the re-evaluation cadence` | `--ttl` (or `JEV_LEASE_TTL`) is not greater than `JEV_REEVAL_CADENCE` (default 300 s) + `JEV_LLMCTL_TIMEOUT` (default 20 s) | A config error (§11.4.291(J)(1)): raise the TTL or lower the cadence. |
| `acquire` exits 5 with event `gateway_refused` | The gateway URL (from `LLMCTL_GATEWAY_URL`, the llmctl registry, or the default) is not `https://` or is malformed | Only `https://` is registered: the key `LLMCTL_API_KEY` never goes over plain HTTP. When no gateway is listed, or `llmctl decide status` fails, the default `https://127.0.0.1:8095` is applied and logged. |
| Log `placement record NOT written: the lease lock could not be taken ...` | Every one of `JEV_RECORD_RETRIES` (default 3) lock waits for the placement record expired | The record is never written without the lock; the next run writes a fresh one. |
| Log `lease held, start recorded late: ...`, exit 0 | `llmctl start` succeeded but its record step could not take the lock | The lease is in the registry since the start mark; no further candidate is started by that acquire; the set is routed at the next observation once the starter process is gone. |
| Verdict `undetermined`, reason `nproc_unlimited: RLIMIT_NPROC is unlimited ...` | `ulimit -u` is unlimited (llmctl reports `rlimit_soft` null) | Measured, not missing; whether an unlimited limit admits a start is an operator decision (§11.4.291(C), §11.4.66), so no start until then. `nproc_not_measured` means the headroom could not be read. |
| Verdict `undetermined`, reason `candidate list undetermined: llmctl decide capacity exit <n>` | The candidate list could not be read | Never read as "no candidate"; no local start. |
| `llmctl-onnx@decide-nli` is `failed` | Its start gate (`svc_hook.sh gate`) refused with exit 75 under memory pressure four times and hit the start limit (measured 2026-11-12 on the reference host) | This is an operator-enabled unit; the constitution does not restart it. `systemctl --user reset-failed llmctl-onnx@decide-nli` and start it by hand when pressure is low, if you want it. |
| `acquire` logs `start intent of <p> (pid N): its starter is gone, its start process (M) may still run or was not seen gone before this observation; the intent is kept`, and `<p>` is neither started nor joined | An acquire that started `<p>` died (SIGKILL, OOM) and its start process M (`scripts/jev/jev-start-gate.sh`, which runs the bounded `llmctl start`) or a process of its process group still runs, or it ended after this acquire's observation began (round 14, 2026-11-17) | Intended: the start may still bring the unit up, so the intent is kept until an observation taken after M and its group are gone; then the unit is recorded constitution-started (with an owed stop if no set is left) or the intent is removed. Wait for the start to end (bounded by `JEV_LLMCTL_START_TIMEOUT` + 2 s) and run `status` or `acquire` again. `jq '.start_intents' "$JEV_STATE_DIR/leases.json"` shows the intent and its `child` (pid, start time). |
| `acquire` logs `candidate <p>: no gated start process (...)` or `the start gate ... is missing` | The start process could not be set up: no `/proc/self/fd`, `mkfifo` failed, or `scripts/jev/jev-start-gate.sh` is not next to `jev-place.sh` | Fail-closed: nothing is marked and nothing is started; the route is the fallback. Restore the file, or run on a host with `/proc`. |
| `acquire` logs `the start process of <p> (pid N) exited R before it ran llmctl ...: recorded as a refused start (rc 75)` | The start process could not write its `<out>.went` file (for example a full disk) after `go`, so it exited without running llmctl | Nothing was started and no stop is owed. Note the same rc 75 ambiguity as a refused start: if an operator started the unit meanwhile, the set this producer marked stays constitution-started (review R13-F5). |

## Status

| Symptom | Cause | Action |
| --- | --- | --- |
| `--json` prints `null` for a section and names a file on stderr | The file exists but is not valid JSON | Fix or remove it; re-run bootstrap to regenerate. |
| "requires jq or python3" (rc 2) | Neither tool is on PATH | Install one. |
| `mode_reason` is `base-url-unresolved`, `hosted-or-non-loopback-base-url(<source>)`, `detection-record-stale-or-undated`, `no-qualifying-local-llmctl-endpoint(...)`, `validation-skipped`, `invalid-profile-name` or `...;override-ignored(JEV_TEST!=1)` | respectively: no base URL anywhere (set a loopback `JEV_BASE_URL`); a hosted base in `<source>` = process env, env file, MCP entry or cache `endpoints[0]`; the record is older than `JEV_DETECTION_MAX_AGE` or has no numeric `generated_at` (re-run detection); no `local-llmctl` endpoint with id `llmctl-<profile>` and a loopback url; `--no-validate` was used; a dash-leading profile name; a test override set without `JEV_TEST=1` | Fix the named condition and re-run `bootstrap.sh --enforce` or `register.sh`. |
| Env file says `JEV_MODE=enforce` but `jev-status` says `Mode: shadow` | The effective mode is re-derived by `jev_effective_mode` (promoted type, local llmctl endpoint, loopback base URL, fresh `require-validated` PASS); one no longer holds. `mode_reason` in `--json` names it | Fix the named condition, then run `bootstrap.sh --enforce` (or `register.sh`) again; the next run rewrites the env file and MCP `env.JEV_MODE` accordingly. |

## Why was the decision layer not active?

Measured on the live host on 2026-12-01. Full detail and the operator decisions: `submodules/claude_toolkit/docs/jev/Jev_User_Guide.md` section 12; tracker: [MASTER_TODO](MASTER_TODO.md); items: [WORKABLE_ITEMS_2026_12_01](WORKABLE_ITEMS_2026_12_01.md).

| Symptom | Cause | Action |
| --- | --- | --- |
| Nearly every gate row is `endpoint_error` (171,750 of 173,368) | RC1: OpenRouter credits exhausted (HTTP 402, total usage 20.20 of 20 USD) hidden behind a generic error | Top up the OpenRouter account or rely on TypeSafe. The toolkit gate now classifies 402 as `out_of_credits` and cools the endpoint down (5m, 15m, 1h, 6h) with automatic recovery (J-02; toolkit working tree, review pending, GATE-LOGIC evidence) |
| The dead endpoint was always chosen first | RC2: static ranking put TypeSafe last (40) and OpenRouter at 30; no liveness failover | Ranking is now TypeSafe 5 > OpenRouter 8 > local 10 > LAN 20 (J-01) and the gate cascades by rank (J-02); both are toolkit working-tree code awaiting review, so an older toolkit pin behaves as before |
| Calibration never produced a threshold (203041 of 203041 rows skipped) | RC3: gate rows carry no `state_text` or criteria; no timer | The gate now writes a separate sampled (1 in `JEV_CALIBRATION_SAMPLE_N`, default 10), 0600 calibration-sample log (`calibration-samples.jsonl`; `state_text` is a structural skeleton, never a copy of the tool input; J-03). `jev-calibrate-schedule.sh` can install three systemd user timers (daily, weekly full, 15-minute sample-size trigger; J-04). The timers are NOT installed on this host: `systemctl --user list-timers` shows none, and `--apply` waits for review. Dry-run first: `bash scripts/jev/jev-calibrate-schedule.sh` |
| No sign that the layer was idle or out of credit | RC4: no periodic status or credits report | `jev-banner.sh` (session banner, `--periodic` one-line update on change or every `JEV_STATUS_INTERVAL_MIN` minutes, default 30) and `jev-report.sh` (daily markdown report) exist (J-05). Hook wiring (`scripts/jev/hooks/settings-hooks.json.tmpl`) and the report timer (`scripts/jev/hooks/install_report_timer.sh`, dry-run by default) are templates only and are not installed; a SessionStart run inside a live session is UNCONFIRMED |
| A local `decide-nli` ran on port 8096 yet the layer reported no local model; `llmctl plan` showed decide instances 0 | RC5: running `decide-*` profiles are not detected | Detection of a running `decide-*` profile and placement that includes it (J-06) are implemented and tested; why `plan` reports instances 0 (a per-profile tier gate, host-tier cause) is UNCONFIRMED |

Operator decisions of 2026-12-01 (2026-12-02: hosted endpoints receive only an allowlist skeleton of the tool input, never the raw input, per the toolkit gate code `jev-gate.sh` F-C; the toolkit User Guide still says no redaction is applied, so that wording lags): hosted stays shadow at the gate; a 402 puts the endpoint on cooldown with auto-recovery; cascade by rank; status cadence as above; calibration on a daily timer, a weekly full run, a sample-size trigger and manually, labelled by the main LLM alias at the lightest capable tier.

## "Warning: lumen exited with status 1" — two unrelated tools are both named `lumen`

**Symptom.** The Pi session intermittently prints `Warning: lumen exited with status 1` (usually right after an agent turn that left uncommitted changes).

**Root cause (measured 2026-12-03, not inferred).** The message is emitted by the third-party Pi extension `lumen-pi-extension` v0.3.0 (`~/.pi/agent/npm/node_modules/lumen-pi-extension/index.ts:83`):

```ts
if (result.status !== 0) { ctx.ui.notify(`lumen exited with status ${result.status}`, "warning") }
```

That extension spawns `lumen diff …` and expects the **diff-review TUI** from `github.com/jnsahaj/lumen`. In this environment `lumen` on `PATH` is a **different program with the same name** — ory/lumen, the semantic code index (`~/go/bin/lumen`, `Local semantic code search for AI agents`), which the constitution installs for semantic search. It has no `diff` subcommand:

```
$ lumen diff
Error: unknown command "diff" for "lumen"
```

So every auto-review attempt exits 1 and the extension reports it as a warning. **The semantic index (ory/lumen) is healthy and unaffected** — the warning never comes from it.

**Fix applied.** `npm:lumen-pi-extension` was removed from the Pi extension list (`~/.pi/agent/settings.json`; backup at `/mnt/DATA7TB/helix-work/evidence/pi-agent-settings.*.json`). The extension cannot succeed here because its required binary is not installed and its name collides with ours.

**If the diff-review TUI is wanted later**, install `jnsahaj/lumen` under a non-colliding name and point the extension at it explicitly:

```
export LUMEN_BIN="/path/to/jnsahaj-lumen"   # never the ory/lumen binary
```

then re-add `"npm:lumen-pi-extension"` to the extension list. Setting `LUMEN_AUTO_REVIEW=1` is what makes it fire after every turn; leaving it unset keeps it to the manual `/lumen-diff` command.

**Prevention rule.** Any project that installs ory/lumen MUST NOT assume the bare name `lumen` means the semantic indexer in third-party tooling; prefer an explicit `LUMEN_BIN` / absolute path in integrations, and treat a name collision as a configuration defect, not a product failure (§11.4.201: assert the real condition, never a proxy).

## "lumen exited with status 1" — the SECOND producer (Claude Code plugin), and the real mechanism

The earlier section above documents producer #1 (the **Pi** extension `lumen-pi-extension`, which demanded
`lumen diff` from jnsahaj/lumen). The message the operator sees from **Claude Code** has a different producer
and a different cause. Both are recorded because they look identical to a user and only one of them was fixed
by disabling the Pi extension.

**Producer #2 (Claude Code).** `~/.claude-shared/plugins/cache/claude-plugins-official/lumen/0.0.42`
(`ory/lumen` v0.0.42, enabled by `"lumen@claude-plugins-official": true`) declares:
- an MCP server named `lumen` → `${CLAUDE_PLUGIN_ROOT}/scripts/run stdio`
- hooks `SessionStart` and `PreToolUse(Grep|Bash)` → `${CLAUDE_PLUGIN_ROOT}/scripts/run hook …`

Claude's runtime renders failures as `The <command> command exited with status <n>` (template found in the
runtime binary: `` `The ${o} command couldn't be run or didn't finish` : `The ${o} command exited with status ${n.exitCode}` ``),
so a failing `lumen` server/hook surfaces as "lumen exited with status 1".

**Measured behaviour (2026-12-03, this host):**
| probe | result |
| --- | --- |
| `scripts/run hook session-start …` in an INDEXED project | exit 0, "Lumen index ready: 31818 files, 547930 chunks" |
| same hook in an UNINDEXED temp project | exit 0, "No index yet — indexing in background" |
| `scripts/run hook pre-tool-use …` (Bash, Bash-empty, Grep payloads) | exit 0 for all three |
| `scripts/run stdio` with `initialize` and stdin held open (indexed AND unindexed) | exit 0, 248 bytes of reply |
| `scripts/run stdio` when stdin reaches **EOF** right after `initialize` | **exit 1**, stderr `Error: server is closing: EOF` |

**Root cause.** The MCP server exits **1** when its stdin reaches EOF instead of treating an EOF-closed
session as a clean shutdown. Claude Code closes the server's stdin on session end/restart/compaction, so the
warning appears intermittently — exactly the "from time to time" the operator reported. The hooks are fine;
the index is fine; nothing is broken about the semantic search itself.

**What this means.** It is benign-but-noisy behaviour in the upstream plugin, not a fault in this repository,
in ory/lumen's CLI, or in the index. The fix belongs upstream (the stdio server should exit 0 on EOF and
reserve non-zero for real errors) — tracked as a follow-up item, with the reproduction above as its evidence.

**Silencing options (operator choice, one line each):**
- Keep the capability and accept the benign warning: leave `"lumen@claude-plugins-official": true`.
- Silence it and lose the plugin's MCP server: set that flag to `false` in `~/.claude-shared/settings.json`
  and `~/.claude/settings.json`. The ory/lumen **CLI** (`lumen index` / `lumen search`) keeps working, and
  D13 semantic search remains available through it.

**Do not** chase this as a repo defect: there is no repo code that runs a command named `lumen`, and grepping
the tracked tree for this message yields only this document.
