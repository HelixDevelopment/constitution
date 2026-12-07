# Unified failover decision — one owner for the subscription pool

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T14:34:45Z |
| Status | decided |
| Status summary | Decision: `pi-multi-account` 1.29.0 is the single failover owner for every leg of the operator pool (Claude subscriptions, Kimi subscriptions, and the existing API-token providers); `pi-claude-tether` is NOT installed alongside it. Decided on three verified code facts, the load-bearing one being that tether's Claude accounts cannot be a rotation *destination* in multi-account — so a combined install can never be one pool, only two pools with two failover actors on the same turn. |
| Authority | Investigation performed 2026-12-07 against `pi-multi-account@1.29.0` (npm tarball sha256 `af71e08f…4611b3`) and `pi-claude-tether@0.13.3` (npm tarball sha256 `16c8185d…6d2dc5`). Line citations are into those unpacked tarballs. No installation, no host change, no credentials read. |

**Scope discipline (§11.4.293).** This document records a decision and its evidence. It installs nothing, edits no host configuration, reads no credential value, and makes no claim about live provider availability. Every factual claim below is marked **VERIFIED** (read from the cited line), **DEDUCED** (follows from cited lines), or **UNCONFIRMED** (not provable from the artifacts; listed in §10 and never asserted).

---

## 1. Decision

**Adopt `pi-multi-account` as the single automatic-failover owner for the whole pool. Do not install `pi-claude-tether` while that decision stands.**

- Claude (5 subscriptions) → Pi's Anthropic OAuth entries in `~/.pi/agent/auth.json` as `anthropic`, `anthropic-account-2` … `anthropic-account-5`.
- Kimi (2 subscriptions) → `kimi-coding`, `kimi-coding-account-2`.
- Existing API-token providers → unmanaged rotation members, last resort, ordered by `providerPriority`.
- One cooldown ledger, one `pi.setModel` actor, one cross-family hop decision, in both directions.

The alternative — tether for Claude and multi-account for everything else — is **rejected on a code fact, not a preference**: `pi-claude-tether` registers its own provider id and holds its accounts in Claude Code CLI profiles, so multi-account cannot see those accounts as rotation members. It can hop *away* from tether but never *into* it (evidence F5). A combined install therefore cannot be one pool; it is two pools, and on the Claude→Kimi boundary it needs two failover mechanisms acting on the same failed turn (§7).

## 2. The question

The operator wants Claude (5 subs) + Kimi (2 subs) + the existing API-token providers to behave as **one pool with automatic failover**. Two failover mechanisms exist and both target Claude: multi-account's own Anthropic rotation, and tether's opt-in account failover. The question was whether they overlap, conflict, or compose — and which one owns an Anthropic turn when both are installed.

## 3. Verification method

```bash
npm pack pi-multi-account@1.29.0     → 73 files, 32 488 lines of TypeScript source
npm pack pi-claude-tether@0.13.3     → 51 files, 0.13.3, author kyraneth
```

Both packages ship **TypeScript source, not compiled bundles** (`pi.extensions: ["./index.ts"]` in each `package.json`), so every claim below was read from the code that actually runs, not from a README summary. Where the README and the code disagree, the code is cited and the disagreement is named.

## 4. Evidence Part 1 — what `pi-multi-account` 1.29.0 actually is

### 4.1 Provider coverage: package claim vs. code

The package description claims seven families. The closed union type is the authoritative list:

```ts
// index.ts:338
type ProviderFamily =
	| "anthropic" | "openai-codex" | "openai"
	| "kimi-coding" | "qwen" | "ollama" | "cursor";
```

`classifyProvider()` (index.ts:2560) assigns those ids, and `discoverRotation()` builds its rotation from that classification only (index.ts:6159-6216).

| Claimed | Rotation family | How the slot is represented | Verdict |
| --- | --- | --- | --- |
| Anthropic (Claude Pro/Max) | `anthropic` | `anthropic`, `anthropic-account-N` | **VERIFIED** — `index.ts:2564` |
| OpenAI / ChatGPT (native OAuth) | `openai` | `openai-account-N` | **VERIFIED** — `index.ts:2566` |
| Legacy Codex | `openai-codex` | `openai-codex`, `openai-codex-account-N` | **VERIFIED** — `index.ts:2565` |
| Kimi For Coding | `kimi-coding` | `kimi-coding`, `kimi-coding-account-N` | **VERIFIED** — `index.ts:2583` |
| Cursor | `cursor` | Cursor provider ids | **VERIFIED** — `index.ts:2581` |
| Qwen / Alibaba | `qwen` | `qwen`/`alibaba`, `-account-N` | **VERIFIED** — `index.ts:2567-2572` |
| Ollama | `ollama` | `ollama`, `ollama-account-N` | **VERIFIED** — `index.ts:2573-2578` |
| Google / Antigravity (**not** in the package description) | *not a family* | login + quota display only; not a rotation member | **VERIFIED as absent from rotation** — no `google` member in the type; `antigravitySubscription` (index.ts:1716 area) adds `/google` and `/antigravity`, and `index.ts:13230` registers an `antigravity` command. It reaches work only through the *unmanaged* path of 4.1a. |

