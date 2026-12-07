# Pay-as-you-go default-tier remediation — `CM-PAYG-DEFAULT-CHEAP-TIER` (§11.4.301)

**Revision:** 4
**Last modified:** 2026-12-07T12:49:14Z

## 1. Purpose and scope

`scripts/gates/cm_payg_default_cheap_tier.sh` reports which provider aliases on this host default to a
model tier §11.4.301 does not permit without an explicit opt-in.

Per **§11.4.301(G)** the gate PRINTS the remediation and the **operator applies it**: the gate is
read-only, and this document records **no** live-config edit performed by an agent. Nothing here
changes a provider record (`~/.local/share/claude-multi-account/providers/*.env`), an API key, or a
task definition. The only files this revision changed are the allowlist and this document.

Every finding has exactly one of two dispositions, and this document decides each one explicitly:

1. **(a) REGISTERED EXCEPTION** — the alias's own endpoint proves there is **no metered per-call
   charge**, so an expensive default costs nothing extra. Registered in
   `scripts/gates/payg_expensive_default_allowlist.tsv` with a written reason citing the endpoint and
   the guide section. §4.
2. **(b) OPERATOR ACTION** — the alias is metered pay-as-you-go, or cannot be tiered at all, so the
   cost finding is real and only the operator can change the live record. §5.

A **`fable`** default has neither route: §11.4.209 and §11.4.231 forbid `fable` as a dispatch tier
outright, so neither the opt-in flag nor the allowlist can excuse it (§5.1).

## 2. Where the evidence comes from

| Source | Rule |
| --- | --- |
| Tier vocabulary (`scripts/lib/model_cost_policy.sh`) | the id says its tier (`-flash`, `-pro`, `-mini`, …, `turbo`, `haiku`, `nano`) or carries a GGUF quantisation marker / absolute path and is therefore an on-host model with no metered cost |
| Documented price table (in the gate) | the id names only a family and generation (`glm-5.2`, `kimi-k2.7-code`); tiered from its **published** per-token price |
| **The alias's own `CMA_PROVIDER_BASE_URL`** (added this revision) | a **plan-only** endpoint (`…/coding/v1`, `…/coding/paas/v4`) or a **loopback** endpoint decides *how the alias is billed* — flat-fee plan, or a model served on this host — which is a different question from the model's retail list price |

