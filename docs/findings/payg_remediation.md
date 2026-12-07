# Pay-as-you-go default-tier remediation — `CM-PAYG-DEFAULT-CHEAP-TIER` (§11.4.301)

**Revision:** 2
**Last modified:** 2026-12-07T12:02:50Z

## 1. Purpose and scope

`scripts/gates/cm_payg_default_cheap_tier.sh` reports that **33 of the 70 provider aliases** on this
host default to a model tier §11.4.301 does not permit without an explicit opt-in, and that **12 more**
cannot be tiered at all.

Per **§11.4.301(G)** the gate PRINTS the remediation and the **operator applies it**: the gate is
read-only, and this document records **no** live-config edit performed by an agent. Nothing here
changes a provider record, an API key, or a task definition.

Two lawful ways to clear a finding:

1. **Switch the alias to a cheap tier** — the default, and the right answer for a metered
   pay-as-you-go key. Exact commands for the price-confirmed cases are in §4.1.
2. **Register a reasoned exception** in `scripts/gates/payg_expensive_default_cheap_tier_allowlist.tsv`
   when the expensive model *is the product* — a flat-fee subscription or a prepaid quota where the
   strong model was already bought. The reason must be a written, measured justification
   (§11.4.227(A)); "it is faster" is not a reason.

A **`fable`** default has neither route: §11.4.209 and §11.4.231 forbid `fable` as a dispatch tier
outright, so neither the opt-in flag nor the allowlist can excuse it.

## 2. Where the evidence comes from

| Source | Rule |
|---|---|
| Tier vocabulary (`scripts/lib/model_cost_policy.sh`) | the id says its tier (`-flash`, `-pro`, `-mini`, …), or carries a GGUF quantisation marker and is therefore an on-host model with no metered cost |
| Documented price table (in the gate) | the id names only a family and generation (`glm-5.2`, `kimi-k2.7-code`); tiered from its **published** per-token price |