**4.1a — Unmanaged providers are rotation members too, but only if they own an `auth.json` entry.** `includeOtherProviders` defaults **true** (index.ts:1713, 1875), and appends every usable `auth.json` entry that is not a classified family, *after* all managed families (index.ts:6195-6216). The enumeration reads `Object.entries(auth)` — an in-memory/registry-only provider contributes nothing.

This is the mechanism that folds the operator's existing API-token providers (`fcm-*`, `pi-free`, `pi-opencode-free`, `pi-lmstudio`, `pi-zero`, `free-pi-cli`) into the pool as blind-spend last-resort members. It is also the mechanism that **excludes tether** — see F5.

### 4.2 Does it read `~/.pi/agent/auth.json`, and can it hold multiple accounts per provider?

**VERIFIED — yes to both.**

```ts
// index.ts:628
const AUTH_PATH = join(AGENT_DIR, "auth.json");
```

It **reads and writes** that file: `auth-file-transaction.ts` stages and atomically replaces it (index.ts:2180), `removeCredentialFromAuthStorage()` deletes through Pi's locked `AuthStorage.modify` (index.ts:2293), and `childProxy` swaps real credentials for loopback placeholders, keeping a private recovery copy. Multi-account is a first-class *owner* of `auth.json`, not a read-only observer.

Multiple accounts per provider is the core design: slot ids are `<base>`, `<base>-account-2`, `<base>-account-3`, … (`slotId()`, index.ts:2593), bounded by `maxAccountsPerProvider`, **default 10** (index.ts:1709, 1870). Five Claude subs and two Kimi subs fit comfortably.

- **Anthropic multi-account is explicitly supported and explicitly *not* deduplicated.** README: *"Separate Anthropic OAuth logins cannot be proven identical because Anthropic's stored credential exposes no stable account identifier."* Five distinct subs therefore stay five distinct rotation slots — correct here, and a caveat only if the operator logs the *same* subscription twice.
- **Kimi is not merely aliased — the host provider's stream is wrapped.** `pi.registerProvider(KIMI_BASE, {api, streamSimple: trackedKimiStream})` (index.ts:10458-10462). That is why numbered Kimi slots work.
- **Anthropic is not merely aliased either.** The extension re-registers the `anthropic` provider itself (index.ts:10464-10469) with `baseUrl: https://api.anthropic.com`, `api: "anthropic-messages"`, `streamSimple: anthropicPayloadStream`, and its own `oauth` override named *"Anthropic (Claude Pro/Max)"*. **`anthropicPayloadStream = createPayloadStream(() => undefined)`** (index.ts:3572) — a no-op shaper, so the outgoing request body is **unmodified**. This is the code behind the README's "does not manufacture Claude Code billing metadata, claim a Claude Code version, or rewrite your system instructions."

### 4.3 Real commands

**VERIFIED** — three names, one handler:

```ts
// index.ts:10446
for (const name of ["multi-account", "provider-failover", "failover"]) {
	pi.registerCommand(name, { … });
}
```

So `/multi-account`, `/provider-failover` and `/failover` are **aliases of the same command**, and `status` is the default subcommand. Subcommands actually implemented: `status`, `limits [refresh]` (aliases `usage`, `quota`), `accounts [refresh]`, `rediscover`, `add`, `remove`/`rm`/`delete`, `exclude`, `include`, `next`, `pin`, `unpin`, `pins`, `pick`, `save-default`, `only-active`/`focus`, `stop`, `reset`, `reload`, `enable`, `disable`, plus `priority` and `log`.

`/multi-account pin <provider/model>` exists as asked (index.ts:9703 area, persist `pinnedModels`). Two honest limits: a pin **leads** a group's order but *"a healthy exact-model sibling still wins"*, and a pin **never changes the current model** — it is a preference record, not a switch.

**Command-name collisions with tether: none.** Tether registers `claude-doctor`, `claude-login`, `claude-accounts`, `claude-cli` (tether `index.ts:162, 364, 388, 444`). The one latent hazard is that `/failover` is a very generic alias; nothing in today's installed set claims it, but any future extension that does will shadow one of the two (§10).

### 4.4 Cooldown, resume, and — the important part — the reset-detection source

Cooldown and resume are real and layered:

