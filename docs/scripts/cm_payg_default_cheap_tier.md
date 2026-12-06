# cm_payg_default_cheap_tier.sh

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
Enforces **§11.4.301 — cost-tier default-deny**. A pay-as-you-go (metered API-key) provider alias
must default to its **cheap** model tier. An expensive default fails the gate unless the alias is
registered in `payg_expensive_default_allowlist.tsv` with a written reason, or the live opt-in
`HELIX_ALLOW_EXPENSIVE_MODELS` is exactly `1`.

`fable` is a separate **unconditional** failure: §11.4.209/§11.4.231 forbid it as a dispatch tier, so
neither the flag nor the allowlist can excuse it. This gate governs **default working tiers** only; it
does not touch the pinned review (Opus-`xhigh`) or merge-conflict substrates.

## Prerequisites
- `bash`, `grep`, `awk`, `sed`.
- `scripts/lib/model_cost_policy.sh` — the ONE resolver; the gate sources it and reports BLIND if absent.
- A providers directory of `*.env` records carrying `CMA_PROVIDER_MODEL` (default
  `${CMA_PROVIDERS_DIR:-$HOME/.local/share/claude-multi-account/providers}`).

## Usage examples
```bash
# the real host fleet
scripts/gates/cm_payg_default_cheap_tier.sh

# a fixture fleet, with per-alias detail on stderr
scripts/gates/cm_payg_default_cheap_tier.sh --providers-dir /tmp/fleet --verbose

# a project with its own reasoned exceptions
scripts/gates/cm_payg_default_cheap_tier.sh --allowlist config/payg_exceptions.tsv
```
Operator opt-in for a deliberate expensive run: `export HELIX_ALLOW_EXPENSIVE_MODELS=1`.
Every other value (`true`, `yes`, `on`, `0`, `01`, `" 1"`, empty, unset) **denies** by design.

## Edge cases
| Case | Result |
| --- | --- |
| cheap default (`deepseek-v4-flash`) | PASS |
| expensive default, no exception, no flag | FAIL |
| expensive default + allowlist row with a reason | PASS (counted `REGISTERED-EXCEPTION`) |
| expensive default + `HELIX_ALLOW_EXPENSIVE_MODELS=1` | PASS (counted `OPT-IN-PERMITTED`) |
| allowlist row with a **blank** reason | FAIL — an empty reason is not an exception |
| `fable` default, with the flag or allowlisted | FAIL — unconditional |
| `CMA_PROVIDER_MODEL` unset | FAIL — the launch model is undetermined (§11.4.6) |
| model id matching neither pattern | FAIL and counted `UNCLASSIFIED`, apart from a proven cost violation |
| zero `*.env` files | SKIP (3) — nothing inspected, never PASS |
| providers dir missing | SKIP (3) |
| policy library missing / classifier needle fails | BLIND (2) |

## Internal behaviour
1. Sources the policy library; missing ⇒ BLIND.
2. Runs **control needles** before any conclusion: a known expensive id must classify `expensive` and
   a known cheap id must classify `cheap`. A classifier that cannot see both goes BLIND — an
   unproven instrument never reports PASS (§11.4.201(6)(7), §11.4.273).
3. Classifies each `CMA_PROVIDER_MODEL`; cheap wins when both patterns match, so
   `deepseek-v4-flash-vision-exp` is never read as expensive.
4. Applies the exception order: allowlist reason, then live opt-in, then FAIL with the exact
   remediation (including the provider's own `CMA_PROVIDER_FAST_MODEL` as the cheap alternative).
5. Prints `NEEDLE:` / `OPT-IN:` / `SCANNED:` / `CLEAN:` / `VERDICT:` lines — machine-readable, so a
   caller parses the verdict instead of the exit code alone.

## Related scripts
- `scripts/lib/model_cost_policy.sh` — the resolver (`helix_model_tier`, `helix_allow_expensive_models`,
  `helix_expensive_model_permitted`, `helix_resolve_tier_or_die`).
- `scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh` — paired §1.1 mutation test, 28 cases.
- `scripts/gates/cm_covenant_114_301_propagation.sh` — anchor-block propagation.
- `docs/scripts/model_cost_policy.md` — the resolver's guide.

## Last verified date
2026-12-05 — mutation suite 28/28 GREEN; live host census 70 aliases read, 15 proven-expensive
violations, 34 unclassified, 18 clean, 3 registered, exit 1 (FAIL), as intended.