The price reference is the cheap tier **`deepseek-v4-flash`**, published at **$0.09/M prompt and
$0.18/M completion**. A model reads as EXPENSIVE when **either** figure exceeds that reference (the
conservative reading, since a coding agent's spend is dominated by completion tokens). Prices come
from `openrouter.ai/api/v1/models`, fetched **2026-12-07**, which publishes per-token pricing for the
**model identity**.

> **Honest limits (§11.4.6).** (a) A published price decides the *model's* retail tier, not what this
> host's endpoint charges — which is exactly why the base-URL evidence in row 3 of the table exists.
> (b) The price reference is deliberately the anchor's own cheap exemplar, and it is a LOW bar: most
> commercial models, including several named `flash`/`mini`, price above it (§5.4). (c) Where a model
> id is absent from the price source it stays UNDECIDED — absence of a price is not evidence of a low
> one. (d) **The vocabulary takes precedence over the price table** by design: an id the vocabulary
> reads cheap clears the gate even when its published price is above the reference (e.g.
> `qwen3.6-flash` at $0.1875/$1.1250, `claude-haiku-4-5` at $1.00/$5.00). Where a prescribed
> replacement in §5 is in that class, its published price is stated next to the command so the
> operator chooses with the number in front of them.

## 3. Measured state

Revision 2 of this document recorded 33 violations / 12 unclassified and registered nothing. This
revision decides every one of them. Both measurements, verbatim from the gate:

**Before (Revision 2, unchanged allowlist):**

```
VERDICT: FAIL (CM-PAYG-DEFAULT-CHEAP-TIER)
CLEAN: 22 cheap-by-default · REGISTERED-EXCEPTION: 3 · OPT-IN-PERMITTED: 0 · UNCLASSIFIED: 12 · VIOLATIONS: 33
PRICE-EVIDENCE: 18 alias(es) tiered from documented per-token prices (openrouter.ai/api/v1/models, fetched 2026-12-07), not from the tier vocabulary
```

**After (Revision 3, seven rows registered — §4.4):**

```
VERDICT: FAIL (CM-PAYG-DEFAULT-CHEAP-TIER)
CLEAN: 22 cheap-by-default · REGISTERED-EXCEPTION: 10 · OPT-IN-PERMITTED: 0 · UNCLASSIFIED: 6 · VIOLATIONS: 32
PRICE-EVIDENCE: 18 alias(es) tiered from documented per-token prices (openrouter.ai/api/v1/models, fetched 2026-12-07), not from the tier vocabulary
```

**The verdict is still FAIL, and that is the honest outcome.** Seven aliases were cleared by evidence;
the remaining **38** (32 violations + 6 untierable) are metered pay-as-you-go or genuinely undecidable,
so **only the operator can clear them**. Registering them here would be the exact false-green §11.4.301
and §6 of this document exist to prevent.

| Class | Rev 2 | Rev 3 | Disposition |
| --- | --- | --- | --- |
| Proven expensive or forbidden | 33 | 32 | 1 registered (§4.4), 32 operator (§5.1–§5.3) |
| Untierable (`UNCLASSIFIED`) | 12 | 6 | 6 registered (§4.1–§4.3), 6 operator (§5.5) |
| Registered exception | 3 | 10 | — |
| Cheap by default | 22 | 22 | compliant |

The paired mutation test still passes unchanged, so the seven rows did not weaken the gate's own
discrimination: `PASS 35 · FAIL 0` (`scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh`).

## 4. Registered exceptions — 7 rows, each with its endpoint evidence

Reasons are stored in `scripts/gates/payg_expensive_default_allowlist.tsv`. The evidence column is the
decisive fact: for every row the alias's **own target endpoint** is a plan-only or loopback endpoint,
so a per-call metered charge does not exist. **No row rests on the shape of a model name.**

### 4.1 The Kimi coding-plan family (5 rows)

`docs/Provider_Aliases_User_Guide.md` §12 opens with **"Kimi Code — OAuth subscription (kc-for-coding,
kc-k3, kc-k2p7, kc-for-coding-highspeed)"** and states *"No API key is required; the OAuth session in
`~/.kimi-code/credentials/` is used"*. Measured on this host: that credentials directory exists and
holds a session file, and every alias in the family targets the **plan-only** `/coding/v1` endpoint:

| Alias | `CMA_PROVIDER_BASE_URL` | Default model | Prior state |
| --- | --- | --- | --- |
| `kc-for-coding` | `https://api.kimi.com/coding/v1` | `kimi-for-coding` | UNCLASSIFIED |
| `kc-for-coding2` | `https://api.kimi.com/coding/v1` | `k3-256k` | UNCLASSIFIED |
| `kimi-code-plan-cn3` | `https://api.kimi.com/coding/v1` | `kimi-for-coding` | UNCLASSIFIED |
| `kimi-code-plan-global` | `https://api.kimi.ai/coding/v1` | `kimi-for-coding` | UNCLASSIFIED |
| `kimi-code-plan-global2` | `https://api.kimi.ai/coding/v1` | `k3` | UNCLASSIFIED |

These ids are subscription **SKUs**, which is precisely why no per-token price exists to tier them —
the gate's UNCLASSIFIED verdict is correct about the price and wrong about the billing model. Three
siblings (`kimi-code-plan-cn`, `-cn2`, `-global3`) were already registered on the same basis, so this
revision makes the family consistent rather than extending the logic.

> **Bounded, honestly.** The same guide section notes *"an OAuth subscription wins over `KIMI_API_KEY`
> / `ApiKey_Kimi` records for `kc-for-coding`; the API keys remain the fallback on a host **without the
> OAuth session**"* — on such a host the alias would bill the metered key instead. The session is
> present on this host (measured), which is what makes the row true here. **Delete these rows on any
> host without the Kimi OAuth session.**

