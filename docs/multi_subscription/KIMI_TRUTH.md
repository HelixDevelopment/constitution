# Kimi multi-subscription capability — npm package ground truth

**Revision:** 1
**Last modified:** 2026-12-07T14:30:35Z

**Purpose.** Establish the operative mechanism of the Kimi multi-subscription capability: how a second Kimi
subscription is actually stored, which model ids each candidate package really exposes, and whether any of the
candidate packages duplicates or collides with the `kimi-coding` provider that is already built into the
installed Pi 1.8.0. Every claim cites `file:line` inside a published tarball or inside the installed Pi tree.
Five specific claims taken from an operator draft guide are adjudicated against the code; where the code and the
guide disagree, the code governs and the disagreement is recorded.

**Evidence base.** Four tarballs produced with `npm pack`, unpacked in a scratch directory and read; no install
was performed and no host configuration was modified.

| Package | Version | Tarball sha256 |
| --- | --- | --- |
| `pi-multi-account` | 1.29.0 | `af71e08fe54ced20bed288e7cd5347efb32646d7b09670a70f9f8748c24611b3` |
| `@zgltyq/pi-provider-kimi-code` | 0.4.1 | `eab6ce05bcf9de4d26578cee074172c38abd77d05f4c1187d939392872a44c58` |
| `pi-provider-kimi-code` | 0.6.14 | `b1e4acd6bf9d156b06dca1389f5369ac6cc9e3d97e017c891b703ee7637f80f0` |
| `pi-kimi-coder` | 1.1.1 | `b106951dd038c41abf645baa55072934f7e2b6181d22c4aff720ace235c7dc20` |

Installed host, read read-only: Pi `1.8.0` (`~/.pi/agent/install/current-version`), tree
`~/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/`. Live credential store read for its **shape
only** — no secret value is reproduced in this document.

---

## 1. Verdict summary

| # | Draft-guide claim | Verdict |
| --- | --- | --- |
| 1 | `@zgltyq/pi-provider-kimi-code` fixes a bearer-auth bug (sends `Authorization: Bearer` instead of `x-api-key`) | **VERIFIED** — but the bug is *latent* on this host and the package is what makes it reachable |
| 2 | `/login kimi-coding` stores numbered slots `kimi-coding-account-1/2` in `auth.json` | **FALSE** as stated — no `-account-1` exists; slots are created by `pi-multi-account`, not by `/login kimi-coding`. The *storage model* (separate provider keys) is correct |
| 3 | `pi-multi-account` supports Kimi failover **with 5-hour bucket parsing** | **HALF** — Kimi failover **VERIFIED**; 5-hour bucket parsing for Kimi **FALSE** (no Kimi quota endpoint exists) |
| 4 | `KIMI_API_KEY` must be unset or the subscription is bypassed | **FALSE** — stored OAuth outranks the env key in the built-in provider; the extensions make it *conditionally* relevant only when no credential resolves |
| 5 | Model ids `kimi-for-coding`, `k3`, `kimi-for-coding-highspeed`, `kimi-k2-thinking` | **MIXED/FALSE as a per-package list** — the first three belong to `@zgltyq` (and are a *subset* of the built-in); `kimi-k2-thinking` exists only in `pi-kimi-coder`. No single package exposes that list |

---

## 2. Claim 1 — the bearer-auth "fix"

### 2.1 The bug is real in the installed Pi

`pi-ai`'s Anthropic-messages transport picks the auth scheme from the **token string**, not from the credential
type:

- `pi-ai/dist/api/anthropic-messages.js:874-876`
  ```js
  function isOAuthToken(apiKey) {
      return apiKey.includes("sk-ant-oat");
  }
  ```
- `pi-ai/dist/api/anthropic-messages.js:894` — `if (apiKey && isOAuthToken(apiKey)) {` selects the Bearer client;
  every other token falls through to the `x-api-key` path.