- Cooldown is per account, persisted in `~/.pi/agent/provider-failover-state.json`; default `cooldownMs` **6 h**, `probeCooldownMs`, `transientCooldownMs`; `maxRecheckIntervalMs` caps how long any forecast may bench an account.
- Resume is genuinely sophisticated: `autoContinue` resumes the interrupted turn after a switch; `resumeAfterAllAccountsRecover` keeps the task armed and polls when every compatible account is cooling; `maxAutoContinuesPerPrompt` (8) bounds hops; a forward-progress watchdog (`stuckWatchdogMs` 180 s, `autoRecoverStuck`) and a circuit breaker stop a bad state from spiralling.

**Reset detection is a four-layer funnel — and its *primary classifier is error text*.** This is the material difference from tether and it deserves to be stated exactly.

| Layer | Mechanism | Citation |
| --- | --- | --- |
| 1. Is this a limit at all? | **Regex match on error text.** `isLimitError()` → `patternMatch(text, config.limitErrorPatterns)`; defaults are a **26-entry** string list: `429`, `rate limit`, `rate_limit`, `too many requests`, `usage limit`, `usage_limit_reached`, `usage_not_included`, `quota`, `insufficient_quota`, `out of budget`, `available balance`, `billing hard limit`, `monthly usage limit`, `freeusagelimiterror`, `gousagelimiterror`, `payment required`, `limit_source`, `remaining balance`, `upgrade to a paid account`, `insufficient credits`, `insufficient_credits`, `out of credits`, `credit balance is too low`, `add credits`, `third-party apps now draw from your extra usage`, `resource_exhausted` | `index.ts:9247`, `index.ts:1219` (`DEFAULT_LIMIT_PATTERNS`); count verified 2026-12-07 by parsing the array |
| 2. Reset time from transport headers | **Structured.** `cooldownFromHeaders()` reads `retry-after`, `x-codex-primary/secondary-used-percent`, `x-codex-primary/secondary-reset-after-seconds`, `x-codex-primary/secondary-reset-at` | `index.ts:3381` |
| 3. Reset time from the error **body** | **Structured fields, but extracted by regex over the error string**: `"resets_in_seconds"`, `"resets_at"`, `"X-Codex-Primary-Reset-At"`, … | `index.ts:3443` (`cooldownFromErrorText`) |
| 4. Reset time from prose | **Error-text natural language**, last resort: `/\btry again in\s*~?\s*(\d+…)…/` — e.g. *"Try again in ~41615 min"* | `index.ts:3434` (`retryPhraseMs`) |
| 5. Proactive provider quota endpoint | **Structured HTTP JSON** — `api.anthropic.com/api/oauth/usage`, `chatgpt.com/backend-api/wham/usage`, etc. | `usage.ts:1299`, `usage.ts:117` |

Two honest qualifications, both from the source's own comments:

- The usage endpoint is **not authoritative for session limits.** `index.ts:1066-1075`: *"The usage-% endpoint tracks an account's QUOTA window; it does NOT reflect session/rate limits. So a session-limited account keeps 429ing … Trusting usage as ground truth then reports the account 'free now', schedules a ~1s retry, gets 429 again, and loops."* The code defends against this with `LIMIT_STREAK_WINDOW_MS` (15 min) and `USAGE_UNTRUSTED_MS` (30 min) — i.e. it *detects its own structured source lying* and falls back to the error.
- Every live-parsed estimate is capped at `MAX_LIVE_COOLDOWN_MS` = 6 h (`index.ts:1057`) precisely because a mis-parsed `resets_at` can name a weekly window and evict a healthy account for weeks.

**Summary of the reset-signal question as asked:** multi-account is **not** purely error-text matching — it prefers structured headers and a structured usage endpoint. But its *classification* of "is this a limit" is a regex on text, and for **session** limits (the ones Claude subscription users actually hit) it explicitly falls back to error text after distrusting the structured endpoint.

## 5. Evidence Part 2 — the CRITICAL overlap question

### F1 — No provider-id collision. Neither can intercept the other's turn. **VERIFIED**

```ts
// tether index.ts:74
const PROVIDER_ID = "pi-claude-tether";
// tether index.ts:492
pi.registerProvider(PROVIDER_ID, {
	baseUrl: "pi-claude-tether", apiKey: "unused",
	api: "pi-claude-tether", models, streamSimple: streamFn,
});
```

| | provider id owned | transport | credentials from | calls `pi.setModel`? |
| --- | --- | --- | --- | --- |
| multi-account | `anthropic` (+ `openai-codex`, `kimi-coding`, `ollama`, `qwen`, `cursor`, `openai`) | Pi-native `anthropic-messages` | `~/.pi/agent/auth.json` | **yes**, 6 call sites (`setModelEnsuringVisible` index.ts:3890; index.ts:8856) |
| tether | `pi-claude-tether` (only) | official `claude` CLI subprocess | Claude Code CLI profiles (`CLAUDE_CONFIG_DIR`) | **no** — zero `setModel` call sites; zero `auth.json`/`AuthStorage` references |

