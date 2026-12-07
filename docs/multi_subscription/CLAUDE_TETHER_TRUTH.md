# Claude multi-subscription capability — pi-claude-tether ground truth

**Revision:** 3
**Last modified:** 2026-12-07T14:29:52Z

**Purpose.** The operative mechanism of the Claude multi-subscription capability: the slash commands, environment variables, on-disk state, and the exact eligibility conditions for an automatic failover. Every claim about the package cites `file:line` inside the published tarball. Nothing here is taken from a third-party guide, from memory, or from the package's prose where that prose disagrees with its own code.

**Evidence base.** `npm pack pi-claude-tether` → `pi-claude-tether-0.13.3.tgz`, sha256 `16c8185d8f31ab8b43b00146e590adb452be57efa462689ef3d3cf9f796d2dc5`, 51 files, unpacked and read in a scratch directory. Package identity from `package.json:2-3` (`pi-claude-tether`, `0.13.3`); Node floor `package.json:65-66` (`>=22`). No install was performed and no host configuration was changed to produce this document.

**How to read the citations.** Paths are relative to the package root (`src/accounts.ts:341` means line 341 of `src/accounts.ts` inside the tarball). Line numbers are of version `0.13.3` and are not stable across releases: re-derive them after an upgrade rather than trusting this table.

---

## 1. The headline correction: there are TWO enablement paths, not one

The capability's enablement is a **boolean with two independent sources**, and the environment variable **overrides** the settings file. Both are first-class and both are documented by the package:

| Path | Set by | Persisted | Source of truth |
| --- | --- | --- | --- |
| Settings file (`failover: true`) | `/claude-accounts failover on` typed **inside Pi** | Yes — survives restarts | `src/accounts.ts:14-16`, `src/accounts.ts:354`, `src/account-command.ts:277-291` |
| Environment variable | `PI_CLAUDE_TETHER_FAILOVER` **exported in a shell before Pi starts** | No — per process | `src/accounts.ts:16`, `src/accounts.ts:336-357` |

The package states the precedence itself: *"Automatic failover between accounts is OFF unless enabled in the settings file (`failover: true`, set with /claude-accounts failover on) or, per process, by PI_CLAUDE_TETHER_FAILOVER. A recognised variable overrides it."* (`src/accounts.ts:14-16`).

The resolver makes the precedence mechanical (`src/accounts.ts:341-357`):

1. `PI_CLAUDE_TETHER_FAILOVER` is trimmed and lower-cased (`:345`).
2. If it is `1`, `true` or `yes` → **on**, `source: "environment"` (`:328`, `:346`).
3. If it is `0`, `false` or `no` → **off**, `source: "environment"` (`:329`, `:347`).
4. Any **other non-empty** value is **ignored** with a startup notice naming the accepted values, and the function falls through to step 5 (`:348-353`).
5. Otherwise the settings file's `failover === true` → **on**, `source: "accounts"` (`:354-355`).
6. Otherwise **off**, `source: "default"` (`:356`).

Consequence worth stating plainly: exporting `PI_CLAUDE_TETHER_FAILOVER` makes the in-Pi toggle **inoperative for that process**. The command reports exactly this and tells the operator what to do: *"unset it and start Pi from a new shell to use /claude-accounts failover"* (`src/account-command.ts:171`).

> A document elsewhere in the package, `docs/ACCOUNT-FAILOVER.md:3`, says *"Opt-in only: automatic failover is OFF unless `PI_CLAUDE_TETHER_FAILOVER=1`"*. **That sentence is stale and contradicts the package's own code and its own `docs/DETAILS.md:63,85`.** It omits the settings-file path entirely and describes failover as environment-gated only. `docs/ACCOUNT-FAILOVER.md` was never updated when the settings-file mechanism landed: it mentions `PI_CLAUDE_TETHER_STATE_DIR` (`:41`) but never mentions `/claude-accounts failover` at all. Treat `src/accounts.ts:341-357` as the contract; treat that one line of `ACCOUNT-FAILOVER.md` as a defect of the package's documentation, not as the rule.

---

## 2. Verified host state at time of writing

Read first-hand on this host, read-only:

| Fact | Observed | Requirement / consequence |
| --- | --- | --- |
| Node | `v26.8.1` | floor is `>=22` (`package.json:65-66`, `README.md:18`) — satisfied |
| Claude Code CLI | `2.1.334` | floor `2.1.263`, `2.1.280` for Opus 5.5 (`README.md:18`) — satisfied |
| Pi | `1.8.0` | author tested `1.5.0` (`README.md:18`); newer is not refused, but a CLI newer than the tested range is logged (`README.md:54`) |
| `pi-claude-tether` installed | **no** — absent from `pi list` | must be installed (`README.md:21`) |
| `~/.pi/agent/pi-claude-tether.json` | **absent** | no account has ever been declared through the UI |
| `~/.local/share/pi-claude-tether/` | **absent** | no per-account Claude profile has ever been created, including `default` |