A Kimi OAuth access token is a JWT and contains no `sk-ant-oat`, so on that transport it is sent as `x-api-key`.
Measured on this host without reproducing the value: the stored `kimi-coding` access token
`startsWith("eyJ") === true`, `includes("sk-ant-oat") === false`, three JWT segments. So the shape that triggers
the bug is exactly the shape Kimi issues.

### 2.2 The package's fix

- `zgltyq-pi-provider-kimi-code-0.4.1` `README.md:45` — section "Bug fix: OAuth tokens were sent as `x-api-key`".
- Same file `README.md:52-53` — the observed error: `401 {"type":"error",…,"message":"invalid x-api-key"}`.
- Same file `README.md:71` — the mechanism: `sk-ant-oat01-…` is detected as OAuth; "Everything else — including
  Kimi Code OAuth access tokens, which are JWTs starting with `eyJ…` — falls through to the API-key branch".
- `index.ts:858-881` — the code that fixes it:
  ```ts
  const authOverride: Record<string, string | null> | undefined =
    kimiApi === "anthropic-messages" && apiKey
      ? { "x-api-key": null, authorization: `Bearer ${apiKey}` }
      : undefined;
  ```
  The `null` value suppresses the SDK-injected header (SDK `NullableHeaders` semantics, documented at
  `README.md:92`) and `authorization` supplies the Bearer scheme.

**VERIFIED**, and the fix implements what it documents.

### 2.3 Why the claim is nonetheless misleading on this host

- The installed Pi `1.8.0` **already ships a built-in `kimi-coding` provider that never uses that transport**:
  `pi-ai/dist/providers/kimi-coding.js:1` — `import { openAICompletionsApi } from "../api/openai-completions.lazy.js";`
  and `:21` — `api: openAICompletionsApi()`. The Anthropic `isOAuthToken` branch is not on the request path at all, so the
  401 cannot occur on the default path.
- The package **creates** the condition it patches: `index.ts:42-47` defaults its wire protocol to
  `anthropic-messages` with baseUrl `https://api.kimi.com/coding`:
  ```ts
  const PROTOCOL =
    process.env.KIMI_CODE_PROTOCOL === "openai" ? "openai-completions" : "anthropic-messages";
  ```
- The package targets a **different, older Pi scope**: `README.md:7` states the fork exists "because on recent
  `@mariozechner/pi-coding-agent` / `@mariozechner/pi-ai` versions the upstream package sends Kimi OAuth tokens as
  `x-api-key`". The installed host is `@earendil-works/pi-coding-agent` 1.8.0 — a different package scope with its
  own built-in provider. The same `README.md:7` opens with "If upstream `pi-provider-kimi-code` works for you with
  OAuth login, keep using it."

**Conclusion.** The bug and the fix are both real. Installing the package to obtain the fix would be adopting a
regression in order to patch it: it routes Kimi through `anthropic-messages` (the only route with the defect) and
then repairs the header. The already-installed built-in avoids the defect by construction.

---

## 3. Claim 2 — how two Kimi subscriptions are actually stored

### 3.1 `auth.json` is a flat map of provider id → ONE credential blob

- `pi-multi-account-1.29.0` `auth-file-transaction.ts:11` — `type Auth = Record<string, AuthBlob>;`
- `auth-file-transaction.ts:14-19` — `read()` requires that shape; `atomicWrite()` (`:21-29`) writes it back as JSON.
- Pi itself resolves one credential per provider id: `pi-ai/dist/auth/resolve.js:24` —
  `const stored = await readCredential(credentials, provider.id, signal);`

There is **no array, no slot list, and no counter inside a single entry**. Multiple accounts therefore cannot live
inside one key; a second account must be a **second key whose name encodes a slot number**.

### 3.2 The slot name is manufactured by `pi-multi-account`, not by Pi and not by `/login kimi-coding`