### 4.2 Z.AI Coding Plan (1 row)

| Alias | `CMA_PROVIDER_BASE_URL` | Default model | Prior state |
| --- | --- | --- | --- |
| `zai-coding-plan` | `https://api.z.ai/api/coding/paas/v4` | `glm-5.2` | **expensive** ($0.0070/$5.8000 per M) |

`docs/Provider_Aliases_User_Guide.md` §12 documents the Coding Max-Yearly plan as a dedicated
plan-only endpoint that includes **"Free access"** to `glm-5.2`, and states **"All models are free on
the Coding Max-Yearly Plan"** — `glm-4.7` (the fast tier) included. Two consequences: the strong
default costs nothing metered per call, and a cheap default would save **nothing** while forfeiting the
capability the operator already paid for. The plan-endpoint evidence is corroborated independently by
`submodules/claude_toolkit/docs/research/credit_detection_20260720/BRIEF.md` §3, which records that
the coding-plan key **only works** on `/api/anthropic` or `/api/coding/paas/v4` and returns `1113` on
the pay-as-you-go endpoint — i.e. the key *is* a plan credential.

### 4.3 An on-host model (1 row)

| Alias | `CMA_PROVIDER_BASE_URL` | Default model | Prior state |
| --- | --- | --- | --- |
| `helixagent` | `http://127.0.0.1:7061/v1` | `helixagent-llm` | UNCLASSIFIED |

`docs/Provider_Aliases_User_Guide.md` §12 ("HelixAgent — local single-GPU model") documents this as a
**local** podman HelixLLM container serving Qwen3-Coder-30B **on this host's own GPU**. There is no
per-token provider charge at all; the gate leaves it UNCLASSIFIED only because the id
`helixagent-llm` carries neither an absolute path nor a GGUF marker — the two forms
`model_cost_policy.sh` accepts as proof of local weights. The row records that, and it is scoped:
**delete it if that endpoint is ever repointed at a metered upstream.**

### 4.4 What was deliberately NOT registered

- **Every metered pay-as-you-go alias** (§5). An API key billed per token against a wallet is exactly
  the case §11.4.301 governs; an allowlist row would convert a real cost finding into a PASS-bluff.
- **`llmctl-vision` and `opencode-zen1`** — their default is `fable`, which the gate rejects *before*
  the allowlist is consulted. There is no row that can lawfully excuse them.
- **`opencode` / `big-pickle`** — genuinely `$0` on Zen's free tier today
  (`docs/Provider_Aliases_User_Guide.md` §12 records `cost=$0` verified live), but the same section
  says the free models are *"available for a limited time"*. A permanent allowlist row would silently
  permit a paid model the day that window closes, so this is an operator action with a **non-lossy**
  fix instead (§5.3), not a row. The guide also records that `big-pickle` was observed to **be**
  `deepseek-v4-flash` behind the scenes — which is exactly the id its own fast slot already names.

## 5. Operator actions — 38 aliases

**How to apply a model change (§11.4.301(G)).** Two records matter, and an operator who changes only
the first will see the value revert:

1. the **live record** — `~/.local/share/claude-multi-account/providers/<alias>.env`, immediate effect;
2. the **pin** — `submodules/claude_toolkit/scripts/providers/overrides.json`, which
   `claude-providers sync` regenerates the `.env` from (`docs/Provider_Aliases_User_Guide.md` §6: a
   `strong_model` pin "overrides the credit-aware tier choice"). **An `.env`-only edit is lost at the
   next sync for any pinned alias**; for an alias with no pin, a later sync may re-derive the model
   from the catalog instead.

Every command below writes only `CMA_PROVIDER_MODEL` in the live record. Run the whole block for a
group, then re-run the gate (§9). Nothing here is applied by an agent.

### 5.1 `fable` defaults — unconditional, no allowlist route (2)