The last two matter for the procedure in §8: on a host in this state, the declared set is the implicit single entry `default` (`src/accounts.ts:236-244`) and that entry has **no login yet**, because the tether's `default` profile is its own directory (`src/accounts.ts:202`, `docs/DETAILS.md:113`) and is not the operator's regular `~/.claude` login (`README.md:24`).

---

## 3. Slash commands and their real syntax

Four commands are registered (`index.ts:162`, `index.ts:364`, `index.ts:388`, `index.ts:444`). The full argument grammar of the accounts command is a single exported string (`src/account-command.ts:32-33`):

```
Usage: /claude-accounts [list|ls] | add <name> [--email e] [--sso] [--console]
       | login <name>|--all | status [name] | switch <name> [--session|--default]
       | remove <name> [--revoke] [--purge] [--force] | failover [on|off] | doctor
```

| Command | Real syntax | What it actually does | Source |
| --- | --- | --- | --- |
| `/claude-login` | `[name]` — no spaces, no leading `--` | Signs in the account selected for this session; `name` targets a declared account. Rejects whitespace and `--`-prefixed arguments with its usage line. | `index.ts:364-383` (`:374` usage, `:378-380` selection) |
| `/claude-accounts` | no argument = `list` | Lists accounts with auth state, config directory, exhaustion and last ledger observation | `src/account-command.ts:100-160`, `:193-196` |
| `/claude-accounts list` \| `ls` | — | Same as no argument | `src/account-command.ts:193-196`, `:200-201` |
| `/claude-accounts add` | `add <name> [--email <e>] [--sso] [--console]` | Declares the account (`pending: true`), creates its private directory `0700`, runs the official CLI's `auth login`, then **verifies** via `auth status` and refuses to trust a login that does not verify | `src/account-command.ts:353-416` (`:361` mkdir, `:370-379` pending, `:382-394` login, `:395-400` verify, `:401-415` clear pending) |
| `/claude-accounts login` | `login <name>` \| `login --all` | Re-login one account, or walk every account that is not verified-logged-in or is still pending, in declaration order | `src/account-command.ts:296-303`, `:359-360` |
| `/claude-accounts status` | `[name]` | Auth status, requested vs CLI-reported `configDirectory`, `authMethod`, exhaustion, last observed ledger utilization with its age. Explicitly **not live usage**. | `src/account-command.ts:139-160` |
| `/claude-accounts switch` | `switch <name> [--session\|--default]` | Selects a verified account for subsequent turns, records a session custom entry; `--default` also persists it for future sessions. Retires the warm CLI process. | `src/account-command.ts:206-218`; `index.ts:407-431` |
| `/claude-accounts failover` | `failover` \| `failover on` \| `failover off` | With no argument or an unrecognised one: **shows** the state and its source. With `on`/`off`: writes `failover` into the settings file, and first records every currently declared account (including env-declared ones) into the file so dropping shell exports later loses nothing. | `src/account-command.ts:202-206` (parse), `:277-291` (write), `:166-174` (report) |
| `/claude-accounts remove` | `remove <name> [--revoke] [--purge] [--force]` | Unregisters; directory kept unless `--purge` (confirmed); `--revoke` runs the CLI logout. Refuses to remove the active or last account without `--force`. Refuses outright on a name declared by `PI_CLAUDE_TETHER_ACCOUNTS`. | `src/account-command.ts:306-352` |
| `/claude-accounts doctor` | — | CLI executable/version versus the tested range, account directory existence, **credential-file presence only**, auth-status parse health, exhaustion | `src/account-command.ts:112-129`, `:160` |
| `/claude-doctor` | — | Route facts and the request-ledger path | `index.ts:162-166` |
| `/claude-cli` | — | CLI version status | `index.ts:444` |

Argument-parsing rules that are easy to get wrong (`src/account-command.ts:196-269`):

- `failover` accepts **at most one** following word, and that word must be exactly `on` or `off`. `failover on please` falls through to the usage message (`:202-206`).
- `failover <anything else>` → usage, not a state change (`:205`).
- `add` accepts `--email` only when a non-`--`-prefixed value follows it; any unrecognised flag makes the whole parse a usage error (`:252-266`).
- `switch` accepts at most one trailing flag, and only `--session` or `--default` (`:232-244`).
- `remove` requires every trailing token to be one of `--revoke`, `--purge`, `--force` (`:245-256`).
- `status` accepts a name only when it is not `--`-prefixed (`:207-209`).
- Account names must match `^[A-Za-z0-9._-]+$`, be non-empty, and be none of `.`, `..`, or contain a path separator or NUL (`src/accounts.ts:207-222`).
- `/claude-accounts add default` is **refused**: `default` is the reserved pre-existing profile; sign it in with `/claude-accounts login default` instead (`src/account-command.ts:353-356`).