- `index.ts:2597-2616` — `slotId()`; line 2616 is decisive:
  ```ts
  return index <= 1 ? base : `${base}-account-${index}`;
  ```
  So index 1 is the bare id `kimi-coding`; index 2 is `kimi-coding-account-2`. **There is no
  `kimi-coding-account-1`** — the base provider is slot 1 under its own name.
- `index.ts:6393-6404` — `syncRegisteredSlots()` lists `"kimi-coding"` among the OAuth families and deliberately
  provisions a *spare* slot at index ≥ 2 so the interactive `/login` picker can offer it:
  ```ts
  let spare = 2;
  while (wanted.has(spare) && spare <= config.maxAccountsPerProvider) spare++;
  if (spare <= config.maxAccountsPerProvider) wanted.add(spare);
  ```
- `index.ts:6412` — `if (index <= 1) continue; // base provider is native` — the base id is never registered as an
  alias by this code.
- `index.ts:1709` — `maxAccountsPerProvider: 10`.
- `index.ts:3154-3170` — `registerKimiSlot()`; line 3160 `if (id === KIMI_BASE) return;` re-confirms the base
  provider is left alone, and lines 3162-3169 register each slot with its own `oauth` block
  (`kimiOAuthOverride`, `index.ts:3126-3145`, `isSubscription: true`), so the numbered provider id genuinely has an
  OAuth method that `/login` can drive.