| Alias | Current | Finding |
| --- | --- | --- |
| `llmctl-vision` | `claude-fable-5-2` | Local llmctl profile carrying an **Anthropic model name** where a local GGUF path belongs — its three sibling profiles all name absolute `.gguf` paths. This is also an §11.4.182 model-identity defect: a local profile advertising a forbidden hosted dispatch tier. |
| `opencode-zen1` | `claude-fable-5` | Zen **paid** model (metered). Its own fast slot already names a cheap id. |

```bash
# llmctl-vision — point the profile at the local vision GGUF, exactly as llmctl-vision-pro does
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='/home/milosvasic/.local/share/llmctl/models/vision-pro/gemma-3-12b-it-Q4_K_M.gguf'|" \
  "$HOME/.local/share/claude-multi-account/providers/llmctl-vision.env"
sed -i "s|^CMA_PROVIDER_FAST_MODEL=.*|CMA_PROVIDER_FAST_MODEL='/home/milosvasic/.local/share/llmctl/models/vision-pro/gemma-3-12b-it-Q4_K_M.gguf'|" \
  "$HOME/.local/share/claude-multi-account/providers/llmctl-vision.env"

# opencode-zen1 — claude-fable-5 -> deepseek-v4-flash ($0.09/$0.18 per M, the cheap reference)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode-zen1.env"
```

> `llmctl-vision` must then pass the §11.4.277 known-answer Vision validation before any
> decision-bearing use — a local vision model is *cheap*, which says nothing about whether it *sees*.

### 5.2 Proven-expensive on a metered provider — 30 aliases

**5.2.1 The alias's own fast slot is already a price-confirmed cheap tier (6).** Minimal fix: the value
the alias already records as its cheap tier.

```bash
# hyper  / hyper1  (hyper.charm.land)
for a in hyper hyper1; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
# opencode-go1  (opencode.ai/zen/go)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode-go1.env"
# upstage  solar-pro4 -> solar-mini  ($0.0100/$0.0400 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='solar-mini'|" \
  "$HOME/.local/share/claude-multi-account/providers/upstage.env"
# tokenrouter  anthropic/claude-opus-5 -> deepseek/deepseek-v4.1-flash  ($0.0503/$0.4800 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek/deepseek-v4.1-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/tokenrouter.env"
# tokenrouter-reasoning  anthropic/claude-sonnet-5 -> google/gemini-3.5-flash  ($1.5000/$9.0000 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='google/gemini-3.5-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/tokenrouter-reasoning.env"
```

| Alias | Current default | Replacement | Replacement price (prompt/completion per M) |
| --- | --- | --- | --- |
| `hyper` | `deepseek-v4-pro` | `deepseek-v4-flash` | $0.0900 / $0.1800 ✔ at the reference |
| `hyper1` | `deepseek-v4-pro` | `deepseek-v4-flash` | $0.0900 / $0.1800 ✔ at the reference |
| `opencode-go1` | `deepseek-v4-pro` | `deepseek-v4-flash` | $0.0900 / $0.1800 ✔ at the reference |
| `upstage` | `solar-pro4` | `solar-mini` | $0.0100 / $0.0400 ✔ below the reference |
| `tokenrouter` | `anthropic/claude-opus-5` | `deepseek/deepseek-v4.1-flash` | $0.0503 / $0.4800 — prompt below; **completion above** the reference |
| `tokenrouter-reasoning` | `anthropic/claude-sonnet-5` | `google/gemini-3.5-flash` | $1.5000 / $9.0000 — **above** the reference; clears the gate because the vocabulary reads `flash`, a much smaller saving than the model name suggests |