---

## 4. Every environment variable the package honours

The authoritative list is the package's own "active suffixes" set (`src/removed-config.ts:6-18`) — 11 variables, all prefixed `PI_CLAUDE_TETHER_`:

| Variable | Read at | Accepted values | Effect | Source |
| --- | --- | --- | --- | --- |
| `PI_CLAUDE_TETHER_ACCOUNTS` | `src/accounts.ts:230`, `:246` | Comma-separated names | Declares accounts **from the environment**, in listed order, placed **before** the settings file's accounts | `src/accounts.ts:229-251`; `docs/DETAILS.md:68,111` |
| `PI_CLAUDE_TETHER_ACCOUNT` | `src/accounts.ts:65`, `:261`, `:270-276` | One declared name | Which profile **this process starts on**. Must be a member of the declared set or the turn fails with a configuration error. Written by the package itself to publish the effective selection to child Pi processes (`:298`). | `src/accounts.ts:255-278`, `:290-299` |
| `PI_CLAUDE_TETHER_FAILOVER` | `src/accounts.ts:345` | `1`/`true`/`yes` on; `0`/`false`/`no` off; **anything else ignored with a notice** | Overrides the settings file for this process only | `src/accounts.ts:328-329`, `:336-357` |
| `PI_CLAUDE_TETHER_STATE_DIR` | `src/data-dir.ts:102` | Directory | Overrides the state directory (exhaustion records, session map) | `src/data-dir.ts:96-104` |
| `PI_CLAUDE_TETHER_SETTINGS` | `src/process-manager.ts:375` | Path | Explicit host Claude settings file, including guard hooks | `docs/DETAILS.md:71` |
| `PI_CLAUDE_TETHER_KEEPALIVE_MS` | `src/provider.ts:141`, `:1060`, `:1066` | Integer ms; `0` = one-shot | Idle process lifetime; unset = until the prompt cache expires | `src/provider.ts:137-145`; `docs/DETAILS.md:70` |
| `PI_CLAUDE_TETHER_HANDOFF_WAIT_MS` | `src/provider.ts:159-160` | Positive number | Time before retiring the CLI parked on a Pi tool | `src/provider.ts:157-161` |
| `PI_CLAUDE_TETHER_HANDOFF_PROXY` | `src/provider.ts:165` | **`0` disables**; anything else (including unset) enables | Proxy continuity for tool handoff | `src/provider.ts:163-166` |
| `PI_CLAUDE_TETHER_THINKING_DISPLAY` | `src/thinking-config.ts:84` | `omitted` suppresses summaries | Returns no thinking summaries | `src/thinking-config.ts:81-86` |
| `PI_CLAUDE_TETHER_STRICT` | `src/provider.ts:594`, `:624` | Exactly `1` | Refuses requests whose sampling constraints cannot be enforced, instead of disclosing and proceeding | `src/provider.ts:594-603`, `:624-634` |
| `PI_CLAUDE_TETHER_STRICT_VERSION` | `src/context-policy.ts:41` | Exactly `1` | Refuses a CLI newer than the tested range instead of warning and continuing | `src/context-policy.ts:41`; `src/process-manager.ts:235` |
| `PI_CLAUDE_TETHER_ALLOW_USAGE_CREDITS` | `src/rate-limit.ts:50` | Exactly `1` | Allows turns billed to overage usage credits instead of failing them | `src/rate-limit.ts:44-50`; `src/provider.ts:1610` |

**Boolean parsing is NOT uniform**, which is a real trap:

- `PI_CLAUDE_TETHER_FAILOVER` — a three-value on-set and a three-value off-set (`src/accounts.ts:328-329`).
- `PI_CLAUDE_TETHER_STRICT`, `..._STRICT_VERSION`, `..._ALLOW_USAGE_CREDITS` — strict string equality with `"1"` only (`src/provider.ts:594`, `src/context-policy.ts:41`, `src/rate-limit.ts:50`). `=true` is **ignored** for these three.
- `PI_CLAUDE_TETHER_HANDOFF_PROXY` — **inverted and default-on**: only the literal `0` disables it (`src/provider.ts:165`).
- The package's `envFlag()` helper (`src/env-flag.ts:2-5`) which does accept `1/true/yes` is used **only** for `CLAUDE_CODE_SIMPLE` and `CLAUDE_CODE_SAFE_MODE` (`src/process-manager.ts:297`), never for a `PI_CLAUDE_TETHER_*` variable.