Documented surface for the same facts: `README.md:110` (`add [anthropic|openai|codex|kimi|…]` → "Print the next free
account slot to select from the interactive `/login` picker"), `README.md:111` (`remove` "drops the highest numbered
alias slot"), `README.md:130` and `README.md:187` (the literal example `kimi-coding-account-2`).

### 3.3 A slot is also published into `models.json` for extension-free children

- `index.ts:953-960` — `provisionNativeSlot()`, whose doc comment states the purpose verbatim: "Provision a
  rotation slot into Pi's OWN static provider registry (models.json) so any bare `pi -p` child resolves
  `kimi-coding-account-2/k3` or `cursor/cursor-grok-4.6` WITHOUT this extension loaded."
- `index.ts:876-884` — the `models.json` entry carries only a **non-secret placeholder** `apiKey` for a local proxy;
  "a real credential must never be copied into models.json".
- `slot-proxy-auth.ts:1-26` — while the parent-owned proxy listens, the child-facing `auth.json` entry is swapped
  for a placeholder `api_key` and the OAuth blob moves to a sidecar the parent alone reads; on stop it is written
  back. This exists because Pi's `resolveProviderAuth` "keys off the stored credential *type* first"
  (`slot-proxy-auth.ts:7`).

### 3.4 Verdict

**FALSE as stated, correct in substance.** `/login kimi-coding` on the built-in provider writes exactly one blob
under the key `kimi-coding` — which is the present state of this host. Numbered slots exist, but only as a
`pi-multi-account` construct, they start at **2**, and each is a **separate provider id** (a separate top-level
`auth.json` key plus a matching `models.json` provider), never a sub-field of one entry.

---

## 4. Claim 3 — Kimi failover and "5-hour bucket parsing"

### 4.1 Failover: VERIFIED

- `README.md:3` — the extension's first line names the covered families: "**Anthropic (Claude)**, **native OpenAI /
  ChatGPT and legacy Codex**, **Kimi For Coding**, **Cursor**, **Qwen / Alibaba**, and **Ollama**."
- `README.md:9` — "Auto-discovers every authenticated account from `~/.pi/agent/auth.json` … and builds the failover
  rotation dynamically".
- `README.md:102` — `/multi-account`, `/provider-failover`, `/failover` are aliases of one command.
- `usage.ts:133` — `if (provider === "kimi-coding" || /^kimi-coding-account-\d+$/.test(provider)) return "kimi-coding";`
  — the family classifier groups the base provider and every numbered slot together, which is what a rotation needs.
- `index.ts:7848-7870` — `trackedKimiStream()` observes the response, records `429` cooldowns
  (`cooldownFromHeaders`) and delegates to the built-in stream at line 7859
  (`kimiBootstrap.some(m => m.api === model.api) ? kimiBuiltin?.streamSimple : undefined`), i.e. a wrapper rather
  than a re-implementation.

### 4.2 "5-hour bucket parsing" for Kimi: FALSE

`usage.ts:1257-1267` is explicit, and its comment states the measurement:

```ts
if (family === "kimi-coding") {
    // Kimi For Coding is a subscription behind an API key, and it publishes no quota endpoint —
    // /usage, /quota, /me, /subscription and the Moonshot balance path all 404 against
    // api.kimi.com/coding. …
    return { provider, family: "kimi-coding", fetchedAt: Date.now(),
             credentialHash: options.credentialHash, plan: "subscription · no usage endpoint" };
}
```

There is no Kimi quota window to parse. The five-hour parser that does exist belongs to **Anthropic**, not Kimi:
`usage.ts:190` — `const primary = usageWindow(source.five_hour, 5 * 60 * 60);` inside `parseAnthropicUsageBody()`
(`usage.ts:184`), and `usage.ts:1317` warns `${provider} usage endpoint returned no 5h/7d windows` for OAuth
families that do publish them.

**Consequence.** Kimi slot rotation is driven by recorded authentication/response failures and `429` cooldown
headers, not by quota windows. A Kimi account cannot be pre-emptively drained by a quota reading, because no such
reading exists.

---

## 5. Claim 4 — must `KIMI_API_KEY` be unset?

### 5.1 Built-in provider: the env key does NOT bypass the subscription

`pi-ai/dist/auth/resolve.js:14-35` fixes the precedence, in this order:

1. `overrides.apiKey` (explicit per-call key) — `resolve.js:17`;
2. the **stored credential** from `auth.json` — `resolve.js:24`, and if `stored.type === "oauth" && provider.auth.oauth`
   it is used as OAuth (`resolve.js:26-28`);
3. only when no stored credential exists, ambient environment — `resolve.js:35-38`,
   `return provider.auth.apiKey ? resolveApiKey(requestAuthContext, provider.auth.apiKey, provider.id, undefined, signal) : undefined;`

`pi-ai/dist/env-api-keys.js:110` maps `"kimi-coding": "KIMI_API_KEY"`, so `KIMI_API_KEY` is exactly that
third-priority ambient path. The built-in provider declares both an api-key and an OAuth method
(`providers/kimi-coding.js:11-19`, with `isSubscription: true` at `:15`). This host has a stored OAuth blob for
`kimi-coding`, so branch 2 wins and `KIMI_API_KEY` is never consulted.

### 5.2 Extensions: the env key wins only when nothing else resolves

- `pi-provider-kimi-code` 0.6.14 `src/stream.ts:240-245`:
  ```ts
  export function resolveKimiApiKey(apiKey: string | undefined): string {
    if (apiKey !== undefined && KIMI_API_KEY_ENV_REFERENCES.has(apiKey)) {
      return process.env.KIMI_API_KEY?.trim() || getStoredKimiAccessToken();
    }
    return apiKey || process.env.KIMI_API_KEY || getStoredKimiAccessToken();
  }
  ```
  `apiKey` is what Pi resolved and handed in, so the env var only competes when Pi passed nothing, or when the
  string is literally `$KIMI_API_KEY` / `${KIMI_API_KEY}` (`src/stream.ts:228`), where `:242` prefers the env var.
  The comment at `src/stream.ts:230-235` says so: "Kept last so an explicit key and the environment override keep their existing precedence."
- `@zgltyq` 0.4.1 `index.ts:842` — `const initialKey = options?.apiKey || process.env.KIMI_API_KEY || "";` — the same
  ordering, `options.apiKey` first.

### 5.3 The packages' own documentation contradicts the claim

- 0.6.14 `README.md:25`, `README.md:79-82`, `README.md:202` — `KIMI_API_KEY` is documented as a **fallback** "For CI
  or key-based access", not as a conflicting switch.
- 0.6.14 `README.md:192` and `README.md:244` — the reverse direction: the OAuth-only tools "require `/login
  kimi-coding` OAuth credentials. `KIMI_API_KEY` is not used for these tools."

**Verdict FALSE.** `KIMI_API_KEY` is a fallback that is outranked by a stored OAuth credential in the built-in
provider and outranked by any Pi-resolved credential in both extensions. Leaving it set is inert here; unsetting it
is harmless hygiene, not a requirement. The claim would only hold in a state this host is not in — no stored
credential at all, or an `auth.json` whose `kimi-coding` entry is of type `api_key`.

---

## 6. Claim 5 — the real model ids

### 6.1 Built-in Pi 1.8.0 — the ground truth (6 chat models)

`pi-ai/dist/providers/kimi-coding.js:7-22` declares `id: "kimi-coding"` (`:8`), `name: "Kimi For Coding"` (`:9`),
`baseUrl: "https://api.kimi.com/coding/v1"` (`:10`), `api: openAICompletionsApi()` (`:21`), models from
`pi-ai/dist/providers/data/kimi-coding.json` (key `chat`):

| Model id | Display name | Source |
| --- | --- | --- |
| `k3` | Kimi K3 | `data/kimi-coding.json` `chat:k3` |
| `k3-256k` | Kimi K3-256K | `data/kimi-coding.json` `chat:k3-256k` |
| `k3.1-pro` | Kimi K3.1 Pro | `data/kimi-coding.json` `chat:k3.1-pro` |
| `k3.1-pro-highspeed` | Kimi K3.1 Pro Highspeed | `data/kimi-coding.json` `chat:k3.1-pro-highspeed` |
| `kimi-for-coding` | kimi-for-coding | `data/kimi-coding.json` `chat:kimi-for-coding` |
| `kimi-for-coding-highspeed` | Kimi For Coding HighSpeed | `data/kimi-coding.json` `chat:kimi-for-coding-highspeed` |

The same JSON also carries `image` and `classifier` catalogues, which are not chat models
(`pi-ai/dist/providers/kimi-coding.models.js:6-8`).

### 6.2 `@zgltyq/pi-provider-kimi-code` 0.4.1 — 4 models, a strict subset

`index.ts:1012-1051`: `k3` (`:1014`), `k3-256k` (`:1024`), `kimi-for-coding` (`:1034`),
`kimi-for-coding-highspeed` (`:1043`). Context windows 1048576 / 262144 / 262144 / 262144; `maxTokens` 32000;
`cost` all zero. It does **not** declare `k3.1-pro`, `k3.1-pro-highspeed`, `kimi-k2.6` or `kimi-k2-thinking`.

### 6.3 `pi-provider-kimi-code` 0.6.14 — discovery-driven, no fixed chat list

Provider id `kimi-coding` (`src/constants.ts:152`). Default wire protocol **openai** with `anthropic` / `responses`
opt-in: `src/constants.ts:95-100`, and the baseUrl follows the protocol — `${apiBase}/coding` for anthropic, else
`${apiBase}/coding/v1` (`src/constants.ts:131`). Chat model ids are discovered at runtime from `/v1/models`
(`src/models.ts`), so it has no declarative catalogue to quote; the two fixed ids it does export are used as
high-speed and OAuth defaults rather than an exhaustive list.

### 6.4 `pi-kimi-coder` 1.1.1 — 3 models under a DIFFERENT provider id

Provider `kimi-coder` (`extensions/index.ts:35`), `api: "openai-completions"` (`:348`), with a forced
`User-Agent: KimiCLI/1.5` header (`:352-354`): `kimi-for-coding` (`:357`), `kimi-k2.6` (`:377`),
`kimi-k2-thinking` (`:397`).

### 6.5 Where the draft guide's list came from

`kimi-for-coding`, `k3`, `kimi-for-coding-highspeed` are `@zgltyq`'s; `kimi-k2-thinking` is `pi-kimi-coder`'s. The
list is a union of two different packages' catalogues under two different provider ids, presented as one. No single
package exposes all four, and the union still omits the two newest ids the built-in already offers (`k3.1-pro`,
`k3.1-pro-highspeed`).

**Not verified:** whether `kimi-k2.6` and `kimi-k2-thinking` are still served by `api.kimi.com/coding/v1`. They are
declared by `pi-kimi-coder` and appear in no other catalogue, including Pi 1.8.0's. Establishing their live
availability would require an authenticated model call, which this audit deliberately did not make.

---

## 7. The built-in provider vs the three extensions

### 7.1 How a re-registration of `kimi-coding` is composed

- `pi-coding-agent/dist/core/model-registry.js:116-124` → `model-runtime.js:676-693` —
  `registerProvider(providerId, config)` validates against `this.builtins.get(providerId)` and merges only **defined**
  values over the previous registration:
  ```js
  const effective = { ...previous };
  for (const [key, value] of Object.entries(config)) { if (value !== undefined) effective[key] = value; }
  ```
- `model-runtime.js:156-157` — `composeProvider()` takes
  `base = nativeExtensionProviders ?? this.builtins.get(providerId)`, i.e. the built-in remains the base layer.
- `provider-composer.js:168-187` — the merge rule for models: the base catalogue is cloned, `config.baseUrl`
  overrides **provider-wide** (`:169`), then each declared model **replaces by id if it exists** and is appended
  otherwise:
  ```js
  if (existingIndex >= 0) models[existingIndex] = model; else models.push(model);
  ```

Consequences, exactly:

- A declared model takes the extension's `api` when it does not carry its own: `provider-composer.js:136` —
  `const api = definition.api ?? (type === "chat" ? config.api : undefined) ?? defaults?.api;`, written into the
  model at `:144`.
- An **undeclared** base model is never given the extension's `api`; only `baseUrl` and `compat` are adjusted
  (`provider-composer.js:168-171`).

So the composition rule, applied to `@zgltyq`, is not "the provider switches protocol" but "four models switch
protocol while two do not":

| Package | Provider id affected | Effect on the built-in `kimi-coding` |
| --- | --- | --- |
| `@zgltyq/pi-provider-kimi-code` | `kimi-coding` (`index.ts:1004`) | Overrides `baseUrl` to `https://api.kimi.com/coding` and `api` to `anthropic-messages` (`index.ts:42-47,1005-1007`); replaces 4 of the 6 models; `k3.1-pro` / `k3.1-pro-highspeed` survive but are **not** re-declared, so they keep `api: openai-completions` while inheriting the new `/coding` baseUrl (`provider-composer.js:168-171` overrides `baseUrl`/`compat` only, never `api`, for base models). **This is the only package that changes the transport of the already-authenticated provider** — and it leaves the provider split across two protocols |
| `pi-provider-kimi-code` | `kimi-coding` (`src/constants.ts:152`) | Also collides on the id. Defaults to `openai` (`src/constants.ts:95-100`), so it keeps the built-in transport; it replaces the model catalogue with API-discovered ids |
| `pi-kimi-coder` | `kimi-coder` (`extensions/index.ts:35`) | **No id collision.** A third, parallel Kimi provider alongside the built-in |
| `pi-multi-account` | `kimi-coding` **and** `kimi-coding-account-N` | Deliberately additive: `index.ts:10460-10461` re-registers the base only to install `streamSimple: trackedKimiStream` while keeping `api: kimiBootstrap[0].api` — the built-in's own api (`index.ts:4091`) — and `index.ts:4092-4108` clones the **live host catalogue** into each slot, falling back to `DEFAULT_KIMI_MODELS = ["k3","k3-256k","kimi-for-coding","kimi-for-coding-highspeed"]` (`index.ts:3102-3107`) only when the host registry yields nothing |

**Consequence of the split, stated at its evidential limit.** `@zgltyq`'s four declared models are reached on
`https://api.kimi.com/coding` with `anthropic-messages`; the two undecorated built-in models keep
`openai-completions` but inherit the same `https://api.kimi.com/coding` base regardless — the `/v1` segment that
pi-ai's own catalogue carries (`providers/kimi-coding.js:10` = `https://api.kimi.com/coding/v1`) is dropped. Whether
`api.kimi.com` accepts an OpenAI-compatible call on `/coding/chat/completions` instead of `/coding/v1/chat/completions`
is **UNVERIFIED** — no request was issued. What is verified is that the installed provider's paths would no longer
match its own catalogue.

### 7.2 Duplication verdict

- **`@zgltyq/pi-provider-kimi-code` — duplicates and downgrades the built-in.** It exists to patch a defect that
  only appears on the `anthropic-messages` route (`section 2`), and it re-points the single already-authenticated
  `kimi-coding` provider at that route. Its four model ids are a strict subset of the built-in's six
  (`section 6.2` vs `section 6.1`).
- **`pi-provider-kimi-code` — duplicates the same provider id** and replaces the built-in catalogue with
  discovery, whose coverage equals whatever `/v1/models` returns. It is the package `@zgltyq` names as its upstream
  (`README.md:7`), so installing both is a direct conflict on one id, resolved last-writer-wins by load order.
- **`pi-kimi-coder` — does not collide on the id, but is a third parallel implementation** with its own OAuth
  seeding path: `extensions/index.ts:46` (`PI_AUTH_PATH = ~/.pi/agent/auth.json`), `:89-120`
  (`seedPiAuthFromKimiCli()` writes `authData[PROVIDER_NAME] = { type: "oauth", … }` from
  `~/.kimi/credentials/kimi-code.json`). Installing it adds a second credential-seeding writer to the same file the
  built-in provider reads. Its two K2 ids are not in any other catalogue.
- **`pi-multi-account` — is the only genuinely multi-subscription package, and it composes.** It does not
  re-implement the Kimi transport (it delegates at `index.ts:7859`), does not hardcode the model list when the host
  registry is readable (`index.ts:4093-4096`), and its `usage.ts:1257-1267` correctly refuses to invent a quota for
  Kimi. It is additive to the built-in rather than a replacement of it.

### 7.3 What this host currently has

`~/.pi/agent/auth.json` holds exactly seven keys — `kimi-coding` (`type: oauth`, access + refresh present),
`fcm-kilo`, `fcm-openrouter`, `fcm-nvidia`, `fcm-groq`, `fcm-cloudflare`, `deepseek` (all `type: api_key`). There
is **no** `kimi-coding-account-*` key, `~/.pi/agent/models.json` holds **no** `kimi-coding*` provider, and no
`auth.json.backup-*` in `~/.pi/agent/` contains the string `account-`. `pi-multi-account` has therefore never
provisioned a Kimi slot on this host, and the `fcm-*` providers are hand-authored `models.json` entries, not slots.

---

## 8. What the evidence supports

1. **A second Kimi subscription requires `pi-multi-account`, not a provider extension.** The mechanism is a new
   `auth.json` key named `kimi-coding-account-2` (next free index 2..10, `index.ts:1709`), created by
   `/multi-account add kimi` and then completed in the interactive `/login` picker (`README.md:110`,
   `index.ts:6393-6403`). Nothing produces `kimi-coding-account-1`.
2. **No provider extension is needed for correctness, and one of them is actively harmful.** The built-in
   `kimi-coding` already carries the OAuth subscription flow, the OpenAI-completions transport, and the newest model
   ids (including `k3.1-pro` / `k3.1-pro-highspeed`, which no candidate package declares).
3. **The bearer bug must be fixed at the route, not by adopting a package.** If any future work routes Kimi through
   `anthropic-messages`, the `x-api-key` override is required; while Kimi stays on `openai-completions` it cannot
   occur. `pi-provider-kimi-code` 0.6.14 keeps `openai` as its default (`src/constants.ts:95-100`) and is therefore
   the safer of the two same-id packages should one ever be needed — but it still replaces the catalogue.
4. **`KIMI_API_KEY` is inert on this host** (`auth.json` has a stored OAuth blob for `kimi-coding`,
   `resolve.js:24-28` outranks the env path at `resolve.js:35-38`). It is not a switch to unset before installing
   anything, and unsetting it changes nothing while the OAuth blob is usable.
5. **Kimi failover cannot be quota-driven.** `usage.ts:1257-1267` records that `api.kimi.com/coding` answers 404 for
   `/usage`, `/quota`, `/me`, `/subscription` and the Moonshot balance path, so rotation keys off recorded failures
   and `429` cooldowns (`index.ts:7848-7870`).

---

## 9. What remains UNVERIFIED

- Whether `api.kimi.com/coding/v1` still serves `kimi-k2.6` and `kimi-k2-thinking`, declared only by
  `pi-kimi-coder` (`extensions/index.ts:377,397`). No authenticated call was made.
- Whether the `x-api-key` 401 still reproduces against the live endpoint on the installed Pi, since the built-in
  route never exercises it. The code path that would produce it is present and the token shape matches
  (`section 2.1`), but no request was issued.
- Whether `pi-multi-account`'s `kimiOAuthOverride` succeeds end-to-end for a second subscription on Pi 1.8.0 — it
  resolves `requirePiAiOauth().kimi` lazily (`index.ts:3126-3138`). Its own fallback error text
  (`index.ts:3133-3135`) says it needs a `@earendil-works/pi-ai` that exposes a Kimi OAuth flow; the installed
  package does export `kimiCodingOAuth` (`pi-ai/dist/bun-oauth.js:3`), but the export shape expected by the lazily
  required namespace was not executed.
- Whether the packages' peer/engine ranges admit Pi 1.8.0. No install was attempted, per the task constraint.

---

## 10. Reproduction

```bash
mkdir -p /tmp/kimi-truth && cd /tmp/kimi-truth
for p in pi-multi-account @zgltyq/pi-provider-kimi-code pi-provider-kimi-code pi-kimi-coder; do npm pack "$p"; done
for f in *.tgz; do mkdir -p "${f%.tgz}" && tar xzf "$f" -C "${f%.tgz}"; done
sha256sum *.tgz
```

Claim checks, each a single read:

```bash
# 1. bearer bug is real in the installed Pi
grep -n "sk-ant-oat" ~/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-ai/dist/api/anthropic-messages.js

# 2. slot naming: index<=1 is the bare provider id
grep -n "index <= 1 ? base" pi-multi-account-1.29.0/package/index.ts
grep -n "base provider is native" pi-multi-account-1.29.0/package/index.ts

# 3. Kimi has no quota endpoint
grep -n "no usage endpoint" pi-multi-account-1.29.0/package/usage.ts

# 4. auth precedence: stored credential outranks ambient env
sed -n '14,36p' ~/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-ai/dist/auth/resolve.js

# 5. real model ids of the built-in provider
node -e 'const j=require(process.env.HOME+"/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-ai/dist/providers/data/kimi-coding.json");const o=[];const r=n=>{if(Array.isArray(n))return n.forEach(r);if(n&&typeof n==="object"){if(n.id&&n.name)o.push(n.id);Object.values(n).forEach(r)}};r(j);console.log(o.join("\n"))'
```

Credential-store shape check that prints no secret:

```bash
node -e 'const a=require(process.env.HOME+"/.pi/agent/auth.json");for(const k of Object.keys(a))console.log(k, (a[k]||{}).type||"-")'
```