**Direct answer to "which one owns an Anthropic turn":** whichever provider id the selected model carries. `anthropic/*` → multi-account. `pi-claude-tether/*` → tether. Neither intercepts the other's turns, because Pi routes on provider id and the ids are disjoint. There is no same-provider fight at the transport layer.

This is also *why* they can be installed together without crashing — and *why* the conflict is subtle rather than obvious. It is not a transport clash; it is an **actor and pool-membership clash**.

### F2 — Every Claude subscription must live in exactly one credential space, and the two are disjoint. **VERIFIED**

- multi-account's Anthropic accounts are OAuth entries in `~/.pi/agent/auth.json`.
- tether's accounts are `~/.local/share/pi-claude-tether/accounts/<name>/claude-config` Claude Code profiles, declared via `PI_CLAUDE_TETHER_ACCOUNTS` / `~/.pi/agent/pi-claude-tether.json` (`docs/DETAILS.md:67-69, 113`).
- Tether never reads `auth.json` (F1) and multi-account never reads tether's profiles.

So a subscription logged into both is **two independent exhaustion ledgers for one quota**. Each mechanism will happily route to an account the other has already burned, because neither can see the other's state. Tether's state is `account-exhausted-<name>.json` keyed by CLI `resetsAt`; multi-account's is `provider-failover-state.json` keyed by its own funnel. **Neither is wrong; they simply disagree, and the disagreement is silent.**

### F3 — The exemption lever is asymmetric, and it favours tether. **VERIFIED**

```ts
// index.ts:6999
function isFailoverExempt(provider: string | undefined): boolean {
	return !!provider &&
		!classifyProvider(provider, config.qwenProvider) &&   // ← managed families are NEVER exempt
		config.neverFailoverProviders.includes(provider);
}
```

`neverFailoverProviders` is documented at index.ts:417-427 as exactly the tether-shaped case: *"For providers we do not manage … that run their own retry logic — typically a companion extension that owns retries for that provider. Failing over would fight it."*

But the `!classifyProvider(...)` guard means:

- `neverFailoverProviders: ["pi-claude-tether"]` **works** — tether is unmanaged (F1).
- `neverFailoverProviders: ["anthropic"]` is **silently ignored** — `anthropic` is managed, so the guard short-circuits. Anyone who assumes this lever protects their Anthropic accounts is mistaken, and nothing warns them.

The only lever that does remove a *managed* family from the pool is `excludedProviders` (index.ts:428, applied at discovery index.ts:6168 and at selection index.ts:6153). That works, but it removes Anthropic from the pool entirely — the opposite of pooling it.

**This is the first decisive finding: the clean "tether owns Claude, multi-account owns the rest" partition is expressible in one line; the reverse partition is not expressible as intended.**

### F4 — With tether installed, multi-account still acts on a tether turn. **VERIFIED**

The unmanaged-provider branch of the assistant-error handler (index.ts:12899-13001) is the load-bearing code:

```ts
const managed = !!classifyProvider(provider, config.qwenProvider);       // false for "pi-claude-tether"
const isCurrentModelProvider = provider === ctx.model?.provider;
if (!managed && !isCurrentModelProvider) return;                          // ignore background noise
…
if (!managed) {
	if (isFailoverExempt(provider)) { logEvent("failover_suppressed", …); return; }   // ← the only opt-out
	if (failureKind === "transient" || failureKind === "cursor_stall") {
		retryTemporaryFailure(ctx, failedModel, errorText); return;                     // re-drives the same route
	}
	…
	if (accountLevel || failureKind === "model" || failureKind === "limit") {
		await switchToFallback(ctx, failedModel,
			`external provider … out of quota: …`, accountLevel ? config.cooldownMs : …,
			{ scope: accountLevel ? "provider" : "model", waitForQuotaRecovery: failureKind === "limit" });
	}
	return;
}
```

Read plainly: with **default config** (`neverFailoverProviders: []`), when the active model is `pi-claude-tether/*` and the turn fails with an error that multi-account's `DEFAULT_LIMIT_PATTERNS` recognises, multi-account will:

1. bench the whole provider at `scope: "provider"` for `config.cooldownMs` — **6 hours** — even though tether's other four subscriptions may be perfectly healthy, because multi-account has no per-tether-account concept at all (it has exactly one tether "account": the provider itself);
2. `setModel` away to a managed account;
3. arm `waitForQuotaRecovery`.