**5.2.2 A served, cheap id the gate can tier (13).** The recorded fast model is not usable here (it is
untierable or itself expensive — see §5.4), so the command names a *different* id that the provider is
evidenced to serve. (The two aliases that are *untierable* rather than proven-expensive relative to
this group's endpoint — `nvidia3`, `nvidia4` — are commanded in §5.5, not here.)

```bash
# Chutes (llm.chutes.ai) — google/gemma-4-31B-turbo-TEE is in the documented Chutes model table;
# a real served id whose "turbo" the vocabulary reads cheap.
for a in chutes chutes1 chutes2 chutes4 chutes5; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='google/gemma-4-31B-turbo-TEE'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
# hyper3 / hyper4 / hyper5 — same endpoint as hyper, which already serves deepseek-v4-flash.
#   (Do NOT copy their own fast model: gemma-4-26b-a4b-it is untierable, qwen3.7-plus and
#    kimi-k2.6 are undecidable, so copying them moves the finding without clearing it.)
for a in hyper3 hyper4 hyper5; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
# nvidia (integrate.api.nvidia.com) — NVIDIA's own 30B nano variant, the tier overrides.json pins
# as nvidia's fast model.
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='nvidia/nemotron-3-nano-omni-30b-a3b-reasoning'|" \
  "$HOME/.local/share/claude-multi-account/providers/nvidia.env"
# opencode-go2 / opencode-go5 — same endpoint as opencode-go1, which already serves deepseek-v4-flash.
for a in opencode-go2 opencode-go5; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
# tokenrouter-code / tokenrouter-long — same endpoint as tokenrouter, which serves the flash id.
for a in tokenrouter-code tokenrouter-long; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek/deepseek-v4.1-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
```

| Alias | Current default | Replacement | Why that id |
| --- | --- | --- | --- |
| `chutes`, `chutes1`, `chutes4`, `chutes5` | GLM-5.2-TEE / DeepSeek-V3.2-TEE / Kimi-K2.6-TEE | `google/gemma-4-31B-turbo-TEE` | documented in the Chutes model table (131K context); `turbo` → cheap |
| `chutes2` | `Qwen/Qwen3.5-397B-A17B-TEE` | `google/gemma-4-31B-turbo-TEE` | identical to its own recorded fast model |
| `hyper3` | `kimi-k2.7-code` ($0.63/$3.50) | `deepseek-v4-flash` | `hyper.charm.land` serves it (hyper/hyper1 fast) |
| `hyper4` | `qwen3.7-max` | `deepseek-v4-flash` | its own fast `qwen3.7-plus` is expensive ($0.32/$1.28) |
| `hyper5` | `glm-5.1` ($1.40/$4.40) | `deepseek-v4-flash` | its own fast `kimi-k2.6` is undecidable |
| `nvidia` | `nvidia/nemotron-3.5-super-vl-120b-a12b` | `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` | the `fast_model` `overrides.json` pins for `nvidia` |
| `opencode-go2` | `glm-5` ($1.00/$3.20) | `deepseek-v4-flash` | `opencode.ai/zen/go` serves it (opencode-go1 fast) |
| `opencode-go5` | `deepseek-v4-pro` | `deepseek-v4-flash` | its own fast `qwen-3.7` is undecidable |
| `tokenrouter-code` | `moonshotai/kimi-k2.7-code` | `deepseek/deepseek-v4.1-flash` | its own fast `qwen/qwen3-coder-next` is undecidable |
| `tokenrouter-long` | `z-ai/glm-5.3` ($0.0697/$1.40) | `deepseek/deepseek-v4.1-flash` | its own fast `nemotron-3-super-120b` is expensive |

**5.2.3 Vocabulary-cheap, price above the reference (7) — a genuine but PARTIAL saving, stated as such.**
Each replacement clears the gate because the tier vocabulary reads it cheap; only `mimo-v2-flash` and
the two `zen` Claude ids are meaningfully below their current default, and the price is printed next to
each so the choice is made with the number in front of it (§2 limit (d)).

```bash
# inference  glm-5.2 -> gpt-4.1-nano  ($0.1000/$0.4000 per M; above the reference, far below glm-5.2)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='gpt-4.1-nano'|" \
  "$HOME/.local/share/claude-multi-account/providers/inference.env"
# hyper2  glm-5.2 -> qwen3.6-flash  ($0.1875/$1.1250 per M — its own recorded fast model)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='qwen3.6-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/hyper2.env"
# xiaomi  mimo-v2.5-pro -> mimo-v2-flash  (documented as MiMo's "Cheapest tier", 256K context)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='mimo-v2-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/xiaomi.env"
# opencode-zen2  claude-opus-5 -> deepseek-v4-flash (the genuine price floor on this endpoint)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode-zen2.env"
# opencode-zen3 / opencode-zen4 / opencode-zen5
for a in opencode-zen3 opencode-zen4 opencode-zen5; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
```

> If the operator wants to **keep a Claude tier** on `opencode-zen2`, `claude-haiku-4-5` also clears
> the gate (`haiku` → cheap) at **$1.00/$5.00 per M** — 10× the reference on completion. The `flash`
> id is the cheaper answer; `haiku` is the capability-preserving one. Both are genuine; the table above
> states the number rather than deciding it.

**5.2.4 No evidenced cheap id on that provider (4) — operator judgement.** For these the recorded fast
model is untierable, the provider's catalog is not documented in-tree, and the default IS the fast
model, so the gate's own suggestion ("set it to the fast tier") is a **no-op**. An id may only be
prescribed once it is known to be both *served* and *tierable*:

| Alias | Current default | Recorded fast | Why no command is given |
| --- | --- | --- | --- |
| `poe` | `google/gemma-4-31b` ($0.20/$0.40) | **`google/gemma-4-31b` — identical** | strong == fast, so the gate's suggested fix changes nothing; Poe's 382-model catalog is not enumerated in-tree |
| `tencent-tokenhub` | `hy3` ($0.132/$0.528) | **`hy3` — identical** | same no-op; no tierable Tencent id is documented in-tree |
| `siliconflow` | `zai-org/GLM-5.2` ($0.0070/$5.80) | `openai/gpt-oss-20b` — untierable | the fast id carries no tier word, so copying it leaves the alias UNCLASSIFIED |
| `novita-ai` | `deepseek/deepseek-v3.2` ($0.28/$0.42) | `qwen/qwen3.6-27b` — untierable | same |

Procedure for these four: choose a model the provider serves whose id carries a tier word
(`flash`/`mini`/`nano`/`turbo`/`haiku`), set it with the same `sed` form, then run
`claude-providers verify <alias>` and §9. If no such id exists, the honest state is a FAIL until the
operator either accepts the cost via `HELIX_ALLOW_EXPENSIVE_MODELS=1` (a deliberate, temporary,
host-wide opt-in — §8) or records an exception under the file's own rules.

### 5.3 The three resolvable UNCLASSIFIED (`opencode`, `opencode-go3`, `opencode-go4`)

```bash
# opencode  big-pickle -> deepseek-v4-flash-free  (Zen's documented $0 free model; the guide records
# that big-pickle was observed to BE deepseek-v4-flash, so this is not a capability change)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash-free'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode.env"
# opencode-go3 (kimi-k2) / opencode-go4 (qwen-3.7) — same endpoint as opencode-go1
for a in opencode-go3 opencode-go4; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
```

### 5.4 Do NOT simply copy the recorded fast model (measured, 9+ alias)

The fast slot reads cheap to the **vocabulary** but is not necessarily cheap by **price**; copying it
moves the finding rather than clearing it in substance:

| Recorded fast id | Published price (per M) | vs reference ($0.09/$0.18) |
| --- | --- | --- |
| `qwen3.6-flash` | $0.1875 / $1.1250 | above |
| `gpt-4.1-nano` | $0.1000 / $0.4000 | above |
| `claude-haiku-4-5` | $1.0000 / $5.0000 | above |
| `gemini-3.6-flash` | $0.7500 / $3.7500 | above |
| `gpt-5.4-mini` | $0.7500 / $4.5000 | above |
| `gemini-3-flash` | $0.5000 / $3.0000 | above |
| `deepseek/deepseek-v4.1-flash` | $0.0503 / $0.4800 | prompt below, completion above |
| `google/gemini-3.5-flash` | $1.5000 / $9.0000 | above |
| `qwen3.7-plus` | $0.3200 / $1.2800 | above, and itself expensive to the vocabulary |
| `nvidia/nemotron-3-super-120b-a12b` | $0.0750 / $0.4000 | completion above, and itself expensive |

This is the concrete reason the tier vocabulary alone is not trusted for a cost decision — and it is
why §5.2/§5.3 name an explicit id per alias instead of a blanket `fast_model` copy.

### 5.5 The three remaining undecidable UNCLASSIFIED

```bash
# nvidia3 / nvidia4 — poolside/laguna-xs-2.1 in BOTH slots, an id neither source can tier. The
# endpoint is NVIDIA's own, which serves the nano tier nvidia's fast model names.
for a in nvidia3 nvidia4; do
  sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='nvidia/nemotron-3-nano-omni-30b-a3b-reasoning'|" \
    "$HOME/.local/share/claude-multi-account/providers/$a.env"
done
```

`huggingface` (`Qwen/Qwen3-Coder-480B-A35B-Instruct`) and the two NVIDIA aliases above — see §6 for the
per-id verdict. For `huggingface` no tierable id is documented in-tree: its recorded fast model
`Qwen/Qwen3-Coder-30B-A3B-Instruct` carries no tier word, and `router.huggingface.co` serves a very
large third-party catalog whose ids rarely do. Honest state: FAIL until a tierable served id is chosen
and verified with `claude-providers verify huggingface` plus §10.

## 6. The 12 `UNCLASSIFIED` ids — cheap, expensive, or undecidable, with the reason

Six were resolved to a registration (§4) or a concrete command (§5.3/§5.5); this table states the
verdict for all twelve, which is what §11.4.6 requires instead of a bare "undetermined".

| Alias | Model id | Verdict | Why |
| --- | --- | --- | --- |
| `kc-for-coding` | `kimi-for-coding` | **CHEAP in billing terms** (flat-fee plan) | plan-only `/coding/v1` endpoint, documented as the Kimi Code OAuth subscription → registered (§4.1) |
| `kc-for-coding2` | `k3-256k` | **CHEAP in billing terms** (flat-fee plan) | same endpoint; `256k` is a context window, not a cost tier → registered (§4.1) |
| `kimi-code-plan-cn3` | `kimi-for-coding` | **CHEAP in billing terms** (flat-fee plan) | same CN endpoint → registered (§4.1) |
| `kimi-code-plan-global` | `kimi-for-coding` | **CHEAP in billing terms** (flat-fee plan) | global plan endpoint → registered (§4.1) |
| `kimi-code-plan-global2` | `k3` | **CHEAP in billing terms** (flat-fee plan) | global plan endpoint, K3 family SKU → registered (§4.1) |
| `helixagent` | `helixagent-llm` | **CHEAP in reality** ($0 per call) | loopback endpoint, documented local GPU backend → registered (§4.3) |
| `opencode` | `big-pickle` | **CHEAP in reality** ($0) but time-limited | Zen free-tier model, `cost=$0` verified live; the free window is explicitly temporary, so it is an operator action (§5.3), not a permanent row |
| `huggingface` | `Qwen/Qwen3-Coder-480B-A35B-Instruct` | **EXPENSIVE by any reading, not provable** | a 480B-parameter MoE (35B active) whose own fast sibling is a 30B — large by any measure, but the exact id publishes no per-token price and a parameter count is not a price (§11.4.6) |
| `nvidia3` | `poolside/laguna-xs-2.1` | **GENUINELY UNDECIDABLE** | absent from the price source; `xs` reads as extra-small but is not a tier the vocabulary knows, and this project has already measured name-words failing as price signals (§5.4). Resolved by the §5.2.2 command. |
| `nvidia4` | `poolside/laguna-xs-2.1` | **GENUINELY UNDECIDABLE** | identical to `nvidia3`, and both slots carry the same id, so there is no cheaper tier recorded to fall back on |
| `opencode-go3` | `kimi-k2` | **EXPENSIVE by strong inference, not provable** | every *published* K2.x member is expensive (2.5 $0.50/M, 2.6 $0.95/M, 2.7-code $0.63/M prompt), but the bare `kimi-k2` resolves to no published row and inheriting a sibling's price is an inference, not a price. Resolved by the §5.3 command. |
| `opencode-go4` | `qwen-3.7` | **GENUINELY UNDECIDABLE — either answer is possible** | the Qwen 3.7 family spans cheap `flash` ($0.03/$0.13), expensive `plus` ($0.32/$1.28) and `max` ($1.475/$4.425); the bare id names no tier. Resolved by the §5.3 command. |

## 7. Contested and stale rows already in the allowlist

Surfaced, not silently changed — both are operator decisions (§11.4.6: conflicting evidence is not
disproof, and an operator's recorded intent is not an agent's to overwrite).

1. **`chutes3` is CONTESTED.** Its reason reads *"Chutes subscription quota (prepaid per-request
   allowance, not a per-token API key)"*. Two in-tree sources disagree:
   `docs/Provider_Aliases_User_Guide.md` §12 says **"Chutes is pay-per-use — the account must be
   funded … requests will return 'Quota exceeded' if the account balance is $0"**, while
   `docs/research/credit_detection_20260720/BRIEF.md` §3 says **"Chutes — daily quota comes from the
   $5+ subscription tier, not wallet balance"**. Both can be true at once (a small monthly tier grants
   a daily quota, and use beyond it draws the wallet) — under either reading the expensive model
   consumes more, so the row is NOT extended to `chutes`/`chutes1`/`chutes2`/`chutes4`/`chutes5`, which
   are operator actions (§5.2.2). **Operator decision owed:** confirm the Chutes plan in writing and
   keep the row, or delete it and remediate `chutes3` like its five siblings.
