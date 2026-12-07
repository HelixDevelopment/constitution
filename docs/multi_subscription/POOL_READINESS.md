# Pool readiness — is the multi-account pool ready, and what remains for 5 Claude + 2 Kimi?

**Revision:** 1
**Last modified:** 2026-12-07T15:44:40Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-07T15:44:40Z |
| **Status** | active |
| **Scope** | Read-only verification of the live multi-account pool. No login performed, `auth.json` not modified, `provider-failover.json` not modified (no invalid or ignored field was found — see §"`provider-failover.json` schema audit"). |
| **Authority** | Evidence record; introduces no anchor. §11.4.6 (no guessing — assert the real condition), §11.4.201 (a gate must assert the real condition; a false PASS and a false REFUSAL are both bluffs), §11.4.273 (a decision-bearing census is control-needled), §11.4.289 (the credential is the real one, not a stand-in), §11.4.44 / §11.4.18 (doc discipline) govern. |

## Verdict

**NOT READY. 5 slot names remain unfilled, of which 4 are Claude; and even with all 5 filled the pool
could not be certified, because no installed tool can determine a Claude account's identity.**

Two independent findings, both measured (not read off a doc):

1. **Nothing is actually pooled yet.** `auth.json` holds exactly **one** live Claude OAuth entry
   (`anthropic`, valid ~7 h at measurement) and **one** Kimi OAuth entry (`kimi-coding`) that is
   **dead** — its access token expired 49.9 days ago and its refresh token expired 19.9 days ago,
   so it cannot heal. Five Claude subscriptions and two Kimi subscriptions are expected; **1 usable
   Claude + 0 usable Kimi** exist.
2. **The pool gate cannot pass for Claude at all.** `/msub verify` derives an account identity from
   a stable claim. Today's Claude credential carries *neither* an account field *nor* a JWT — its
   access token is an opaque `sk-ant-oat01…` string — so its identity is `UNDETERMINED`, and the
   module's contract makes an undetermined slot **BLIND, never PASS**. Measured on a fully-populated
   synthetic 5-Claude + 2-Kimi pool: `VERDICT: BLIND n=7 determined=2 distinct=2 undetermined=5`.
   Filling the five logins therefore does **not** turn this gate green.

| # | Question | Answer |
| --- | --- | --- |
| 1 | How many Claude slots exist? | **1** — `anthropic`, OAuth, 7.0 h of access life left |
| 2 | How many Kimi slots exist? | **1 slot name**, credential **dead** 49.9 d (refresh dead 19.9 d) → effectively **0** |
| 3 | Is `pi-multi-account` live? | **Yes** — 1.29.0, writing `provider-failover-debug.log`, rotation = 8 members |
| 4 | Is `pi-msub` registered + readable? | **Registered** in `settings.json`; **its slot directory holds no valid slot** (see §"`/msub verify`") |
| 5 | Which `provider-failover.json` fields are ignored? | **None.** All 9 are read. Proof in §"schema audit" |
| 6 | Can failover be proven today? | **No** — and not merely for lack of accounts (four independent reasons, §"Can failover be proven today?") |
| 7 | Logins remaining? | **5 slot names** (4 Claude + 1 Kimi) **+ 1 re-login** of the dead `kimi-coding` = **6 login actions** |

## What exists now (measured)

`~/.pi/agent/auth.json`, 8 entries, metadata only — no secret is reproduced anywhere in this document
(§11.4.10):

| Entry | Type | Expiry (measured 2026-12-07T15:40Z) |
| --- | --- | --- |
| `anthropic` | oauth | 2026-12-07T22:41:54Z — **valid, 7.0 h left** |
| `kimi-coding` | oauth | 2026-10-18T17:56:51Z — **EXPIRED 49.9 d** |
| `fcm-kilo`, `fcm-openrouter`, `fcm-nvidia`, `fcm-groq`, `fcm-cloudflare`, `deepseek` | api_key | n/a (pay-per-token) |

The Kimi refresh token is also expired — decoded from the token itself, `exp` = 2026-11-17T17:41:51Z,
**19.9 days past**. A dead refresh token is the difference between "needs a refresh" and "needs a
login", and this slot needs the latter.