**Retired names.** `PI_CLAUDE_CLI_*` variables are **diagnostics only and never configure the provider** (`src/removed-config.ts:5`, `:44-61`). Former active names are reported at startup as *"use PI_CLAUDE_TETHER_<suffix> instead"*, and genuinely removed ones as *"removed; Pi owns context (no replacement)"*. **No old-name aliases are supported** (`src/removed-config.ts:56-60`), and a shell that was already open when a shell file was edited still carries the old values (`src/removed-config.ts:59-60`, `docs/DETAILS.md:63`).

**Two related variables the tether itself sets, which are not inputs.** `CLAUDE_CONFIG_DIR` is set per account when spawning the CLI (`src/process-manager.ts:78`), and `PI_CLAUDE_TETHER_ACCOUNT` is republished with the effective selection so child Pi sessions and subagents inherit it (`src/accounts.ts:298`, `docs/DETAILS.md:109`).

---

## 5. Files and paths

| What | Exact path | Read when | Source |
| --- | --- | --- | --- |
| **Account store**: declarations, `default`, `failover` | `<Pi agent dir>/pi-claude-tether.json`; agent dir is `$PI_CODING_AGENT_DIR` when set, else `~/.pi/agent` | **On every turn and every command**, so a `/claude-accounts` change applies from the next turn with no Pi restart | `src/accounts.ts:70-74`; `docs/DETAILS.md:59`; `src/accounts.ts:337-340` |
| `default` account's Claude profile | `<data dir>/claude-config` | By the official CLI | `src/accounts.ts:202`, `:365` |
| Named account `<N>` Claude profile | `<data dir>/accounts/<N>/claude-config` | By the official CLI | `src/accounts.ts:363-367`; `docs/DETAILS.md:113` |
| `data dir` | `${XDG_DATA_HOME:-~/.local/share}/pi-claude-tether` | — | `src/data-dir.ts:72-84` |
| **State dir** (exhaustion records, session map) | `$PI_CLAUDE_TETHER_STATE_DIR`, else `~/.pi/agent/pi-claude-tether` | — | `src/data-dir.ts:96-104`; `src/session-map.ts:8-10` |
| Exhaustion record for one account | `<state dir>/account-exhausted-<name>.json` | Consulted at selection time | `src/accounts.ts:369-370`, `:388` |
| Request ledger (metadata-only JSONL, mode `0600`) | `${XDG_STATE_HOME:-~/.local/state}/pi-claude-tether/retire.log` | Append-only | `src/data-dir.ts:106-113`; `README.md:47` |
| Private runtime/socket dir | Derived from `$TMPDIR` / `$XDG_RUNTIME_DIR` | — | `src/runtime-dir.ts:18` |
| Legacy 0.12.0 store (moved once, then never read) | `<data dir>/accounts.json` | Migration only | `src/accounts.ts:77-79`, `:81-110`; `docs/DETAILS.md:107` |

The store's shape, verbatim from `docs/DETAILS.md:107`:

```json
{ "accounts": [{ "name": "work", "email": "…", "plan": "…", "addedAt": "…" }],
  "default": "work", "failover": true }
```

It contains **no credentials** (`docs/DETAILS.md:107`); optional `console`/`sso` booleans retain the login method for re-login, and `pending: true` marks a declared-but-unverified account (`src/accounts.ts:52-59`).

**One path subtlety.** The store resolves through Pi's agent dir and therefore honours `$PI_CODING_AGENT_DIR` (`src/accounts.ts:70-74`), but the state dir does **not**: it honours only `$PI_CLAUDE_TETHER_STATE_DIR` and otherwise hardcodes `~/.pi/agent/<leaf>` (`src/data-dir.ts:102`). Setting `$PI_CODING_AGENT_DIR` therefore moves the account store but leaves exhaustion records where they were.

---

## 6. The exact eligibility conditions for a failover

### 6.1 The package's own statement (quoted verbatim)

`docs/ACCOUNT-FAILOVER.md:16-25`:

> ## Eligibility: the observed production shape only
>
> A failover happens only when ALL of these hold for the current attempt:
>
> - the CLI emitted a `rate_limit_event` with status `"rejected"` and a finite
>   `resetsAt` (the structured signal, not error-text matching);
> - the turn then failed having emitted NO assistant content and NO `tool_use`
>   (the observed rows are zero-output `result_error`s);
> - no handoff tool was delivered this turn (mode is not `handoff`, no
>   unconfirmed handoff results pending).

And the consequence, `docs/ACCOUNT-FAILOVER.md:27-30`:

> If anything was emitted or a tool was handed off, the turn fails exactly as
> before — a replay could double-execute a tool or present content the user
> never saw answered. A rejection that arrives after a tool call, or after any
> prose, never replays.

### 6.2 The same conditions as the code actually tests

Those three prose conditions are the grouping of **eight** conjuncts in one `if` (`src/provider.ts:1652-1657`). All eight must hold:

| # | Code conjunct | Corresponds to | Source |
| --- | --- | --- | --- |
| 1 | `quotaError` — a `rate_limit_event` with `status === "rejected"` was recorded this attempt | doc condition 1, first half | `src/provider.ts:486-504` (recorder), `:1640-1650` (message) |
| 2 | `resetsAt !== undefined` — a finite `resetsAt` from the CLI | doc condition 1, second half | `src/provider.ts:490-496`, `:1656` |
| 3 | `failover` — failover enabled for this turn, resolved once per turn from env-then-file | enablement, §1 | `src/provider.ts:440-443`; `src/accounts.ts:341-357` |
| 4 | `multiAccount` — **more than one account declared** | *not stated in the doc's three bullets* | `src/provider.ts:449`, `:1655` |
| 5 | `mode !== "handoff"` | doc condition 3, first half | `src/provider.ts:1657` |
| 6 | `!sawHandoffTool` — no handoff tool delivered this turn | doc condition 3, second part | `src/provider.ts:1658` |
| 7 | `!live.hasUnconfirmedHandoffResults` | doc condition 3, second part | `src/provider.ts:1659` |
| 8 | `bridge.getOutput().content.length === 0` — **no assistant content emitted** | doc condition 2 | `src/provider.ts:1660` |

**Two conditions the doc's three bullets do not convey:**

- **Conjunct 4 (`multiAccount`)** is a hard prerequisite: with only one declared account a failover can never happen even with the gate on (`src/provider.ts:449`, `:1655`). The doc's §"Eligibility" does not state it; it is implied only by the mechanism section's "the next healthy account".
- **The overage guard runs BEFORE failover** and vetoes it: a turn billed to overage usage credits is failed rather than replayed, so no failover is considered for it (`src/provider.ts:1598-1643`, guard at `:1601`; stated at `docs/ACCOUNT-FAILOVER.md:32-35` and `src/rate-limit.ts:44-47`). This is a ninth, earlier veto not present in the eligibility list.

Implementation detail the doc names correctly and that matters operationally: the signal is the **structured** `rate_limit_event`, never error-text matching (`src/provider.ts:486-504`), and a structured subscription rejection is **not** a transient throttle even when the CLI's diagnostic mentions 429 (`docs/CONTEXT-POLICY.md:53`).

---

## 7. What happens during a failover, step by step

1. The failing account is marked exhausted **until the `resetsAt` the CLI itself reported**, in one small JSON file per account under the state dir, written atomically (write + rename), with **no lock** — last writer wins (`src/accounts.ts:19-23`, `:369-370`, `:394-404`; `docs/ACCOUNT-FAILOVER.md:38-42`).
2. The process is retired and the **same request** is re-run on the first account in declaration order that is neither exhausted nor already tried in this provider call, with a full history import, **inside the same provider call** so Pi sees one turn (`docs/ACCOUNT-FAILOVER.md:43-49`; driver loop `src/provider.ts:1905-1941`).
3. Selection predicate: not the excluded account, **not `pending`**, not already in the in-memory tried set, not exhausted (`src/accounts.ts:444-459`).
4. The in-memory tried set — not the persisted files — bounds the loop, so the call ends after at most one attempt per declared account, **even when a `resetsAt` is stale or an exhaustion write silently failed** (`docs/ACCOUNT-FAILOVER.md:46-51`; `src/provider.ts:1905-1912`, `:1920-1926`).
5. Exhaustion does not expire on a timer of the package's own invention: the only clock is the CLI-reported `resetsAt` compared with the current time (`docs/ACCOUNT-FAILOVER.md:60-65`; `src/accounts.ts:19-21`, `:373-386`).
6. There is **no switch-back mid-warm-process**: a parked process keeps serving until it retires naturally; at the next spawn, selection returns to earlier accounts on its own once their exhaustion has expired (`docs/ACCOUNT-FAILOVER.md:52-54`).
7. If every account is exhausted the turn fails with the original CLI error **plus the per-account reset times** (`docs/ACCOUNT-FAILOVER.md:55-57`; message built at `src/provider.ts:1926-1937`).
8. With failover **on**, even the *initial* account of a call can differ from the manually selected one: if the pinned account is still exhausted from an earlier call, the call starts on the first fresh account in set order (`src/accounts.ts:461-473`). With failover **off**, the manual selection is always honoured (`src/accounts.ts:467`, `:470`).
9. Declaration and therefore failover **order** is: environment list first, its order preserved, then unique settings-file entries in file order (`src/accounts.ts:229-251`; `docs/DETAILS.md:111`).