And if the error classifies as `transient`, it re-drives the same tether route — while tether may be mid-replay on its own mechanism.

### F5 — The decisive fact: tether's accounts cannot be a rotation *destination*. **VERIFIED**

Unmanaged rotation members are enumerated from `auth.json` (`Object.entries(auth)`, index.ts:6203-6216), and rotation is what selection picks from.

`pi-claude-tether` registers with `apiKey: "unused"` through `pi.registerProvider` (tether index.ts:492) and **has no `auth.json` entry** — tether deliberately keeps credentials in CLI profiles and never touches `auth.json` (F1). `isEntryUsable(undefined)` is false (index.ts:2475).

Therefore:

> **multi-account can hop *away from* `pi-claude-tether`, but can never hop *into* it.**

Consequences, stated exactly:

- The direction *"all Claude subs exhausted → continue on Kimi"* is reachable with tether present — but only by two actors on one turn (F4).
- The direction *"all Kimi/API exhausted → continue on a Claude sub"* is **unreachable** if tether owns Claude. multi-account has no route to those five subscriptions.
- Exempting tether (`neverFailoverProviders`) removes F4's danger and also removes the only hop — leaving **two isolated pools**, which contradicts the operator's requirement.

Combining tether with multi-account therefore cannot produce one pool. It produces either a two-actor pool (unsafe) or two pools (not the requirement). Only one owner for the Claude leg satisfies both.

### F6 — Reset-signal quality is genuinely better on tether's side for Claude. **VERIFIED**

| | multi-account (Anthropic) | tether |
| --- | --- | --- |
| "Is this a limit?" | regex over error text (`DEFAULT_LIMIT_PATTERNS`) | structured CLI event `rate_limit_event` with `status: "rejected"` (`tether src/provider.ts:1262, 1321`; `src/types.ts:72`) |
| Reset time | headers → regex over body → prose → 6 h default, all capped at 6 h | the CLI's own finite `resetsAt` (unix seconds) |
| No usable reset | falls back to `cooldownMs` 6 h | **refuses to fail over** — `src/accounts.ts:374-390` treats missing/non-finite `resetsAt` as "not exhausted"; `docs/ACCOUNT-FAILOVER.md`: *"a rejected window without a usable `resetsAt` fails the turn as before rather than guessing an expiry"* |
| Window names | inferred | explicit: `five_hour`, `seven_day`, `seven_day_overage_included`, `overage` (`src/rate-limit.ts`) |
| HTTP headers available? | yes (native transport) | **no** — README:60: *"`onProviderStreamEvent` receives CLI-provenanced frames, not raw SSE, HTTP status, or HTTP headers."* |

This is real and it is the strongest argument *for* tether. It is recorded here rather than dismissed: the decision in §6 pays a genuine price on exactly this axis, and §9 states the condition under which the price becomes unbearable.

### F7 — Client identity differs, and it is the operator's call. **VERIFIED (as documented behaviour)**

- tether runs the **official Claude Code CLI** (`docs/DETAILS.md:11`: *"Subscription credentials stay in the official CLI; no API key extraction"*), and its own "Why not something else" table rejects *"Packages that reuse your Claude login and imitate Claude Code"* (`README.md`:49).
- multi-account uses Pi's native `anthropic-messages` transport with OAuth tokens, payload unmodified (index.ts:3572), and its README states plainly: *"Subscription availability is determined by the provider and the client it authorizes. If Anthropic requires its official client, use Claude Code; an API key is a separate billing choice, never an automatic substitution."*

Neither is deceptive: both document the boundary. But they are **different clients against the same subscriptions**, and the choice carries a terms/billing consequence the operator owns. It is recorded as a decision input, not decided by this document.

### F8 — Failure modes if both are installed (the concrete catalogue)

| id | Trigger | Sequence | Severity |
| --- | --- | --- | --- |
| **FM-1** | Active model `pi-claude-tether/*`; turn fails; error matches a limit pattern | tether marks sub-1 exhausted and replays on sub-2 → if that exhausts too, tether returns the CLI error → multi-account benches **`pi-claude-tether` for 6 h** (`scope:"provider"`, `cooldownMs`) and `setModel`s to Kimi → for the next 6 h **all five Claude subs are unreachable through the pool**, including four that were never touched | **high — silent, 6 h, affects healthy accounts** |
| **FM-2** | Same, but the error classifies `transient` | tether is already replaying internally; multi-account calls `retryTemporaryFailure` on the same route → **two retry drivers on one turn**, each with its own budget, neither aware of the other | medium — wasted quota, possible double tool dispatch if tether's replay guard and Pi's retry disagree |
| **FM-3** | Both enabled, same subs logged into `auth.json` **and** tether profiles | Two exhaustion ledgers, two reset clocks, no shared state (F2) → multi-account routes to a sub tether already burned (and vice versa) → 429 storm, ping-pong between `anthropic` and `pi-claude-tether`, each "fixing" the other's failure | **high — the worst outcome: looks like failover, behaves like thrash** |
| **FM-4** | Operator wants Kimi-exhausted work to continue on Claude | Impossible while tether owns Claude (F5) → task dies with "all accounts exhausted" even though five Claude subs are idle | medium — capability loss, not corruption |
| **FM-5** | Operator sets `neverFailoverProviders: ["anthropic"]` believing it protects Claude | Silently ignored (F3) — multi-account keeps rotating Anthropic | low-medium — false confidence |
| **FM-6** | `/failover` alias claimed by a future extension | One command shadows the other; the operator trains on the wrong subcommand | low — UX, detectable |