`~/.pi/agent/msub-slots/` holds two files, `anthropic.json` and `kimi-coding.json`, both written at the
same instant (2026-12-07T15:48:17Z). **They are not slots.** Their key sets are exactly
`{type, access, refresh, expires}` — a verbatim copy of the `auth.json` entries — missing 8 of the 10
fields a `pi-msub/slot/2` record requires, including `entry` (where the credential must live),
`schema`, `identity` and `captured_at`. The directory is mode `0775`, not the `0700` that `capture`
enforces, which independently corroborates that `capture` never ran. **These files provide a false
sense of safety: they look like captured slots and certify nothing** — they are a hand-made backup
copy wearing a slot's filename.

## `/multi-account` — what it would report

The handler is a `ctx.ui.notify` panel at `index.ts:10356-10426`. Its lines split into two kinds: a
few are **deterministic functions of the config and `auth.json`** and are stated here exactly; the rest
depend on live session `ctx` (current model, usage caches, breaker/governor state) and are **not**
asserted from a head-less read.

Deterministic lines, derived from the code against the measured state:

```
pi-multi-account v1.29.0: enabled · auto-discover ON
Rotation (8): anthropic → kimi-coding → fcm-kilo → fcm-openrouter → fcm-nvidia → fcm-groq → fcm-cloudflare → deepseek
Excluded providers: none
Excluded models: none
Metered native providers (pay per token): none
Other providers (no quota tracking): fcm-kilo, fcm-openrouter, fcm-nvidia, fcm-groq, fcm-cloudflare, deepseek
Duplicate slots skipped: none
Registered login slots: anthropic-account-2, kimi-coding-account-2
Invalidated (need re-login): none
Continuation: immediate ON · after all-account quota recovery ON
Failover priority (after every account of the current provider is spent): anthropic → kimi-coding → everything else
Debug log: on → ~/.pi/agent/provider-failover-debug.log
Config: ~/.pi/agent/provider-failover.json
```

How each was established:

- **`Rotation (8)` is measured, not derived.** The live debug log records `"rotation":8` on every
  `session_start`. The *membership and order* come from `discoverRotation` (`index.ts:6157-6215`):
  managed families in `providerOrder` order first (`anthropic`, `kimi-coding` — each present and
  `isEntryUsable`), then `includeOtherProviders` appends the rest in `auth.json` insertion order.
  That reconstruction also totals 8, matching the log.
- **`Registered login slots`** comes from the OAuth-family spare-slot rule (`index.ts:6388-6401`): for
  each OAuth family the extension registers the next free numbered slot so it is selectable from
  `/login`. With only index 1 present in each family, exactly `anthropic-account-2` and
  `kimi-coding-account-2` are registered.
- **`Duplicate slots skipped: none`** is *not* reassurance. See the blocking finding below: the
  dedupe is token-based and cannot detect a re-login of one account.
- The real log shows `slot_proxy_published slots:["anthropic"]` — the child-route proxy publishes only
  slots that hold a usable credential, so it sees the single Claude slot. That is consistent, and it
  is a second independent witness that the pool is one Claude account wide.

**A field name that misleads, with no field ignored.** `providerOrder` reads like a whitelist and is
not one: its own source comment (`index.ts:1846-1861`) states it is "a PREFERENCE about sequence,
never a whitelist", and unranked managed families are appended. Separately, `includeOtherProviders:
true` puts all six pay-per-token keys into the rotation, so a failover can silently spend real money.
Nothing here is *ignored* — the risk is a reader taking "providerOrder: anthropic, kimi-coding" to mean
"only those two". It does not.

## `/msub verify` — exact output

`cli.ts` is the same `runMsub()` the `/msub` command calls, so this is the command's own code path, not
an imitation. Read-only; run against the live slot directory:

```
$ node scripts/agent_extensions/pi-msub/cli.ts verify
BLIND unreadable slot anthropic.json: it carries no access/key, so its identity cannot be computed
VERDICT: BLIND the pool cannot be read
EXIT=2
```

It short-circuits on the first unreadable slot, so it never even reaches `kimi-coding.json`.
`/msub slots` gives the identical result.

**And it stays BLIND after every login.** A synthetic **fully-populated** 5-Claude + 2-Kimi pool,
built faithfully to what `capture` writes (Claude entries as opaque `sk-ant-oat01…`; Kimi entries as
JWTs carrying `user_id`; `identity`/`identity_basis` populated exactly as `capture` sets them):

```
slot=claude-1 provider=anthropic type=oauth identity=UNDETERMINED basis=undetermined
slot=claude-2 provider=anthropic type=oauth identity=UNDETERMINED basis=undetermined
slot=claude-3 provider=anthropic type=oauth identity=UNDETERMINED basis=undetermined
slot=claude-4 provider=anthropic type=oauth identity=UNDETERMINED basis=undetermined
slot=claude-5 provider=anthropic type=oauth identity=UNDETERMINED basis=undetermined
slot=kimi-1 provider=kimi-coding type=oauth identity=fc164f825080 basis=jwt:user_id
slot=kimi-2 provider=kimi-coding type=oauth identity=21c2f0726487 basis=jwt:user_id
UNDETERMINED slot 'claude-1': its credential entry carries no account field from
  [accountId, account_id, account, email, login, username] and its token is not a JWT, so only the
  credential secret is available — which changes on every login
  ... (repeated for claude-2 .. claude-5)
