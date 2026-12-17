# Jev Decision Layer — User Manual

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-10-23 |
| Last modified | 2026-12-15T22:40:45Z |
| Status | active |
| Status summary | Task-oriented operating manual: set up, run, read status, calibrate, switch endpoints, turn it off. |
| Authority | Constitution §11.4.279–§11.4.286. The canonical anchor texts and the scripts govern where this document and they disagree. |
| Scope | Universal (§11.4.17). |
| Issues | none |
| Issues summary | — |
| Fixed | enforce-section measured-facts wording (no decide-* profile "ever been run" claim); see CHANGELOG |
| Fixed summary | — |
| Continuation | none |

Related: [governance guide](governance-guide.md) · [bootstrap reference](bootstrap-reference.md) · [diagrams](diagrams.md)

## Table of contents

- [1. What you get](#1-what-you-get)
- [2. Prerequisites](#2-prerequisites)
- [3. First setup](#3-first-setup)
- [4. Choosing and adding endpoints](#4-choosing-and-adding-endpoints)
- [5. Reading status](#5-reading-status)
- [6. Shadow mode and enforce mode](#6-shadow-mode-and-enforce-mode)
- [7. Calibrating](#7-calibrating)
- [8. Routing and voting across several endpoints](#8-routing-and-voting-across-several-endpoints)
- [9. Using it from an agent](#9-using-it-from-an-agent)
- [10. Turning it off, and removing it](#10-turning-it-off-and-removing-it)
- [11. Where things live](#11-where-things-live)

## 1. What you get

A decision stage that answers typed questions (allow/ask/deny choice, yes/no probability) before a generative model is used. It is wired into each agent as a PreToolUse hook and an MCP server. It starts in shadow mode: it logs what it would have decided and blocks nothing. Architecture: [diagrams](diagrams.md#architecture).

## 2. Prerequisites

| Need | Why | Check |
| --- | --- | --- |
| `jq` | the wizard and status script parse JSON | `command -v jq` |
| `git` | managed-clone fallback | `command -v git` |
| claude_toolkit checkout that contains `scripts/jev-setup.sh` | per-agent wiring, gate, MCP server | `ls <checkout>/scripts/jev-setup.sh` |
| llmctl checkout (for local models) | local decide gateway and profiles | `llmctl decide status --json` |
| A key variable for a hosted endpoint, only if you use one | `OPENROUTER_API_KEY` or `TYPESAFE_API_KEY` in your keys file | the NAME must be set; never paste the value anywhere |

UNKNOWN: which claude_toolkit commit your `helix-deps.yaml` pins ships the Jev scripts. At pin `1f6dad3` it does not (see the [governance guide](governance-guide.md#honest-limitations-read-before-relying-on-the-layer)).

## 3. First setup

```bash
# 1. See what the wizard would do. No network, no edits without consent.
bash scripts/jev/bootstrap.sh --non-interactive
#    (add --allow-clone to let it clone/fetch llmctl and claude_toolkit when submodules are absent)

# 2. Read the result.
bash scripts/jev/jev-status.sh

# 3. Apply agent wiring once you have read the audit lines (backups are made).
bash scripts/jev/bootstrap.sh --non-interactive --yes --agent claude
```

On a terminal, omit `--non-interactive` and answer the prompts. Both installers and agent-home edits default to "no". If you cannot run it now: `bash scripts/jev/bootstrap.sh --defer`; the pending state shows in `jev-status.sh`.

## 4. Choosing and adding endpoints

The toolkit ranks endpoints TypeSafe (priority 5), OpenRouter (8), local gateway (10), LAN pins (20); cloud first, local as fallback (changed 2026-12-01, J-01; claude_toolkit change awaiting review, so older toolkit pins still rank the other way). With the hotfix the toolkit gate and MCP server cascade down this order when an endpoint fails (402 `out_of_credits`, 429, 401/403, 5xx, timeout, unreachable, no valid answer) and put an endpoint on a cooldown that recovers by itself: 402 5m/15m/1h/6h, 401/403 1h/6h, 429 1m/2m/5m/15m (`endpoint-health.json` in the state directory); `JEV_CASCADE=off` keeps the primary only. Evidence so far is GATE-LOGIC, no live failover run. Run `claude-providers sync-jev` to refresh the ranking after changing keys or models; `CMA_JEV_PREFER=<ids>` forces an order.

### Local llmctl gateway (loopback)

```bash
llmctl decide capacity           # which profiles fit this host
llmctl models download decide-tiny   # network, sha256-verified (about 0.5 GiB)
llmctl start decide-tiny             # or: llmctl decide scale decide-tiny 1
llmctl decide serve                  # HTTPS gateway, default port 8095
llmctl decide serve --status
claude-providers sync-jev
```

- The gateway needs its bearer key and a local CA; the key's variable NAME is `LLMCTL_API_KEY`. `llmctl decide key show --yes-print` prints it deliberately — do not run that in scripts or logs.
- Native profiles (`decide-kev-*`, `decide-laya`, `decide-julia`, `decide-lev`) are served only when the gateway runs with `LLMCTL_DECIDE_NATIVE=1`.
- A CPU-only engine can take longer than the gate's 2-second curl timeout (`JEV_GATE_TIMEOUT`). Raise it, or accept that slow calls fall back (fail-open).
- Verdict and Strands profiles: UNKNOWN, not present in llmctl `f42bad6`.

### Hosted

Set the key in your keys file under `OPENROUTER_API_KEY` or `TYPESAFE_API_KEY`, then `claude-providers sync-jev`. Detection needs only the variable to be non-empty; no network call is made unless `CMA_JEV_LIVE=1`. Remember that the gate sends the tool name and input (up to 12,000 characters) to the endpoint.

### LAN

Add an entry to the `lan` list of the toolkit's `providers/jev.json` (or point `CMA_JEV_PINS_FILE` at your copy). The entry format is not documented in this repository: UNKNOWN beyond the `hosted` entries' shape.

## 5. Reading status

```bash
bash scripts/jev/jev-status.sh          # human sections
bash scripts/jev/jev-status.sh --json   # {version, detection, thresholds, bootstrap:{stamp,pending}, mode (effective), mode_stored, mode_reason, test_override, mcp_mode_mismatch, health, calibration_age_s, consent, wiring, placement, leases}
bash scripts/jev/jev-status.sh --no-validate   # or JEV_STATUS_NO_VALIDATE=1: do NOT run llmctl require-validated; a stored enforce then reports mode unknown (reason validation-skipped)
```

Sections: Mode, Endpoints (as last recorded, not live), Tools (provenance), Thresholds, Evidence log (decision count, kill-switch uses), Endpoint health (per endpoint from the gate's `decisions.jsonl` rows: total, ok = answered with no fallback, last success and last seen in epoch seconds, counts by result; a row with `attempts[]` counts each attempt), Calibration age, Consent (default-on record), Wiring (a PreToolUse hook whose command runs `jev-gate.sh`, decided structurally, see [troubleshooting](troubleshooting.md), in a settings file the toolkit writes: `$CLAUDE_CONFIG_DIR`, `~/.claude-shared`, `~/.claude`, `~/.claude-*`; each file is named), Placement (local profile, verdict, route, lease sets), Bootstrap (stamp, pending and why). Endpoint health reads only rows that name their endpoint; rows without one are counted under `unknown`.

### Banner, periodic line and daily report (J-05, 2026-12-01)

```bash
bash scripts/jev/jev-banner.sh              # session-start banner (<= 10 lines): active endpoint, mode, per-endpoint state incl. COOLDOWN(<reason>, <n>s left), credits, calibration, local model
bash scripts/jev/jev-banner.sh --hook-json  # the same as SessionStart additionalContext JSON
bash scripts/jev/jev-banner.sh --periodic   # ONE line, only when JEV_STATUS_INTERVAL_MIN minutes (default 30) passed or something changed; silent otherwise; reads the credits cache, no network
bash scripts/jev/jev-report.sh [--date YYYY-MM-DD] [--no-live-credits] [--no-project]   # daily markdown report, mode 0600
bash scripts/jev/jev-status.sh --live-credits   # also fetches credits (10-minute cache)
```

Credits: OpenRouter is exact (total, used, remaining, `OUT OF CREDITS`); TypeSafe has no balance API, so it shows `balance UNKNOWN (no API)` plus the tokens logged. The report goes to `${JEV_REPORT_DIR:-~/.local/state/jev/reports}/jev-report-<date>.md` and, inside a governed project whose `docs/qa/` already exists, a copy to `docs/qa/jev-report-<date>.md`. Hook wiring (`scripts/jev/hooks/settings-hooks.json.tmpl`) and the daily report timer (`bash scripts/jev/hooks/install_report_timer.sh`, dry-run; `--apply` installs a systemd user timer) are NOT installed by anything automatically. A real SessionStart run inside a live session is UNCONFIRMED.

### Default-on wiring (2026-11-12)

With a non-placeholder key in the keys file, every constitution pull runs `bootstrap.sh --non-interactive --default-on`, which wires the hook and MCP server at user level, logs `DEFAULT-ON: ...` with the undo command, and writes `~/.local/state/jev/consent.json`. Opt out: `touch ~/.config/jev/wiring.disabled` or `JEV_WIRING=off`. Undo: claude_toolkit `jev-setup --uninstall`. The bootstrap exits 5 when it detects endpoints but cannot serve (see the bootstrap reference).

### Local placement (§11.4.291)

```bash
bash scripts/jev/jev-place.sh verdict            # read-only verdict per systemone-native decide profile
bash scripts/jev/jev-place.sh acquire <session-id> --pid <session-pid>   # start the best fitting profile, or join the running one
bash scripts/jev/jev-place.sh heartbeat <session-id>   # exit 3 = this holder has no lease (acquire again); never assumed
bash scripts/jev/jev-place.sh release <session-id>   # the LAST release stops every model the constitution started; exit 6 = stop failed, set kept, retried by the next release
bash scripts/jev/jev-place.sh status
```

It never runs `llmctl enable`, `disable`, `switch` or `auto`. A model you started yourself is never stopped by it. Each `llmctl start` runs in a start process, `scripts/jev/jev-start-gate.sh`, which only `jev-place.sh` runs: it waits until the start is recorded in the lease registry, then runs the bounded `llmctl start`, and it exits without starting anything if `jev-place.sh` dies first (see the governance guide, start-intent rules). A lease TTL (`--ttl`, default `JEV_LEASE_TTL`) must exceed `JEV_REEVAL_CADENCE` (default 300 s) plus `JEV_LLMCTL_TIMEOUT` (default 20 s), else `acquire` exits 2. The `llmctl-local` cache entry is derived from the lease registry and only an `https://` gateway is registered. No session calls these commands automatically today, and the re-evaluation cadence, drain and hold window are not built (see the governance guide). For savings estimates use the toolkit's `jev-stats.sh [--days N] [--json]`; those numbers are ESTIMATES.

## 6. Shadow mode and enforce mode

- Shadow (`JEV_MODE=shadow`, default): the gate asks the endpoint, logs, and passes everything through.
- Hosted answers are shadow-only: under `JEV_MODE=enforce` a decision answered by a HOSTED endpoint (anything not loopback/RFC1918/link-local/`.local`/`.lan`) never blocks or forces ask; it passes and is logged shadow, except that the local pattern floor may still force ask. Hosted endpoints receive only an allowlist skeleton of the tool input (shapes, never values), local endpoints the raw head+tail-truncated input (toolkit `jev-gate.sh`, read from code 2026-12-02; the toolkit User Guide wording "no redaction" lags; live evidence UNCONFIRMED).
- Enforce (`JEV_MODE=enforce`): the gate emits allow/ask/deny. The bootstrap and `register.sh` write `enforce` only when a PROMOTED type, a FRESH detection record with a local llmctl endpoint (id `llmctl-<profile>`, loopback url), a base URL that resolves and is loopback in every place it is stored, and a fresh `require-validated` PASS all hold (re-checked on every run, so a stored `enforce` is downgraded when they stop holding); `jev-status` runs the REAL `llmctl require-validated` (up to 60 s per profile) unless `--no-validate`; UNCONFIRMED lead (operator-relayed results, no committed evidence artifact in this repository; same status as in `governance-guide.md`): on one host on 2026-10-28 `decide-nli`, `decide-laya` and `decide-kev-08b` were reported `pass`, `decide-julia` `fail` and `decide-tiny` `undetermined`; even if confirmed that validates those profiles on that host only (the producing llmctl release is UNCONFIRMED), it is not a promoted question type, so enforcement is still not claimed live; setting the variable by hand skips that check and the gate then uses its own thresholds (`JEV_GATE_THRESHOLD` 0.8 deny, `JEV_RISKY_THRESHOLD` 0.7 ask, or the toolkit's `decisions.lock.json`).
- Kill-switch: `JEV_GATE=off` passes every call through and records the use in `gate-off.log`.
- Fail-closed: `JEV_GATE_FAIL=closed` denies when the endpoint is unreachable. Default is fail-open.

## 7. Calibrating

```bash
# Add your main LLM alias once (read in this order: --alias, MAIN_LLM_ALIAS in the environment, MAIN_LLM_ALIAS in this env file,
# ~/.config/jev/main_llm_alias, then the default "claude"; the alias and its source are recorded in jev-thresholds.json):
echo 'MAIN_LLM_ALIAS=<alias>' >> ~/.config/jev/env
bash scripts/jev/jev-calibrate.sh --dry-run      # report only, writes nothing
bash scripts/jev/jev-calibrate.sh --now --alias <alias>
```

Scheduled calibration (J-04): `bash scripts/jev/jev-calibrate-schedule.sh` is a DRY-RUN that prints three systemd user timers: daily (`jev-calibrate.timer`), weekly full (`jev-calibrate-weekly.timer`, sample `JEV_CALIBRATE_WEEKLY_SAMPLE`, default 200) and a 15-minute trigger that runs only when at least `JEV_CALIBRATE_TRIGGER_N` (default 200) new calibratable rows exist. Each run is skipped under host load (cpu PSI, memory PSI, load per CPU). A host-load input the scheduler cannot use (a PSI file or the load average file missing, empty, a directory, or not a number) is said, never silent: one `psi-unreadable` or `loadavg-unreadable` line per input goes to `calibration-schedule.log` and to the run's stdout. An unusable MEMORY PSI makes the scheduler FAIL CLOSED (operator decision 2026-12-16): the run is refused with exit status 2, so the systemd unit shows `failed` (every other skip is exit 0), with `skip ... reason=fail-closed-memory-ceiling` in the log, also on a forced starvation-bound window, because the memory ceiling cannot be checked; an unusable CPU PSI or load average is logged and the run continues without that check. Readable inputs print nothing. Details: `docs/findings/jev_scheduler_unreadable_psi_policy.md`. `--apply` installs and enables them; `--status` shows whether they exist; `--uninstall --apply` removes only ours. If `systemctl --user disable --now` fails for one of our timers during `--uninstall --apply`, the unit files are still removed, the exit status is unchanged and a `warning: could not disable <unit>` line on stderr names the command that finishes the job. NOT applied on this host (no jev timers listed by `systemctl --user list-timers`, 2026-12-02): applying waits for review. Manual `jev-calibrate.sh --now` is independent. The gate feeds `calibration-samples.jsonl` (1 in `JEV_CALIBRATION_SAMPLE_N`, default 10, structural skeleton, 0600, rows older than 7 days pruned).

Output: per question type and per (endpoint, model) (`per_endpoint`), `n`, agreement, recommended threshold, promoted or not, with the reason. Thresholds are written atomically to `~/.config/jev/jev-thresholds.json` (mirrored to the evidence dir, `~/.local/state/jev/evidence` by default); the previous file is kept as `jev-thresholds.<epoch>.json`. Rows that lack question text, criteria and state text are counted as skipped and never labeled blind. Today's gate rows lack them; see the limitation in the governance guide. The labeling command can be replaced with `JEV_CALIBRATE_ALIAS_CMD`.

Labeller behaviour (2026-12-09): the per-label timeout is ADAPTIVE from the latency the previous run measured (`clamp(ceil(p90 x 1.5), 30, 600)` seconds, no history = 600, grown in-run after a timeout; `JEV_CALIBRATE_LABEL_TIMEOUT` fixes it). Calls run in waves of up to `JEV_CALIBRATE_PARALLEL_MAX` (default 4), capped before every wave by memory headroom (available RAM above a 40% reserve of total RAM, divided by an ESTIMATED 600 MB per call, `JEV_CALIBRATE_LABEL_MEM_MB`) and thread headroom. This is an admission check at the start of each wave against an estimate, not a ceiling enforced while calls run: it does not by itself keep the host under 60% of RAM (UNCONFIRMED: the only measurement is one 540 MB whole-run peak). A host already over the reserve gets no call (`HOST OVER ITS CEILING`). Each call is bounded in wall time (timeout + 2 x kill grace), and a wave starts only while the time the run has used plus that bound still ends at or before `JEV_CALIBRATE_RUN_BUDGET_S`, the time measured in nanoseconds (a call can still end a few milliseconds past the budget: the time between that check and the call's own start). Each call runs in its own process group, which is reaped when the call returns and also when the calibrator itself is stopped (INT, TERM), so a labeller descendant left behind cannot keep the call open. A call's reply is capped at 2 MiB, counted in bytes, while it is written: a small python3 reader keeps at most 2 MiB and then stops reading, so a labeller that keeps writing gets SIGPIPE or EPIPE (usually `cmd_failed`, because it exits non-zero; `unparseable` if it exits 0 anyway), and at most 1 MiB of what was kept is parsed (a label after that is `unparseable`). Before the first call of every run that reader is tested by what it does (single-byte writes, each awaited, then a write that crosses the cap); a reader that fails the test is refused with rc 2 before any call. Round 5 used `dd iflag=count_bytes`, which on this host's default `dd` (uutils coreutils 0.10.0) and on GNU coreutils 9.7 behaves differently: GNU dd counts reads, not bytes, on a pipe, so a reply sent as many small writes kept only part of the cap (measured 2026-12-15, round-6 evidence). Results are folded in sample order, so parallelism never changes the outcome. Exit codes: 0 calibrated, 1 nothing to calibrate (no decisions logged, or none calibratable; the status file was written, except under `--dry-run`, which writes nothing), 2 refused (a knob, a timeout bound whose timeout + 2 x grace is not below `JEV_CALIBRATE_RUN_BUDGET_S` (equal is refused too, since 2026-12-15: some time always passes before the first call, so such a call could never start), a missing tool, an unreadable own process group, a reply reader that fails its behaviour test), 3 internal error (any failure the script did not choose, for example an unwritable or missing directory, a failing tool, or a run clock (`date +%s%N`) that does not answer with digits; both copies of `jev-thresholds.json` and the status file are left as they were, because all three are staged and renamed together, the status last; the one exception is a rename that fails after another succeeded, reported as `COMMIT INCOMPLETE`), 75 another run holds the run lock (nothing read or written), 130/143 stopped by INT/TERM (the calls in flight are reaped and nothing is written; a signal that arrives while the commit renames run waits for the last one, so the whole set is written first, and the run says `the commit was completed first`; a signal that arrives AFTER the whole commit, while the old backups are pruned or the report is printed, still ends the run with exit 130/143 and says `stopped by a signal after the commit; the commit was completed first`, so exit 130/143 with that line means the new thresholds and status are all in place, and without that line it means nothing was written; a signal during a commit whose rename FAILS gives exit 3 with the `COMMIT INCOMPLETE` line, never a claim that the commit completed). The scheduler counts rc 0 and 1 as a run that happened and rc 3 as a failed unit.

Residual risks of the labelling calls (round 5, revised in round 6, 2026-12-15; each is stated so nobody relies on more than the code does): (1) a labeller child that calls `setsid` (or `setpgid`) leaves the call's process group, so the group reap does not reach it; it is no longer bounded by the call, and if it keeps the call's output pipe open the calibrator waits at most a short drain window (1 s) and then stops reading, so reply bytes written after that are lost and the call is `unparseable` or `cmd_failed`; (2) when the calibrator is stopped it first marks its scratch directory stopped, so a worker that had not yet started its call starts nothing, then reaps every call whose process-group file exists, waits for its workers for at most 5 s (reaping again every 0.05 s) and only then removes the scratch directory; a worker still running after those 5 s is killed by its own pid, and a call it had started whose group leader had not yet written its group file is then not reaped (it runs to its own timeout); (3) the stop handling ignores INT/TERM while it runs, so a second signal cannot cut it short (bounded as in (2)); (4) the group id is read from a file after the group leader may have exited, so if the kernel reused that id for a new group before the reap, the reap would signal the wrong group (the window is milliseconds; not reproduced); (5) a signal (INT, TERM) that arrives during the commit renames waits until the last rename ends and every rename runs with INT/TERM ignored, so it no longer stops the set part way, and with a second signal during the same commit the run exits with the FIRST one's status (two signals that arrive during one rename are handled in signal-number order, not arrival order); a rename that FAILS between two renames (the directory made read-only in that instant, a SIGKILL of the rename, or a signal sent to the whole process group in the instant between starting a rename and that rename ignoring it) still leaves the files disagreeing and is reported as `COMMIT INCOMPLETE` (rc 3); a SIGKILL of the calibrator itself during the renames cannot be handled at all; (6) the calibrator reads its own process group from `/proc/<pid>/stat` (the fields after the last `) `, so a process name that contains `) ` is handled) or else from `ps`; when neither gives a plain integer above 1 it refuses with rc 2 before any call, because a reap without that guard could signal its own group. The reap never signals a group id that is not an integer above 1 and at most 4194304, nor the calibrator's own group (§11.4.263). The native labeller defaults to `sonnet` (`JEV_CALIBRATE_MODEL=opus` allowed; `haiku` only with `JEV_CALIBRATE_ALLOW_HAIKU=1`; `fable` refused) and runs in an empty scratch directory so no project `CLAUDE.md` is loaded per call. Label errors are split into `timeout`, `cmd_failed`, `unparseable` and `invalid_label` and are never counted as agreement or disagreement. The scheduler forces a low-priority serial run after `JEV_CALIBRATE_MAX_BUSY_SKIPS` (default 16) busy windows, except under memory pressure above `JEV_CALIBRATE_HARD_MEM_PSI` (default 20), which skips the run even when `JEV_CALIBRATE_MAX_MEM_PSI` is set above it. See the troubleshooting calibration table.

## 8. Routing and voting across several endpoints

Copy the toolkit's `scripts/providers/jev-routes.json.template` to a path you own and point `JEV_ROUTES_FILE` at it. Each route key is a `decision_type` you pass to `jev_ask`. Without `min_agreement` a route is ordered failover (first candidate that answers with enough confidence). With it, two candidates must give the same answer, each at least `min_confidence`; otherwise the result is marked `degraded:true`. See the [sequence diagram](diagrams.md#routing-and-consensus-sequence).

## 9. Using it from an agent

- MCP tools: `jev_ask`, `jev_models`, `jev_stats_summary`, `jev_recommend_tier` (advisory). There is no `jev_score` tool.
- The hook needs no action: it runs on tool calls the agent gates.
- Coverage gaps are real: opencode does not gate MCP-tool or subagent calls; pi has no verified hook mechanism.

## 10. Turning it off, and removing it

| Goal | Command |
| --- | --- |
| Pause enforcement for this session | `JEV_GATE=off` (logged) |
| Stay in shadow | `JEV_MODE=shadow` |
| Stop the post-update hook from running the wizard | create `.jev/bootstrap.disabled` (logged), or set `CONSTITUTION_JEV_HOOK=off` |
| Remove agent wiring | claude_toolkit `scripts/jev-setup.sh --uninstall` (deliberate, logged operator act; restores from the backups) |

## 11. Where things live

`~/.local/state/jev/` (decisions, stamp, pending, gate-off log) · `~/.config/jev/` (env, thresholds) · `~/.local/state/jev/evidence/` (detection record, thresholds mirror; `JEV_EVIDENCE_DIR` selects another place; never the current directory) · `~/.local/share/claude-multi-account/providers/jev-endpoints.json` (ranked cache) · `~/.local/share/helix/` (managed clones).