## 6. Rejected alternatives

### (i) tether for Claude + multi-account for everything else — **REJECTED**

*Why it fails the requirement:* F5. Tether's five subs are not rotation members of multi-account, so the pool is split and one direction of failover does not exist. To get the *other* direction you must let two actors share the Claude leg (F4), which is FM-1 + FM-2 + FM-3.

*What it would buy:* the best reset signal available for the Claude leg (F6), the official client identity (F7), and `neverFailoverProviders: ["pi-claude-tether"]` actually working (F3).

*Verdict:* sound engineering, wrong requirement. It is the correct fallback if §9's switch condition triggers.

### (ii) multi-account for all — **ADOPTED**

*Why it satisfies the requirement:* one owner for every leg; one cooldown ledger; one `pi.setModel` actor — which is precisely what multi-account's own README demands: *"This release does not arbitrate multiple extensions calling `pi.setModel`. Keep one automatic foreground selection owner."* With tether absent, that requirement is met by construction. Both failover directions exist (`providerPriority`, and unmanaged API-token members via `includeOtherProviders`).

*What it costs:* heuristic session-limit detection on Claude instead of tether's structured event (F6); native-transport client identity instead of the official CLI (F7).

*Why the cost is acceptable:* the quota-window signal for Claude stays structured (the `api.anthropic.com/api/oauth/usage` endpoint plus header extraction), the payload is unmodified, and the loss is confined to **session**-limit reset *timing* — which the code already bounds at 6 h and re-probes within 10 min. That is a degradation of precision on a forecast, not a correctness break; and it is the only option that delivers one pool.

### (iii) tether for Claude, no automatic failover elsewhere — **REJECTED**

Kimi and the API-token providers would have no failover at all. Fails the requirement outright.

### Variants considered and rejected

- **(iv) Both, with tether's failover OFF** (`PI_CLAUDE_TETHER_FAILOVER` unset — the default, `tether src/accounts.ts:336-359`) and tether kept purely as a manual model. Rejected as the *pooling* architecture (still two pools, F5), **but retained as an optional manual escape hatch** — see §8.3 — because with its failover off and `neverFailoverProviders: ["pi-claude-tether"]` set, tether cannot be driven by two mechanisms; it is inert unless the operator selects it.
- **(v) Same subscriptions in both credential spaces "for redundancy".** Rejected hard: FM-3. Two ledgers for one quota is strictly worse than one, and multi-account's Anthropic dedup explicitly cannot collapse them (no stable account id), so the duplicate is never detected.
- **(vi) `excludedProviders: ["anthropic"]` + tether.** Rejected: F3 shows this is the only working way to keep multi-account off Anthropic, and it removes Claude from the pool entirely. Same outcome as (i) but with more moving parts.

## 7. The exact failure mode avoided

Stated as the sequence this decision makes impossible:

> The operator has five Claude subscriptions and two Kimi subscriptions. All five Claude subs are logged into both `~/.pi/agent/auth.json` (for multi-account) and tether's CLI profiles (for tether), because "redundancy seems safer". A turn runs on `pi-claude-tether/opus`. Claude's five-hour window is exhausted across the first three subs; tether replays onto sub 4, which is also exhausted; tether's tried-set is bounded, so it returns the CLI error naming the per-account reset times. multi-account's `DEFAULT_LIMIT_PATTERNS` matches `"429"` or `"usage limit"` in that text, classifies `limit`, calls `switchToFallback(..., scope: "provider", cooldownMs: 6 h)`, and benches **the entire `pi-claude-tether` provider for six hours**. Subs 4 and 5 recover in twelve minutes. For the next six hours the pool refuses them, routing everything to Kimi — whose two subscriptions are also in multi-account's ledger, sharing nothing with tether's, so multi-account believes Kimi sub 1 is free forty minutes after tether's unrelated replay already burned it. The operator sees a session that "fails over constantly" and blames the subscriptions.