VERDICT: BLIND n=7 determined=2 distinct=2 undetermined=5 oauth=7 failures=0 warnings=0
EXIT=2
```

That is the whole problem in one line: **`determined=2` of 7.** The Kimi half is certifiable; the
Claude half is not, and cannot be by adding more logins.

### Why, exactly

`deriveIdentity` (`index.ts:282-308`) needs either an account field on the entry
(`ACCOUNT_FIELDS = [accountId, account_id, account, email, login, username]`) or a JWT account claim
(`ACCOUNT_CLAIMS = [user_id, sub, email]`). Measured directly against the live credentials:

```
anthropic : identity=UNDETERMINED  basis=undetermined
            secret=sk-ant-oat01…  jwtPayload=NO (opaque, not a JWT)
kimi-coding: identity=0d048d245eec  basis=jwt:user_id
            jwtPayload=YES claims=[client_id,user_id,scope,token_id,device_id,region,type,iss,sub,exp,nbf,iat,jti]
```

This is already recorded in the agent-facing guide (`docs/scripts/msub.md:34`: *"this host's Anthropic
entry: a 108-character opaque token, no account field"*). What had **not** been stated anywhere is its
consequence for the pool goal, which is this document's point: **the gate's BLIND outcome is not a
staging state on the way to PASS — it is the terminal state for any pool containing a Claude slot.**

### The second, independent gap: duplicate logins are undetectable

The reason a Claude pool is actively dangerous rather than merely unproven is that the *other* guard
also fails open, in the opposite direction. `rejectDuplicateLogin` (`index.ts:2456-2472`) compares
`accountIdentity`, and for Anthropic `accountIdentity` falls back to `tok:${hash12(entry.access)}` —
**the access token** (`index.ts:2424-2430`). Anthropic issues a fresh access token on every login, so
logging the *same* subscription into `anthropic-account-2`, `-3`, `-4` and `-5` passes duplicate
rejection every time. The extension's own source says as much in a sibling function: for opaque OAuth
tokens such as Anthropic's, `stableAccountFingerprint` deliberately returns `undefined` rather than
fall back to the volatile token (`index.ts:2435-2454`).

So the two installed tools are complementary failures for Claude:

| Tool | Claude identity basis | Outcome |
| --- | --- | --- |
| `pi-multi-account` | `tok:<access>` (per-token) | duplicate **re-logins accepted** — a false *negative* (unsafe) |
| `pi-msub` | none available → `UNDETERMINED` | pool **never certifiable** — a false *BLIND* (honest, but not a PASS) |

Neither is a defect in isolation — `pi-msub` is behaving exactly as designed and documents this case.
The defect is in the *plan*: a 5-Claude pool is unpfovable with the tools as they stand.

## `provider-failover.json` schema audit

Read against `normalizeConfig` in `index.ts` — the parser the extension actually runs, not an assumed
schema. **All 9 fields are read. None is ignored. No change was made to the file.**

| Field | Read at | Effective value (measured) |
| --- | --- | --- |
| `enabled` | `index.ts:1862` | `true` |
| `autoContinue` | `index.ts:1863` | `true` |
| `resumeAfterAllAccountsRecover` | `index.ts:1864` | `true` |
| `autoDiscover` | `index.ts:1866` | `true` |
| `maxAccountsPerProvider` | `index.ts:1868-1871` | `10` (≥1, floored) |
| `includeOtherProviders` | `index.ts:1875` | `true` |
| `providerOrder` | `index.ts:1884-1894` | 6 configured → **6 kept, 0 dropped** → effective `[anthropic, kimi-coding, openai-codex, qwen, ollama, cursor, openai]` |
| `providerPriority` | `index.ts:1896` | `["anthropic","kimi-coding"]` — **0 dropped** by `normalizePriority` |
| `debugLog` | `index.ts:1960` | `true` |

Two mechanical checks, both with a positive and a negative control (§11.4.273):

- **`providerOrder`** survives `normalizeConfig`'s family filter (`index.ts:1884-1894`) with
  **nothing dropped**. The filter admits exactly `anthropic, openai-codex, openai, kimi-coding,
  cursor, qwen, ollama`; the configured six are a subset. `openai` is absent from the file and is
  appended from `DEFAULT_PROVIDER_ORDER`, giving the effective order above — semantically identical
  to the file, so **no fix is warranted**.
- **`providerPriority`** was passed through the *real* `normalizePriority` imported from
  `provider-priority.ts`: `["anthropic","kimi-coding"] → ["anthropic","kimi-coding"]`, **0 dropped**.
  Both are managed groups (`MANAGED_GROUPS`), so neither is silently discarded.

**Why no edit was made, stated plainly.** The task allowed a small fix *if* a field were invalid or
ignored. None is. Two things look like candidates and neither is a defect to be patched here:

- `providerOrder` lists `qwen`, `ollama`, `cursor`, which hold no credentials. Harmless clutter — the
  values are valid, they simply contribute nothing. Rewriting them changes no behaviour.
- `includeOtherProviders: true` lets failover spend the six pay-per-token keys. That is a **live
  policy decision, not a schema error** — narrowing it is an operator choice (§11.4.66), not a
  verification fix, and silently changing failover policy inside an audit would be the very
  overreach this document is auditing for. It is reported here and left alone.

A file-level key parser does silently ignore unknown keys (`JSON.parse` → typed cast, no unknown-key
rejection), so a *future* misspelt key would be dropped without complaint. That is a latent trap, not a
present defect; worth a schema check if this config ever grows.

## What remains for 5 Claude + 2 Kimi

**Target slot names** — these are not free-form. `pi-multi-account` classifies and registers numbered
OAuth slots by name (`classifyProvider` `index.ts:2564-2565`; `slotId`/`slotIndex`
`index.ts:2592-2610`), so only these names participate in rotation:

| Provider | Slot 1 | Slot 2 | Slot 3 | Slot 4 | Slot 5 |
| --- | --- | --- | --- | --- | --- |
| Claude | `anthropic` ✅ present | `anthropic-account-2` | `anthropic-account-3` | `anthropic-account-4` | `anthropic-account-5` |
| Kimi | `kimi-coding` ⚠️ present but **dead** | `kimi-coding-account-2` | — | — | — |

**Login actions remaining: 5 new slot names + 1 re-login = 6.** Four are Claude; two touch Kimi (one
re-login of a dead slot, one new).

Order, with the verification command after each. The extension pre-registers **one spare numbered slot
per OAuth family** (`index.ts:6388-6401`) and only re-registers the *next* spare on a discovery pass —
`registerAnthropicSlot` does **not** chain after a login — so a rediscovery is required between
successive logins:

| # | Action | Slot name it fills | Verify after |
| --- | --- | --- | --- |
| 0 | `/multi-account status` — record the baseline (`Registered login slots`, `Rotation`) | — | itself |
| 1 | `/login` → choose **`kimi-coding`** (re-login; the current token is dead both halves) | `kimi-coding` | `/msub capture kimi-1 --provider kimi-coding` then `/msub verify` |
| 2 | `/multi-account rediscover` → registers `kimi-coding-account-2` | — | `/multi-account status` — confirm the new slot is listed |
| 3 | `/login` → choose **`kimi-coding-account-2`** | `kimi-coding-account-2` | `/msub capture kimi-2 --provider kimi-coding` then `/msub verify` |
| 4 | `/login` → choose **`anthropic-account-2`** | `anthropic-account-2` | `/msub capture claude-2 --provider anthropic` then `/msub verify` |
| 5 | `/multi-account rediscover` → registers `anthropic-account-3` | — | `/multi-account status` |
| 6 | `/login` → choose **`anthropic-account-3`** | `anthropic-account-3` | `/msub capture claude-3 --provider anthropic` then `/msub verify` |
| 7 | `/multi-account rediscover` → registers `anthropic-account-4` | — | `/multi-account status` |
| 8 | `/login` → choose **`anthropic-account-4`** | `anthropic-account-4` | `/msub capture claude-4 --provider anthropic` then `/msub verify` |
| 9 | `/multi-account rediscover` → registers `anthropic-account-5` | — | `/multi-account status` |
| 10 | `/login` → choose **`anthropic-account-5`** | `anthropic-account-5` | `/msub capture claude-5 --provider anthropic` then `/msub verify` |

Capture **after every login, before the next one** — `capture` reads the live `auth.json` entry, so a
second `/login` before the first capture destroys the first credential. That ordering is the whole
reason `pi-msub` exists (`docs/multi_subscription/EXTENSION_OWNERSHIP.md`).

Honest limits on this table:

- Steps 1–3 fill Kimi **now** and are the only steps that can move a gate verdict (Kimi slots are
  determinable, so `determined=` rises).
- Steps 4–10 cannot move `/msub verify` off BLIND for the reasons above. They are worth doing only
  once an identity basis exists, or on the explicit acceptance that the pool will remain
  **uncertifiable** — which is a decision for the operator, not a step in a checklist.
- Whether `/login` renders the numbered slots `anthropic-account-N` on this Pi build (1.8.0) is
  **UNCONFIRMED**. The extension registers them precisely so the picker *can* offer them, but
  `EXTENSION_OWNERSHIP.md` records the picker failing to render a numbered slot across three earlier
  attempts. **This is the single most likely place for this plan to fail, and it can only be settled
  by attempting step 4 with a spare subscription.** If the picker offers no numbered slot, the pool
  cannot be created through the sanctioned path at all, and `pi-msub`'s `use` cannot rescue it:
  `commandUse` writes `auth[provider]` (`scripts/agent_extensions/pi-msub/index.ts:796`), so it can
  only ever restore the **base** provider key — never `anthropic-account-N`.
- Anthropic rotates and invalidates the refresh token on every use (`index.ts:2827-2836`). Each
  Claude slot must therefore be owned by **one** concurrent session (§11.4.119); sharing a slot across
  parallel agents causes `invalid_grant` and a spurious "re-login" demand on a perfectly good account.

## Can failover be proven today?

**No.** Four independent reasons, in order of how hard each is to fix:

1. **There is nothing to fail over to inside the family.** Same-family rotation — the step that
   actually works and the one every observed failover in the extension's own history took — needs ≥2
   accounts of one provider. There is 1 usable Claude and 0 usable Kimi. The other 6 rotation members
   are pay-per-token `api_key` providers: they are the "everything else" last resort, and pulling
   traffic onto them is a **spend** event, not quota relief.
2. **No switch has ever occurred.** The debug log has an explicit `switch` emitter
   (`logEvent("switch", { session, from, to, reason })`, `index.ts:7122`). Control-needled scan of the
   whole log: `session_start` **29** (positive needle — the instrument sees this file), `switch`
   **0**, fabricated `zzz_no_such_kind` **0** (negative control). The persistent state agrees:
   `exhaustedUntilByProvider`, `invalidatedByProvider` and `limitRefusalByProvider` are all **empty**
   (re-read after measurement, still empty).
   The one real failure in the log — `deepseek/deepseek-flash`, `ECONNRESET`, `classified:"transient"`
   at 14:59:40Z — produced `transient_failure count:1` and a `pending_resume_set`, **not** a switch.
3. **The host cannot resume an interrupted turn anyway.** `host_capabilities` reports
   `continueAgent:false` and `seamlessResume:false` on this Pi build, so `auto-continue` can queue work
   but cannot actually continue the interrupted turn (§11.4.6: the config's `autoContinue: true` is
   worth exactly what the host can deliver).
4. **Proving a switch requires inducing a real refusal on a real account.** A switch only fires on a
   genuine quota/limit refusal. That means either a real second subscription driven to its limit, or a
   deliberate recorded induced-limit test. Neither exists, and inventing one is an operator decision.

Note the log covers roughly one hour (2026-12-07 14:45–15:41Z) and is not rotated, so "no switch
ever" is proven **for that window**, not for all history. That is the honest reach of the evidence
(§11.4.201).

## Method and honest boundary

Read-only throughout. Every claim above is one of: (a) a measurement of a real state file, (b) the
output of the extension's own code path, or (c) a derivation from a cited source line. Nothing is
inferred from a document alone.

Evidence, verbatim where it matters:

```
$ sha256sum auth.json provider-failover.json msub-slots/*.json      # before measurement
  f404ae50…  auth.json          daece276…  provider-failover.json
  188abbb0…  msub-slots/anthropic.json      1ecaccab…  msub-slots/kimi-coding.json
$ node scripts/agent_extensions/pi-msub/cli.ts verify     → BLIND, exit 2
$ node scripts/agent_extensions/pi-msub/cli.ts slots      → BLIND, exit 2
$ node <probe>  deriveIdentity(auth.anthropic)            → UNDETERMINED / undetermined
$ node <probe>  deriveIdentity(auth["kimi-coding"])       → 0d048d245eec / jwt:user_id
$ node <probe>  decodeJwtPayload(anthropic access)        → null (opaque, not a JWT)
$ grep -c '"kind":"session_start"' provider-failover-debug.log → 29   (positive control)
$ grep -c '"kind":"switch"'        provider-failover-debug.log → 0    (target)
$ grep -c '"kind":"zzz_no_such_kind"' provider-failover-debug.log → 0 (negative control)
```

**`auth.json` was not modified and no login was performed** — its hash is byte-identical before and
after (`f404ae50…`), as are `provider-failover.json` (`daece276…`) and both `msub-slots` files.
`provider-failover-state.json` **does** change hash during any measurement window, and that is the
live extension, not this audit: it is rewritten on every `usage_refresh` (the log shows one roughly
every 5 minutes), which advances only the `usageByProvider.*.fetchedAt` timestamps. Its substantive
fields are unchanged and still empty — `exhaustedUntilByProvider: {}`, `invalidatedByProvider: {}`,
`limitRefusalByProvider: {}` — which is the state that matters for the "no switch has ever occurred"
finding below. The 7-slot pool in §"`/msub verify`" is a
**synthetic fixture** under `/tmp/msub-verify/` with fabricated tokens; it was fed to the real `verify`
via `PI_MSUB_DIR`/`PI_MSUB_AUTH` so the gate's behaviour on a full pool could be measured without
touching live state (§11.4.289 — the mechanism tested is the real one; only the inputs are synthetic,
and that is stated rather than implied).

`provider-failover.json` **was not modified**: no field was found invalid or ignored, so the optional
fix the task permitted had no subject. The two observations worth acting on — clutter in
`providerOrder`, and `includeOtherProviders: true` allowing pay-per-token failover — are policy
questions surfaced for a decision, deliberately not patched inside a verification pass.

Honest limits (§11.4.6):

- The `/multi-account` panel is a `ctx`-dependent notification I cannot invoke head-lessly. Its
  **deterministic** lines are stated above as derivations from cited source plus measured state; its
  `ctx`-dependent lines (current model, usage percentages, breaker/governor, next-availability) are
  **not asserted**. `Rotation (8)` is the one such line that *is* measured, from the log.
- Whether `/login` renders numbered Claude slots on Pi 1.8.0 is **UNCONFIRMED** — flagged as the
  likeliest failure point of the remaining plan.
- Whether an obtained Claude account id could be persisted on the `auth.json` entry so that
  `entry:accountId` becomes a usable identity basis is **UNCONFIRMED**. The refresher spreads
  `...credentials` before `...refreshed` (`index.ts:2815-2825`), so an extra field would survive
  *inside the extension*; whether Pi's own writer persists it is outside what this pass could measure.
- This document introduces no anchor and edits no code. The two tool-level gaps it names (an identity
  basis for opaque-token providers; `providerOrder` reading as a whitelist) are findings for a
  decision, not repairs made here.

## Related

- `scripts/agent_extensions/pi-msub/index.ts` — the pool gate (`deriveIdentity`, `commandVerify`, `ACCOUNT_FIELDS`)
- `docs/scripts/msub.md` — the gate's guide; records the Anthropic `undetermined` case at line 34
- `docs/multi_subscription/EXTENSION_OWNERSHIP.md` — why `pi-msub` exists (the picker overwrite defect)
- `docs/multi_subscription/KIMI_LOGIN_PROCEDURE.md` — the Kimi login procedure
- `~/.pi/agent/npm/node_modules/pi-multi-account/index.ts` — `normalizeConfig` (config parser), `rejectDuplicateLogin`, `accountIdentity`, `discoverRotation`
- `~/.pi/agent/provider-failover.json`, `provider-failover-state.json`, `provider-failover-debug.log` — the measured state
- §11.4.6, §11.4.201, §11.4.273, §11.4.289, §11.4.10
