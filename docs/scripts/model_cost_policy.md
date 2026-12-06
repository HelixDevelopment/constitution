# model_cost_policy.sh

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The **one** resolver for **§11.4.301 cost-tier default-deny**. It answers "may this dispatch use an
expensive model tier?" and it default-denies. Every selection site and the
`CM-PAYG-DEFAULT-CHEAP-TIER` gate call **this** library, so there is exactly one place that can
answer yes — a re-implemented `if [ "$FLAG" ]` inline test anywhere is a §11.4.301 violation.

## Prerequisites
`bash`, `grep -E`. No network, no files, no state — every function is pure.

## Usage examples
```bash
. scripts/lib/model_cost_policy.sh

helix_model_tier "deepseek-v4-pro"      # expensive   (exit 0)
helix_model_tier "deepseek-v4-flash"    # cheap       (exit 0)
helix_model_tier "zzz-unheard-of"       # unknown     (exit 2)

helix_allow_expensive_models && echo opt-in   # 0 only when the value is exactly 1
helix_expensive_model_permitted "deepseek-v4-pro"    # 0 permitted · 3 refused
helix_resolve_tier_or_die "deepseek-v4-pro" "alias-x" "deepseek-v4-flash"   # 3 + actionable stderr
```

## Edge cases
- **Default-deny:** `HELIX_ALLOW_EXPENSIVE_MODELS` authorised ONLY as the exact string `1`. Unset,
  empty, `0`, `2`, `01`, `true`, `TRUE`, `yes`, `on`, `false`, `" 1"`, `"1 "` all deny. A
  truthy-looking spelling is not consent, and `0`-means-ON is the classic footgun.
- **Cheap wins ties:** an id matching both vocabularies classifies `cheap`, so
  `deepseek-v4-flash-vision-exp` and `anthropic/claude-haiku-4-5` are never misread as expensive.
- **Unknown is not cheap:** an id matching neither pattern returns `unknown` (exit 2) and
  `helix_expensive_model_permitted` treats it as **not permitted** (§11.4.201(4) fail-closed).
- **Local model files are cheap:** an absolute path (a local GGUF served on-host) has no metered
  per-token cost.
- **Extensible, never shrinkable:** `HELIX_EXPENSIVE_MODEL_PATTERNS` adds patterns; nothing can widen
  the opt-in.

## Internal behaviour
`helix_model_tier` checks cheap first, then expensive, then returns `unknown`. The vocabularies are
conservative tier WORDS (`flash|mini|nano|small|lite|tiny|micro|haiku|fast|turbo|highspeed|cheap|free`
versus `pro|large|max|ultra|opus|sonnet|fable|reasoning|thinking|premium|plus|super|gpt-5|o3`), not a
model catalogue: an unrecognised id is classification debt for the project to declare, reported by the
gate as `UNCLASSIFIED`, never silently treated as cheap.

## Related scripts
- `scripts/gates/cm_payg_default_cheap_tier.sh` — the gate that consumes this resolver.
- `docs/scripts/cm_payg_default_cheap_tier.md` — the gate's guide.
- `docs/scripts/model_cost_policy.md` — this file.

## Last verified date
2026-12-05 — exercised by the resolver unit matrix inside
`cm_payg_default_cheap_tier_mutation_test.sh` (cheap/expensive/unknown classification plus the full
permission matrix), 28/28 GREEN.