Two mechanisms, one quota, two ledgers, one 6-hour blanket cooldown produced from a failure that one of the five accounts had already survived. **This decision avoids it by construction: one mechanism, one ledger, per-account cooldown, no blanket provider bench.**

## 8. Required configuration if the decision is adopted

Not applied by this document (§11.4.293 — record, don't install).

### 8.1 `~/.pi/agent/provider-failover.json`

```jsonc
{
  "enabled": true,
  "autoDiscover": true,
  "includeOtherProviders": true,          // pool the existing API-token providers (index.ts:1713)
  "maxAccountsPerProvider": 10,           // 5 Claude + 2 Kimi fit
  "providerOrder": ["anthropic", "kimi-coding", "openai-codex", "qwen", "ollama", "cursor"],
  "providerPriority": ["anthropic", "kimi-coding"],   // then any unmanaged groups, in owned order
  "autoContinue": true,
  "resumeAfterAllAccountsRecover": true,
  "debugLog": true                        // /multi-account log — the black box for any future dispute
}
```

`providerOrder` is typed `ProviderFamily[]` (index.ts:430) and accepts **only the seven managed families**. Existing API-token providers must be ordered through `providerPriority` (index.ts:433-440), which accepts arbitrary group ids. Using `providerOrder` for them silently drops the entry.

### 8.2 Accounts

- Five Claude subs: `/login` → *Anthropic (Claude Pro/Max)*, once per subscription, choosing `anthropic`, then `anthropic-account-2` … `anthropic-account-5`.
- Two Kimi subs: `/login` → Kimi For Coding, `kimi-coding` then `kimi-coding-account-2`.
- API-token providers: already in `auth.json`; nothing to do.
- **Do not** log the same subscription into both spaces (FM-3).

### 8.3 `neverFailoverProviders` — enumerate, never guess

The seam exists for *unmanaged* providers whose own extension owns retries. This host currently runs several provider-owning extensions plus an explicit retry owner:

```text
pi-error-retry, pi-free, pi-opencode-free, pi-lmstudio, pi-zero,
fcm-pi, free-pi-cli        (docs/multi_subscription/EXTENSION_INVENTORY.tsv)
```

`neverFailoverProviders` matches **provider ids**, not package names, and the ids those packages register are **UNCONFIRMED** here. Enumerate them from the live registry:

```bash
/multi-account status        # rotation + unmanaged members
/multi-account accounts      # every configured slot
python3 -c "import json;print(sorted(json.load(open('$HOME/.pi/agent/auth.json'))))"
```

then list exactly those whose owning extension drives its own retries. If tether is ever installed for manual use, add `"pi-claude-tether"` — that one line is both necessary and sufficient, because F3 guarantees it is honoured for an unmanaged provider.

### 8.4 Do not set

`neverFailoverProviders: ["anthropic"]` — silently ignored (F3), and believing it works is FM-5.

## 9. Pre-agreed switch condition — when to revisit tether

This decision is deliberately falsifiable. Reopen it, and migrate Claude to tether, when **any** of the following is established by captured evidence rather than report:

1. Anthropic rejects or degrades Pi's native-transport subscription use for the operator's plans (F7) — i.e. multi-account's Anthropic leg fails authentication or is refused in a way an API key is not.
2. multi-account's Claude session-limit precision proves materially harmful in practice: repeated 6-hour blanket or mis-parsed cooldowns on `anthropic` accounts observed in `provider-failover-debug.log` with a healthy account available.
3. The operator re-prioritises per-leg signal quality (F6) over cross-leg pooling.

**Migration recipe (written now, so it is not improvised later):** log the five subs into tether profiles; `excludedProviders: ["anthropic", "anthropic-account-2"…"anthropic-account-5"]` so multi-account drops them from the pool; set tether's `/claude-accounts failover on`; accept that the Claude leg becomes its own pool and that Kimi→Claude failover will not exist (F5).

## 10. UNCONFIRMED register (never asserted above)

1. Whether an **all-accounts-exhausted tether error text** matches multi-account's `DEFAULT_LIMIT_PATTERNS`. `"weekly limit"` / `"session limit"` are **not** in the list; `"429"`, `"usage limit"`, `"quota"` are. WM-1's trigger depends on the concrete string. Not testable without installing both (§11.4.5 — not claimed).
2. Whether Anthropic subscription-OAuth 429s on Pi's native transport carry `retry-after` / ratelimit headers. Determines how often F6's layer 2 applies instead of layer 3/4.
3. The **provider ids** registered by `pi-free`, `pi-opencode-free`, `pi-lmstudio`, `pi-zero`, `fcm-pi`, `free-pi-cli`, and whether any drives its own retry loop. Required input for §8.3.
4. Whether `pi-claude-tether` could ever become a rotation destination via a synthetic `auth.json` entry. No supported path is visible in either package; asserting it would be a bluff, so it is left as an open question rather than a claim.
5. Live behaviour of anything on this host: no installation was performed, no provider contacted, no credential read.
6. Whether multi-account's Kimi `trackedKimiStream` wrapper and a future Kimi provider change interact — depends on host version.
7. `docs/multi_subscription/EXTENSION_INVENTORY.tsv` is currently **untracked** in git (`?? docs/multi_subscription/`); its content was used as inventory evidence, not as an authority.

## 11. Reproduce this audit

```bash
mkdir -p /tmp/pma-probe /tmp/tether-probe
cd /tmp/pma-probe    && npm pack pi-multi-account@1.29.0  && tar xzf pi-multi-account-1.29.0.tgz
cd /tmp/tether-probe && npm pack pi-claude-tether@0.13.3  && tar xzf pi-claude-tether-0.13.3.tgz

# F3 — the exemption asymmetry
grep -n -A4 'function isFailoverExempt' /tmp/pma-probe/package/index.ts
# F1 — disjoint provider ids, no setModel in tether
grep -n 'PROVIDER_ID =' /tmp/tether-probe/package/index.ts
grep -rn 'setModel\|auth\.json' /tmp/tether-probe/package/index.ts /tmp/tether-probe/package/src/*.ts
# F4 — multi-account acts on an unmanaged active provider
sed -n '12899,13001p' /tmp/pma-probe/package/index.ts
# F5 — rotation membership requires an auth.json entry
sed -n '6195,6216p' /tmp/pma-probe/package/index.ts
# F6 — structured signal vs error text
grep -n 'DEFAULT_LIMIT_PATTERNS' /tmp/pma-probe/package/index.ts
grep -n 'rate_limit_event' /tmp/tether-probe/package/src/provider.ts
# F2 — disjoint credential spaces
grep -n 'AUTH_PATH =' /tmp/pma-probe/package/index.ts
grep -n 'PI_CLAUDE_TETHER_ACCOUNTS\|accounts/N/claude-config' /tmp/tether-probe/package/docs/DETAILS.md
```

## 12. Boundaries — what this document does not claim

- It does not claim `pi-multi-account` is better engineered than `pi-claude-tether`. On the Claude leg and on reset-signal quality, tether is the more precise mechanism (F6), and this document says so.
- It does not claim the adopted architecture is risk-free. §9 names the three conditions under which it should be reversed, and §10 names what was not verified.
- It does not claim multi-account's Anthropic leg is authorized for Anthropic subscriptions. That is operator-owned (F7).
- It does not translate into a §11.4.65 export set. `UNIFIED_FAILOVER_DECISION.md` is a decision record under `docs/multi_subscription/`, not one of the §11.4.60 composite-sync classes; regeneration of HTML/PDF siblings, if required by a wider export policy, is owed follow-up work, not claimed here.
- It installed nothing, changed no host state, and staged nothing.

## 13. CORRECTION — my own falsification was wrong (2026-12-08)

I previously reported that the operator's draft guide was WRONG about failover being a
`/claude-accounts` menu toggle and that the real route was only `PI_CLAUDE_TETHER_FAILOVER=1`.
**That falsification was itself false.** Verified against package source:

- `src/accounts.ts:14-16` — failover is OFF unless enabled in the settings FILE (`failover: true`,
  set with `/claude-accounts failover on`) **or**, per process, by `PI_CLAUDE_TETHER_FAILOVER`.
  A recognised variable **overrides** the file.
- `src/accounts.ts:341-357` — env `1|true|yes` on, `0|false|no` off, any other value ignored with a
  notice and falls through to the file.
- `src/account-command.ts:277-291` — `/claude-accounts failover on` persists it to the file.

**The operator's toggle claim was CORRECT.** The stale line `docs/ACCOUNT-FAILOVER.md:3` ("OFF unless
`PI_CLAUDE_TETHER_FAILOVER=1`") is the self-contradicting document — it never mentions
`/claude-accounts failover`, while `README.md:30` and `docs/DETAILS.md:63,85` document the toggle as
the primary route. I based a falsification on the stale doc instead of reading the code.

This is recorded, not quietly edited, because I asserted it to the operator and acted on it.

**Does the architecture decision change?** No. The reason to prefer `pi-multi-account` as the single
failover owner is that `pi-claude-tether` registers its own Anthropic provider — two owners of one
Anthropic turn. That code fact is independent of the toggle question and stands.

**What does change:** had tether been chosen, `/claude-accounts failover on` is a valid and persisted
route, and the env var is an override, not the only switch.