---

## 8. What it does NOT do

Each row is a boundary an operator may otherwise assume away.

| Does not | Evidence |
| --- | --- |
| Fail over on anything except a structured `rate_limit_event` with status `rejected` **and** a finite `resetsAt` | `src/provider.ts:1652-1656`; `docs/ACCOUNT-FAILOVER.md:20-21` |
| Fail over on a 429 diagnostic, an auth error, a network error or a protocol error | `docs/CONTEXT-POLICY.md:53` (429 included in a structured rejection is still not a throttle); such failures go to Pi's own retry policy, `docs/ARCHITECTURE.md:15` |
| Fail over with only one declared account | `src/provider.ts:449`, `:1655` |
| Replay a turn that already emitted assistant content or a `tool_use` | `src/provider.ts:1660`; `docs/ACCOUNT-FAILOVER.md:22-30` |
| Replay a turn that delivered or is holding a handoff tool | `src/provider.ts:1657-1659`; `docs/ACCOUNT-FAILOVER.md:24-25` |
| Replay a turn billed to overage usage credits (unless `PI_CLAUDE_TETHER_ALLOW_USAGE_CREDITS=1`) | `src/provider.ts:1598-1643`; `src/rate-limit.ts:44-50` |
| Invent a timeout, retry count, threshold or budget for exhaustion | `src/accounts.ts:19-21`; `docs/ACCOUNT-FAILOVER.md:60-65` |
| Switch back to an earlier account mid-warm-process | `docs/ACCOUNT-FAILOVER.md:52-54` |
| **Skip an account that is declared but never logged in** — selection checks only `pending` and `exhausted`, not auth state | predicate at `src/accounts.ts:444-459`; the only auth gate is at spawn/probe, `src/account-command.ts:395-400` |
| Report or query live quota — `/claude-accounts status` shows ledger observations explicitly labelled *"not live usage"* | `src/account-command.ts:154-157` |
| Read credential files, export tokens or query a usage endpoint | `docs/DETAILS.md:105`; `src/account-login.ts:1` ("No credential file is read") |
| Share a prompt cache across accounts — a failover costs a full reimport plus a cache write on the other account | `docs/ACCOUNT-FAILOVER.md:76-77`; `docs/DETAILS.md:115` |
| Serialise concurrent writers of exhaustion files — no lock, last writer wins | `src/accounts.ts:22-23`; `docs/ACCOUNT-FAILOVER.md:41-42` |
| Absolve the operator of Anthropic's consumer-terms responsibility | `docs/ACCOUNT-FAILOVER.md:78-79` |
| Honour retired `PI_CLAUDE_CLI_*` names — no aliases exist | `src/removed-config.ts:5`, `:56-60` |
| Pick up a shell-file edit made after Pi started — a running process keeps its captured environment | `docs/DETAILS.md:63`; `src/removed-config.ts:59-60` |
| Create accounts or logins without five separate browser sign-ins — `add` drives the real CLI login and verifies it | `src/account-command.ts:382-400`; `src/account-login.ts:40-100` |
| Split one subscription into several "accounts" — each account directory is a separate CLI login | `docs/DETAILS.md:113`; `src/accounts.ts:363-367` |

---

## 9. Corrections to relayed instructions and to the package's own prose

The operator's draft guide was **not available** to me, so this table cannot audit it line by line. It covers (a) the two claims relayed in my task brief and (b) the one place where the package's own documentation contradicts the package's own code. Where a guide differs from this document on a point that has a code citation here, **the code citation wins**.