2. **`kimi-code-plan-global3` is STALE (harmless).** Its default `k3.1-pro-highspeed` already
   classifies **cheap** (`highspeed`), so the row is never consulted. Keep or delete; no behaviour
   depends on it.

## 8. Findings against the gate and the previous revision of this document

1. **The gate's remediation line can prescribe a no-op.** When `CMA_PROVIDER_FAST_MODEL` equals
   `CMA_PROVIDER_MODEL` (`poe`, `tencent-tokenhub`, and both `llmctl-*vision` slots before the fix),
   the advice reads *"set CMA_PROVIDER_MODEL to the provider fast/cheap tier (hy3)"* — pointing the
   default at itself. Classification is unaffected, so this is **not** a fix to the gate's verdicts;
   it is recorded here and §5.2.4 supplies the correct instruction instead. A gate change is left to
   the operator/owner because it alters tested operator-facing output
   (`cm_payg_default_cheap_tier_mutation_test.sh`) for no change in verdict.
2. **Revision 2 of this document named the allowlist file wrongly** —
   `scripts/gates/payg_expensive_default_cheap_tier_allowlist.tsv` does not exist; the file is
   `scripts/gates/payg_expensive_default_allowlist.tsv`. Corrected in this revision (§1, §4).

## 9. What NOT to do

- **Do not export `HELIX_ALLOW_EXPENSIVE_MODELS=1` to silence this.** It suppresses every cost finding
  on the host at once, including the `fable` ones it cannot lawfully excuse, and it records no reason.
  It is a live opt-in for a deliberate, temporary choice — not a cleanup.
- **Do not add allowlist rows for metered aliases.** The file records intent for non-metered plans;
  using it otherwise converts a real cost finding into a PASS-bluff. That is why this revision added
  seven rows and left 38 findings standing.
- **Do not weaken the gate or its price table to make it pass.** A friendlier-looking row is exactly
  the no-bluff failure §11.4.301 exists to prevent.

## 10. Verify

```bash
bash scripts/gates/cm_payg_default_cheap_tier.sh                 # Rev 3: 32 VIOLATIONS · 6 UNCLASSIFIED · 10 REGISTERED · 22 CLEAN
bash scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh  # PASS 35 · FAIL 0
```

After applying §5, re-run the first command: a clean host reports
`VERDICT: PASS (CM-PAYG-DEFAULT-CHEAP-TIER)` with `UNCLASSIFIED: 0` **and** `VIOLATIONS: 0`.