The price reference is the cheap tier **`deepseek-v4-flash`**, published at **$0.09/M prompt and
$0.18/M completion**. A model reads as EXPENSIVE when **either** figure exceeds that reference (the
conservative reading, since a coding agent's spend is dominated by completion tokens). Prices come
from `openrouter.ai/api/v1/models`, fetched **2026-12-07**, which publishes per-token pricing for the
**model identity**.

> **Honest limits (§11.4.6).** (a) A published price decides the *model's* tier, not what this
> host's endpoint charges for it — the finding still stands, because a model that is not a cheap
> tier is what §11.4.301 forbids as a default. (b) The price reference is deliberately the
> anchor's own cheap exemplar, and it is a LOW bar: most commercial models, including several
> named `flash`/`mini`, price above it (see §4.2). (c) Where a model id is absent from the price
> source it stays UNDECIDED — absence of a price is not evidence of a low one.

## 3. Measured state (2026-12-07)

| Class | Count | Meaning | Action |
|---|---|---|---|
| Proven expensive or forbidden | 33 | no exception registered, no opt-in | §4 |
| Untierable (`UNCLASSIFIED`) | 12 | neither source can decide the tier; default-deny applies | §5 |
| Cheap by default | 22 | compliant | none |
| Registered exception | 3 | reviewed, with a written reason | none |

```
VERDICT: FAIL (CM-PAYG-DEFAULT-CHEAP-TIER)
CLEAN: 22 cheap-by-default · REGISTERED-EXCEPTION: 3 · OPT-IN-PERMITTED: 0 · UNCLASSIFIED: 12 · VIOLATIONS: 33
PRICE-EVIDENCE: 18 alias(es) tiered from documented per-token prices (openrouter.ai/api/v1/models, fetched 2026-12-07), not from the tier vocabulary
```

## 4. Remediation — 33 aliases

### 4.1 Price-CONFIRMED cheap replacement available (5)

For these, the alias's own `CMA_PROVIDER_FAST_MODEL` has a published price at or below the cheap
reference, so pointing the default at it is the minimal fix. Review the block, then run it:

```bash
# hyper            deepseek-v4-pro -> deepseek-v4-flash  ($0.0900/$0.1800 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/hyper.env"
# hyper1           deepseek-v4-pro -> deepseek-v4-flash  ($0.0900/$0.1800 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/hyper1.env"
# opencode-go1     deepseek-v4-pro -> deepseek-v4-flash  ($0.0900/$0.1800 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode-go1.env"
# opencode-zen1    claude-fable-5 -> deepseek-v4-flash  ($0.0900/$0.1800 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='deepseek-v4-flash'|" \
  "$HOME/.local/share/claude-multi-account/providers/opencode-zen1.env"
# upstage          solar-pro4 -> solar-mini  ($0.0100/$0.0400 per M)
sed -i "s|^CMA_PROVIDER_MODEL=.*|CMA_PROVIDER_MODEL='solar-mini'|" \
  "$HOME/.local/share/claude-multi-account/providers/upstage.env"
```

| Alias | Current default | Tiered by | Replacement | Published price (prompt/completion per M) |
|---|---|---|---|---|
| `hyper` | `deepseek-v4-pro` | vocabulary | `deepseek-v4-flash` | `deepseek/deepseek-v4-flash` $0.0900 / $0.1800 |
| `hyper1` | `deepseek-v4-pro` | vocabulary | `deepseek-v4-flash` | `deepseek/deepseek-v4-flash` $0.0900 / $0.1800 |
| `opencode-go1` | `deepseek-v4-pro` | vocabulary | `deepseek-v4-flash` | `deepseek/deepseek-v4-flash` $0.0900 / $0.1800 |
| `opencode-zen1` | `claude-fable-5` | fable (forbidden outright) | `deepseek-v4-flash` | `deepseek/deepseek-v4-flash` $0.0900 / $0.1800 |
| `upstage` | `solar-pro4` | documented price | `solar-mini` | `upstage/solar-mini-4-5` $0.0100 / $0.0400 |

### 4.2 The recorded fast model is NOT a price-confirmed cheap tier (9)

**Do not copy `CMA_PROVIDER_FAST_MODEL` into `CMA_PROVIDER_MODEL` for these.** Its id reads cheap to
the tier vocabulary, but the published price does not confirm it — switching would move the finding,
not clear it. This is the concrete reason the vocabulary alone is not trusted for a cost decision.

| Alias | Current default | Recorded fast model | Published price (per M) | Why it is not a confirmed fix |
|---|---|---|---|---|
| `chutes2` | `Qwen/Qwen3.5-397B-A17B-TEE` | `google/gemma-4-31B-turbo-TEE` | not published | No published price found for this id — vocabulary-cheap only, unverified; Chutes bills a prepaid per-request quota (see the `chutes3` allowlist row) |
| `hyper2` | `glm-5.2` | `qwen3.6-flash` | $0.1875 / $1.1250 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `inference` | `glm-5.2` | `gpt-4.1-nano` | $0.1000 / $0.4000 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `opencode-zen2` | `claude-opus-5` | `claude-haiku-4-5` | $1.0000 / $5.0000 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `opencode-zen3` | `claude-sonnet-5` | `gemini-3.6-flash` | $0.7500 / $3.7500 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `opencode-zen4` | `gpt-5.4` | `gpt-5.4-mini` | $0.7500 / $4.5000 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `opencode-zen5` | `gemini-3.1-pro` | `gemini-3-flash` | $0.5000 / $3.0000 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `tokenrouter` | `anthropic/claude-opus-5` | `deepseek/deepseek-v4.1-flash` | $0.0503 / $0.4800 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |
| `tokenrouter-reasoning` | `anthropic/claude-sonnet-5` | `google/gemini-3.5-flash` | $1.5000 / $9.0000 | price ABOVE the cheap reference — `fast`/`mini`/`flash` in a name is not a price guarantee |

Guidance: choose a model whose **published** price you have verified, or register the reasoned
exception if the plan is prepaid. For the `chutes*` aliases the operator has already accepted
exactly that reasoning for `chutes3`; **an agent must not add those rows** — registering an
exception is the operator's judgement, and adding one unilaterally would silence a real finding.

### 4.3 No usable fast model — operator decision required (19)

| Alias | Current default | Tiered by | Recorded fast model | Fast tier |
|---|---|---|---|---|
| `chutes` | `zai-org/GLM-5.2-TEE` | documented price | `Qwen/Qwen3.6-27B-TEE` | unknown |
| `chutes1` | `deepseek-ai/DeepSeek-V3.2-TEE` | documented price | `Qwen/Qwen3-32B-TEE` | unknown |
| `chutes4` | `zai-org/GLM-5.2-TEE` | documented price | `moonshotai/Kimi-K2.5-TEE` | unknown |
| `chutes5` | `moonshotai/Kimi-K2.6-TEE` | documented price | `Qwen/Qwen3.6-27B-TEE` | unknown |
| `hyper3` | `kimi-k2.7-code` | documented price | `gemma-4-26b-a4b-it` | unknown |
| `hyper4` | `qwen3.7-max` | vocabulary | `qwen3.7-plus` | expensive |
| `hyper5` | `glm-5.1` | documented price | `kimi-k2.6` | unknown |
| `llmctl-vision` | `claude-fable-5-2` | fable (forbidden outright) | `claude-fable-5-2` | expensive |
| `novita-ai` | `deepseek/deepseek-v3.2` | documented price | `qwen/qwen3.6-27b` | unknown |
| `nvidia` | `nvidia/nemotron-3.5-super-vl-120b-a12b` | vocabulary | `stepfun-ai/step-5-preview` | unknown |
| `opencode-go2` | `glm-5` | documented price | `qwen-3.7` | unknown |
| `opencode-go5` | `deepseek-v4-pro` | vocabulary | `qwen-3.7` | unknown |
| `poe` | `google/gemma-4-31b` | documented price | `google/gemma-4-31b` | unknown |
| `siliconflow` | `zai-org/GLM-5.2` | documented price | `openai/gpt-oss-20b` | unknown |
| `tencent-tokenhub` | `hy3` | documented price | `hy3` | unknown |
| `tokenrouter-code` | `moonshotai/kimi-k2.7-code` | documented price | `qwen/qwen3-coder-next` | unknown |
| `tokenrouter-long` | `z-ai/glm-5.3` | documented price | `nvidia/nemotron-3-super-120b-a12b` | expensive |
| `xiaomi` | `mimo-v2.5-pro` | vocabulary | `mimo-v2.5` | unknown |
| `zai-coding-plan` | `glm-5.2` | documented price | `glm-4.7` | unknown |

- **`llmctl-vision`** — the default **and** the fast model are both `claude-fable-5-2`, which
  §11.4.209/§11.4.231 forbid outright. Point it at a non-`fable` vision model; a local llmctl
  profile is the natural choice, and any such model must first pass the §11.4.277 known-answer
  validation before decision-bearing use.
- **`hyper4`** — the fast model is `qwen3.7-plus`, itself expensive ($0.32/$1.28 per M).
- **`tokenrouter-long`** — the fast model is a 120B `nemotron` variant, also expensive ($0.075/$0.40).
- **`xiaomi`, `nvidia`, `opencode-go5`** — the strong model is vocabulary-expensive and the fast
  model is untierable; choose a cheap model explicitly.
- **The rest** — the fast model is untierable. Name a model whose tier the gate can verify.

## 5. `NEEDS-OPERATOR` — 12 aliases across 9 model ids that cannot be decided

These are **not** cost violations and **not** passes: neither the vocabulary nor a published price
decides their tier, so default-deny keeps them failing (§11.4.6 — undetermined is never a pass).
Each row states exactly what is missing.

| Alias | Model id | Why it cannot be decided |
|---|---|---|
| `helixagent` | `helixagent-llm` | The id is a bare product name. The endpoint is loopback (`http://127.0.0.1:7061/v1`), which suggests a self-hosted model, but the id carries no GGUF quantisation marker and a loopback endpoint can proxy a metered upstream — so self-hosting is not proven and there is no published price. Resolve by stating the tier, or by pointing `BASE_URL` at a model whose id proves it. |
| `huggingface` | `Qwen/Qwen3-Coder-480B-A35B-Instruct` | Not in the price source. The id names a 480B-parameter MoE (35B active) whose own fast sibling is 30B-A3B — large by any measure, but no published per-token price was found for this exact id, and a parameter count is not a price (§11.4.6). |
| `kc-for-coding` | `kimi-for-coding` | Not in the price source. The endpoint is Kimi's *coding-plan* API (`api.kimi.com/coding`, `api.kimi.ai/coding`) — the same flat-fee subscription class as the already-registered `kimi-code-plan-cn`, `-cn2` and `-global3` rows — so it is probably not metered per token, but "probably" is not a tier. Resolve by confirming the plan and registering the reasoned exception, or by stating a per-token tier. |
| `kc-for-coding2` | `k3-256k` | Kimi K3 id, absent from the price source. `256k` is a context window, not a cost tier, and no published price exists for the id. |
| `kimi-code-plan-cn3` | `kimi-for-coding` | Not in the price source. The endpoint is Kimi's *coding-plan* API (`api.kimi.com/coding`, `api.kimi.ai/coding`) — the same flat-fee subscription class as the already-registered `kimi-code-plan-cn`, `-cn2` and `-global3` rows — so it is probably not metered per token, but "probably" is not a tier. Resolve by confirming the plan and registering the reasoned exception, or by stating a per-token tier. |
| `kimi-code-plan-global` | `kimi-for-coding` | Not in the price source. The endpoint is Kimi's *coding-plan* API (`api.kimi.com/coding`, `api.kimi.ai/coding`) — the same flat-fee subscription class as the already-registered `kimi-code-plan-cn`, `-cn2` and `-global3` rows — so it is probably not metered per token, but "probably" is not a tier. Resolve by confirming the plan and registering the reasoned exception, or by stating a per-token tier. |
| `kimi-code-plan-global2` | `k3` | Bare Kimi K3 family id, absent from the price source. No published price and no tier word. |
| `nvidia3` | `poolside/laguna-xs-2.1` | poolside Laguna, absent from the price source. `xs` reads as a small/extra-small variant, but `xs` is not in the tier vocabulary and there is no published price to compare it against — so it is neither proven cheap nor proven expensive. |
| `nvidia4` | `poolside/laguna-xs-2.1` | poolside Laguna, absent from the price source. `xs` reads as a small/extra-small variant, but `xs` is not in the tier vocabulary and there is no published price to compare it against — so it is neither proven cheap nor proven expensive. |
| `opencode` | `big-pickle` | Opencode Zen model with no published price and no tier word; the tier is not derivable from the id. |
| `opencode-go3` | `kimi-k2` | Bare Kimi K2 family id. Every published K2.x member is expensive (2.5 $0.50/M, 2.6 $0.95/M, 2.7-code $0.63/M prompt), but the bare id resolves to no published price, and inheriting a sibling's price is an inference, not a price. Resolve by stating which K2 variant is meant. |
| `opencode-go4` | `qwen-3.7` | The Qwen 3.7 family spans a cheap `flash` ($0.03/$0.13 per M) and expensive `plus` ($0.32/$1.28) and `max` ($1.475/$4.425). The bare id names no tier, so either answer is possible and neither may be assumed. |

## 6. What NOT to do

- **Do not export `HELIX_ALLOW_EXPENSIVE_MODELS=1` to silence this.** It suppresses every cost
  finding on the host at once, including the `fable` ones it cannot lawfully excuse, and it records
  no reason. It is a live opt-in for a deliberate, temporary choice — not a cleanup.
- **Do not add allowlist rows for metered aliases.** The file records intent for non-metered plans;
  using it otherwise converts a real cost finding into a PASS-bluff.
- **Do not weaken the gate or its price table to make it pass.** A friendlier-looking row is exactly
  the no-bluff failure §11.4.301 exists to prevent.

## 7. Verify

```bash
bash scripts/gates/cm_payg_default_cheap_tier.sh                 # expect: fewer VIOLATIONS/UNCLASSIFIED
bash scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh  # expect: PASS 35 · FAIL 0
```

A `PASS` verdict requires `UNCLASSIFIED: 0` **and** `VIOLATIONS: 0`.