| Claim as relayed / as written | Actual behaviour | Source |
| --- | --- | --- |
| *Guide*: failover is enabled by a `/claude-accounts` menu toggle | **CORRECT.** `/claude-accounts failover on` persists `failover: true` in the settings file and applies from the next turn | `src/account-command.ts:277-291`; `src/accounts.ts:354`; `docs/DETAILS.md:85` |
| *Relayed falsification*: the toggle claim is false, failover is an **environment gate only** | **WRONG.** The environment variable is one of two paths and merely *overrides* the file; the file path is the documented primary route | `src/accounts.ts:14-16`, `:341-357`; `README.md:30`; `docs/DETAILS.md:63,85` |
| *Package doc* `docs/ACCOUNT-FAILOVER.md:3`: *"automatic failover is OFF unless `PI_CLAUDE_TETHER_FAILOVER=1`"* | **STALE.** The settings file also enables it; the same package's `docs/DETAILS.md:63,69,85` and its code say so. That file also never mentions `/claude-accounts failover`. | `src/accounts.ts:341-357`; `docs/DETAILS.md:63,69,85` |
| The environment gate requires exactly `=1` | **IMPRECISE for this variable.** `1`/`true`/`yes` enable; `0`/`false`/`no` disable; any other non-empty value is ignored with a startup notice and the file decides. (Exactly `1` *is* required for `STRICT`, `STRICT_VERSION` and `ALLOW_USAGE_CREDITS`.) | `src/accounts.ts:328-329`, `:345-357`; contrast `src/provider.ts:594`, `src/context-policy.ts:41`, `src/rate-limit.ts:50` |
| Enabling failover via the toggle is enough on its own | **IMPRECISE.** Two or more accounts must be declared (`multiAccount`) and every declared account must actually be logged in, since selection does not check auth state. | `src/provider.ts:449`, `:1655`; `src/accounts.ts:444-459` |
| Exporting the environment variable is equivalent to using the toggle | **WRONG in effect.** The export *overrides* the file, so the toggle becomes inoperative for that process until the variable is unset and Pi is restarted from a new shell. | `src/account-command.ts:171`; `src/accounts.ts:346-347` |
| Five subscriptions can be added with five `/claude-accounts add` calls | **IMPRECISE on a fresh host.** `add default` is refused, so `default` must be signed in with `/claude-accounts login default` (or `/claude-login`); four `add` calls then complete the set. | `src/account-command.ts:353-356`; `index.ts:374-380` |
| Failover state is visible on startup | **More precise:** it is visible from `/claude-accounts`/`list`, in the second line, naming the deciding source — file path when the file decided, or the environment variable with what it is overriding when the env decided. | `src/account-command.ts:110`, `:166-174` |

---

## 10. The minimal command sequence: five subscriptions with failover on

### What is typed in a shell, before Pi

Exactly one line, and it is the only shell step:

```sh
pi install npm:pi-claude-tether
```

(`README.md:21`.) Nothing else is required. In particular, **do not export `PI_CLAUDE_TETHER_FAILOVER` or `PI_CLAUDE_TETHER_ACCOUNTS`** — the settings file carries the whole configuration (`README.md:30`, `docs/DETAILS.md:63`), and exporting the failover variable would shadow the toggle (§1).

### What is typed inside Pi, after starting it

`default` is subscription #1 and is signed in first, because `add default` is refused (`src/account-command.ts:353-356`). Then four `add` calls complete five subscriptions. Each `add` performs the full sign-in and verifies it (`src/account-command.ts:382-400`).

```
/claude-login                          # subscription #1 → the `default` profile
/claude-accounts add sub2               # subscription #2
/claude-accounts add sub3               # subscription #3
/claude-accounts add sub4               # subscription #4
/claude-accounts add sub5               # subscription #5
/claude-accounts failover on            # persist failover: true in the settings file
/claude-accounts                        # verify: five entries + "Failover: on (<path>)"
```

For each `add` and for `/claude-login`, open the sign-in URL that Pi prints and paste back the `code#state` from the Claude sign-in page (`src/account-login.ts:74-88`; `README.md:24`). Each sign-in must be a **different Anthropic subscription**: the tether cannot split one subscription into several accounts (`docs/DETAILS.md:113`).

Add the accounts **in the order you want them tried**, because exhaustion fallback walks the declared order: `default` first (it is the implicit first entry on a fresh host), then settings-file entries in file order (`src/accounts.ts:236-251`; `docs/DETAILS.md:111`; `src/accounts.ts:444-459`). Put the subscription with the most headroom or the lowest cost first.

Add `--console` to an `add` only for a Claude Console (API-billing) account; the default is Claude.ai (`src/account-login.ts:31-32`; `docs/DETAILS.md:117`). `--sso` and `--email` are optional login hints recorded for later re-login (`src/account-command.ts:252-266`, `:401-411`).

### What each step writes

| After | Settings file contains | State dir contains |
| --- | --- | --- |
| `/claude-login` | nothing (login writes only the CLI profile) | — |
| each `add <name>` | `accounts[]` entry; `pending: true` while unverified, cleared to `{name, email, plan, addedAt}` on verification | `<data dir>/accounts/<name>/claude-config/` |
| `failover on` | `failover: true`, plus any env-declared names copied in | — |
| a real limit rejection | unchanged | `account-exhausted-<name>.json` with the CLI's `resetsAt` |

Derived from `src/account-command.ts:370-415`; `src/accounts.ts:70-79`, `:202`, `:363-370`; `docs/DETAILS.md:59,107,113`.

