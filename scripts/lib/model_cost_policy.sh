#!/usr/bin/env bash
# model_cost_policy.sh — pay-as-you-go model-tier policy (§11.4.301).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# The ONE resolver that answers "may this dispatch use an EXPENSIVE model tier?".
# §11.4.301 makes cheap-tier the DEFAULT for every pay-as-you-go (metered API
# key) provider, and makes an expensive tier reachable ONLY through an explicit
# opt-in whose value is exactly the string `1` in `HELIX_ALLOW_EXPENSIVE_MODELS`.
#
# Why a resolver and not documentation: §11.4.301 exists because documenting a
# cost preference does not bind (the §11.4.205 test — "if I documented this and
# nobody implemented the seam, would anything catch it?"). The selection sites
# and the gate both call THIS function, so there is exactly one place that can
# answer yes, and it default-denies.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   . scripts/lib/model_cost_policy.sh
#   helix_model_tier "deepseek-v4-pro"              # -> expensive   (exit 0)
#   helix_model_tier "deepseek-v4-flash"            # -> cheap       (exit 0)
#   helix_allow_expensive_models && use_pro || use_flash
#   helix_expensive_model_permitted "deepseek-v4-pro"   # exit 0 = permitted
#   helix_resolve_tier_or_die "deepseek-v4-pro" "alias-x"  # exit 3 = refused
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   HELIX_ALLOW_EXPENSIVE_MODELS   the ONLY opt-in. Exactly `1` allows an
#                                  expensive tier. UNSET, empty, `0`, `true`,
#                                  `yes`, `TRUE`, `on`, `2`, `01`, whitespace —
#                                  every one of them DENIES (default-deny).
#   HELIX_EXPENSIVE_MODEL_PATTERNS optional colon-separated extra ERE patterns.
#
#   A model served from this host (an absolute path, or an id carrying a GGUF
#   quantisation marker such as `-q4_k_m`) resolves `cheap`: it has no metered
#   per-token cost. See _helix_is_local_path for why that is proof, not a guess.
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: the words `cheap` / `expensive` / `unknown` (never a guess).
#   exit:   0 answered · 2 unclassifiable input (a model id that is neither).
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Pure functions; no files written, no network, no state.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, grep -E.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.301 (the rule) · §11.4.231/.209 (the pinned review /
#   merge substrates this policy MUST NOT weaken) · §11.4.196 (native-first
#   alias priority — orthogonal: that picks the ACCOUNT, this picks the TIER)
#   · §11.4.291 (capacity-aware placement) · §11.4.6 (no guessing).
#   Gate: scripts/gates/cm_payg_default_cheap_tier.sh
#   Guide: docs/scripts/model_cost_policy.md
#
# Classification: universal (§11.4.17). Consumer data: the patterns below are
# generic tier words; a project may extend them, never remove default-deny.

# Tier vocabulary. `flash` is checked FIRST so `deepseek-v4-flash-vision-exp`
# can never be read as expensive through the `vision`/`exp` suffixes, and
# `-flash` inside a pro-ish name cannot win either: cheap is explicit.
_HELIX_CHEAP_RE='(^|[-/_.:])[[:alnum:].]*flash[[:alnum:].]*($|[-/_.:])|(^|[-/_.:])(mini|nano|small|lite|tiny|micro|haiku|fast|turbo|highspeed|cheap|free)($|[-/_.:])'

# Expensive tier words. `sonnet`/`opus`/`fable` are expensive CLASSES here (the
# review/merge pins of §11.4.209/.231 are unaffected — see that clause; this
# policy governs DEFAULT WORKING tiers only).
_HELIX_EXPENSIVE_RE='(^|[-/_.:])(pro|large|max|ultra|opus|sonnet|fable|reasoning|thinking|premium|plus|super)($|[-/_.:])|gpt-5|o3|o4-mini-high'

# A model served from THIS host costs no per-token money, so a pay-as-you-go
# policy reads it as cheap: a local model is FREE AT THE MARGIN. Two forms are
# recognised, and BOTH are proof of a local weight file rather than a price
# guess:
#   * an absolute filesystem path to a model file (`/…/x.gguf`), and
#   * a GGUF QUANTISATION MARKER inside a model id (`…-q4_k_m`, `…-q8_0-…`,
#     `….gguf`). A hosted vendor does not serve quantised GGUF weights under a
#     metered API model id — quantisation is a local-serving concept — so the
#     marker identifies an on-host model (llmctl / helixllm and similar).
# Cheap is NEVER inferred from a bare product name: an id the vocabulary cannot
# tier stays `unknown` (default-deny) and a project whose ids break this
# assumption declares them EXPENSIVE via HELIX_EXPENSIVE_MODEL_PATTERNS.
_HELIX_GGUF_RE='(^|[-_.])(iq|q)[0-9]+(_[a-z0-9]+)+($|[-_.])|\.gguf$'
_helix_is_local_path() {
  local m="${1:-}"
  case "$m" in /*) return 0 ;; esac
  printf '%s' "$m" | grep -Eqi "$_HELIX_GGUF_RE" && return 0
  return 1
}

# helix_model_tier <model-id>
#   -> prints cheap|expensive ; exit 0 when classified, 2 when unclassifiable.
helix_model_tier() {
  local m="${1:-}"
  [ -n "$m" ] || { printf 'unknown\n'; return 2; }

  # A local model file is served on-host: no metered provider cost.
  if _helix_is_local_path "$m"; then printf 'cheap\n'; return 0; fi

  local cheap_re="$_HELIX_CHEAP_RE" exp_re="$_HELIX_EXPENSIVE_RE"
  if [ -n "${HELIX_EXPENSIVE_MODEL_PATTERNS:-}" ]; then
    exp_re="$exp_re|${HELIX_EXPENSIVE_MODEL_PATTERNS}"
  fi

  # CHEAP WINS when both match: `deepseek-v4-flash-free` and
  # `anthropic/claude-haiku-4-5` must not be misread as expensive, and a
  # conservative-safe reading of an ambiguous id is the CHEAP one only because
  # the id SAYS cheap. An id matching NEITHER is `unknown` (exit 2) and the
  # caller must treat that as NOT-permitted (§11.4.201(4) fail-closed).
  if printf '%s' "$m" | grep -Eqi "$cheap_re"; then printf 'cheap\n'; return 0; fi
  if printf '%s' "$m" | grep -Eqi "$exp_re"; then printf 'expensive\n'; return 0; fi
  printf 'unknown\n'
  return 2
}

# helix_allow_expensive_models — exit 0 ONLY for an explicit exactly-`1` opt-in.
# Default-deny is the whole point: anything the operator did not literally
# write as `1` is not consent.
helix_allow_expensive_models() {
  [ "${HELIX_ALLOW_EXPENSIVE_MODELS:-}" = "1" ]
}

# helix_expensive_model_permitted <model-id>
#   exit 0 permitted (cheap, or expensive WITH the opt-in) · 3 refused.
helix_expensive_model_permitted() {
  local m="${1:-}" tier
  tier="$(helix_model_tier "$m")" || tier="unknown"
  case "$tier" in
    cheap) return 0 ;;
    expensive) helix_allow_expensive_models && return 0; return 3 ;;
    *) helix_allow_expensive_models && return 0; return 3 ;;
  esac
}

# helix_resolve_tier_or_die <model-id> <context-label> [cheap-fallback]
#   Prints an actionable refusal to stderr and returns 3 when the model is not
#   permitted. Prints nothing and returns 0 when it is. Callers at a selection
#   site use this as the LAST gate before exporting a model id.
helix_resolve_tier_or_die() {
  local m="${1:-}" ctx="${2:-<unspecified>}" fb="${3:-}"
  if helix_expensive_model_permitted "$m"; then return 0; fi
  local tier; tier="$(helix_model_tier "$m" 2>/dev/null || printf 'unknown')"
  {
    printf 'model-cost-policy: REFUSED %s model %q at %s (§11.4.301)\n' "$tier" "$m" "$ctx"
    printf '  Pay-as-you-go providers DEFAULT to a cheap tier. An expensive tier\n'
    printf '  requires an explicit opt-in whose value is exactly 1:\n'
    printf '    export HELIX_ALLOW_EXPENSIVE_MODELS=1\n'
    printf '  Anything else (unset, empty, 0, true, yes) is DENIED by design.\n'
    [ -n "$fb" ] && printf '  Cheap alternative in the same provider: %s\n' "$fb"
  } >&2
  return 3
}