### If you deliberately want the shell-driven variant instead

It is a supported alternative, not a supplement, and it must never be combined with the toggle:

```sh
export PI_CLAUDE_TETHER_ACCOUNTS='default,sub2,sub3,sub4,sub5'   # order is the failover order
# do NOT also export PI_CLAUDE_TETHER_FAILOVER — it shadows the in-Pi toggle
```

With the environment list present, names are checked against `^[A-Za-z0-9._-]+$` and every name must be declared, or the turn fails with an explicit configuration error (`src/accounts.ts:207-251`, `:270-278`). `/claude-accounts remove` refuses an env-declared name outright and tells you to remove it from the launch environment first (`src/account-command.ts:322-330`). The package's own advice is plain: *"Use `/claude-accounts` for accounts and failover; you do not need to edit shell files"* (`docs/DETAILS.md:63`).

---

## 11. How to verify, and what cannot be verified

**Verifiable now, without a limit rejection:**

- `/claude-accounts` — its **second line** is the failover state *and its deciding source*. `Failover: on (<settings-file path>)` means the file decided (`src/account-command.ts:172`). `Failover: … (set by PI_CLAUDE_TETHER_FAILOVER in this Pi's environment …)` means the environment decided and the file is being overridden (`:171`). `Failover: off (enable with /claude-accounts failover on)` means neither enabled it (`:173`).
- `/claude-accounts status <name>` — auth state, the config directory actually reported by the CLI, and whether the account is `pending` (`src/account-command.ts:131-160`).
- `/claude-accounts doctor` — CLI version against the tested range, account directory existence, credential-file **presence only**, and auth-status parse health (`src/account-command.ts:160`).
- The settings file itself: `failover: true` and five `accounts[]` entries (`docs/DETAILS.md:107`).

**Not verifiable without a real limit rejection:** that a failover actually moves a turn. Forcing one is not a safe or honest operation, and the package's own proof is its test suite, not a manual procedure — `tests/account-failover.test.ts` and the continuity-proof end-to-end scenario, which uses a stub CLI rejecting under the default profile and answering under account `b` (`docs/ACCOUNT-FAILOVER.md:80-88`). **The honest statement is therefore: enablement is verifiable on this host; the failover transition is proven by the package's tests and has not been observed on this host.** Recording anything stronger would be a PASS-bluff.

**Blocked verification, stated as blocked rather than passed:** the package's tests are not in the published tarball (`tests/` ships only `e2e/continuity-extension.ts`), so they cannot be run from the installed package. Re-running them requires the source repository, which the package names as `github.com/kyraneth/pi-claude-tether` (`README.md:65`). That was not fetched for this document.

---

## 12. Cost, terms and risk

- **Prompt cache is per account.** A failover costs a full context reimport plus a cache write on the receiving account (`docs/ACCOUNT-FAILOVER.md:76-77`; `docs/DETAILS.md:115`). Keep-alive proxies do not change that: warm-process retention *"is not periodic cache refreshing, not a cache-hit guarantee, and not a billing change"* (`SOURCE.md:21-22`).
- **Terms are the operator's responsibility.** *"Users must check Anthropic's current consumer terms themselves before enabling automatic failover across subscriptions"* (`docs/ACCOUNT-FAILOVER.md:78-79`; `docs/DETAILS.md:115`).
- **Overage is guarded, not encouraged.** A turn billed to overage credits fails unless `PI_CLAUDE_TETHER_ALLOW_USAGE_CREDITS=1` (`src/provider.ts:1601-1610`; `README.md:59`).
- **Memory cost.** Each parked session keeps a Claude process in memory (`README.md:55`); five accounts across several sessions multiplies that.
- **Ledger caveat.** The request ledger is *"not an audit-grade billing receipt"* and concurrent account use confounds episode attribution; one subscription's percentage is not additive with another's (`docs/REQUEST-LEDGER.md:19`, `:28-30`).

---

## 13. Unresolved and not claimed

- **Whether a prior draft guide exists in this repository**: measured, no tracked document mentions `claude-accounts` or `pi-claude-tether` before this one. The guide text referenced in my brief was not available to me, so §9 audits the relayed claims and the package's own prose, not the guide itself.
- **Behaviour of a fifth-account set under real exhaustion on this host**: UNCONFIRMED — §11.
- **Whether Pi 1.8.0 behaves identically to the author's tested 1.5.0** for this command surface: UNCONFIRMED. The code paths used here are package code, not Pi version-specific, but the command-registration API is Pi's.
- **`docs/ACCOUNT-FAILOVER.md:3` upstream**: reported as a documentation defect in §1 and §9. Not fixed here — the package is third-party and pinned at `0.13.3`.
