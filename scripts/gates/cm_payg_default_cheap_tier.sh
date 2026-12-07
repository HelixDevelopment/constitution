#!/usr/bin/env bash
# cm_payg_default_cheap_tier.sh — CM-PAYG-DEFAULT-CHEAP-TIER gate (§11.4.301).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# A pay-as-you-go (metered API-key) provider alias MUST default to its CHEAP
# model tier. An expensive default is a violation unless BOTH hold:
#   (a) the operator opted in explicitly — HELIX_ALLOW_EXPENSIVE_MODELS is
#       exactly `1` (see scripts/lib/model_cost_policy.sh), AND/OR
#   (b) the alias is registered in payg_expensive_default_allowlist.tsv with a
#       non-empty written reason (a subscription plan whose whole product IS the
#       strong model, for example).
# (b) is a REGISTERED, REVIEWED exception; (a) is a live opt-in. Either one
# satisfies the gate, so the gate never blocks an operator who has genuinely
# asked for the expensive tier — that would be the §11.4.201(1) false-positive
# refusal this gate must not become.
#
# `fable` is a SEPARATE, UNCONDITIONAL failure: §11.4.209 and §11.4.231 forbid
# it as a dispatch tier outright, so neither the opt-in flag nor the allowlist
# can excuse it. This gate governs DEFAULT WORKING tiers and does not touch the
# pinned review (Opus-xhigh) or merge-conflict substrates.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_payg_default_cheap_tier.sh [--providers-dir <dir>] [--allowlist <file>]
#                                 [--root <constitution-root>] [--verbose]
#   default providers dir: $HOME/.local/share/claude-multi-account/providers
#                          (CMA_PROVIDERS_DIR is a guarded TEST SEAM: an ambient value can point
#                          the scan at a directory of cheap aliases and answer a real FAIL as PASS,
#                          or at nothing and answer it as SKIP — measured rc 1 -> rc 3 on this tree —
#                          so it is honoured only when it resolves to the same production store
#                          (--trusted) or under HELIX_TEST_MODE=1. Use --providers-dir otherwise.)
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <providers-dir>/*.env   CMA_PROVIDER_MODEL (the strong/default model that
#                           becomes ANTHROPIC_MODEL at launch — see
#                           claude_toolkit lib.sh) and CMA_PROVIDER_FAST_MODEL.
#   payg_expensive_default_allowlist.tsv   <alias>\t<reason>
#   HELIX_ALLOW_EXPENSIVE_MODELS           the live opt-in (exactly `1`).
#   A key VALUE is never read, printed or stored (§11.4.10).
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One line per violating alias on stderr, a NEEDLE line per control needle,
#   and a final `VERDICT:` line on stdout. Machine-readable; callers parse it.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; writes nothing.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, grep, awk, sed · scripts/lib/model_cost_policy.sh (the ONE resolver).
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   every alias defaults cheap, or its exception is registered/opted-in
#   1 FAIL   at least one pay-as-you-go alias defaults expensive with no
#            exception, or any alias defaults to `fable`
#   2 BLIND  the providers dir is unknown/unreadable, or the classifier failed
#            its own control needles (an unproven instrument never reports PASS
#            — §11.4.201(6)(7), §11.4.273)
#   3 SKIP   NO provider alias files exist at all (nothing was inspected; a
#            machine with no aliases is not a machine that passed)
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.301 · §11.4.6 · §11.4.209 · §11.4.231 · §11.4.196
#   · §11.4.291 · §11.4.201 · §11.4.273 · §11.4.10.
#   Paired mutation test: cm_payg_default_cheap_tier_mutation_test.sh
#   Guide: docs/scripts/cm_payg_default_cheap_tier.md
#
# Classification: universal (§11.4.17). Consumer data: the providers directory
# and the allowlist path; the default-deny rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail
GATE="CM-PAYG-DEFAULT-CHEAP-TIER"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "$_here/../.." && pwd)"
prov_default="$HOME/.local/share/claude-multi-account/providers"
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set prov CMA_PROVIDERS_DIR "$prov_default" path --trusted "$prov_default"
allow="$_here/payg_expensive_default_allowlist.tsv"
verbose=0
while [ $# -gt 0 ]; do
  case "$1" in
    --providers-dir) prov="${2:-}"; shift 2 ;;
    --allowlist)     allow="${2:-}"; shift 2 ;;
    --root)          root="$(cd "${2:-.}" && pwd)" || exit 2; shift 2 ;;
    --verbose)       verbose=1; shift ;;
    -h|--help)       sed -n '2,60p' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -r "$allow" ] || allow="$_here/payg_expensive_default_allowlist.tsv"

# The ONE resolver; a missing policy library is BLIND, never an implicit pass.
POLICY="$root/scripts/lib/model_cost_policy.sh"
if [ ! -r "$POLICY" ]; then
  echo "$GATE: BLIND — policy library not readable at $POLICY" >&2
  echo "VERDICT: BLIND ($GATE)"; exit 2
fi
# shellcheck disable=SC1090
. "$POLICY"

[ -d "$prov" ] || { echo "$GATE: SKIP — no providers dir at $prov (nothing inspected)" >&2; echo "VERDICT: SKIP ($GATE)"; exit 3; }

_shopt_saved="$(shopt -p nullglob 2>/dev/null || true)"; shopt -s nullglob
files=("$prov"/*.env)
eval "${_shopt_saved:-:}" 2>/dev/null || true

if [ "${#files[@]}" -eq 0 ]; then
  echo "$GATE: SKIP — zero *.env alias files in $prov (nothing inspected)" >&2
  echo "VERDICT: SKIP ($GATE)"; exit 3
fi

# ── control needles (§11.4.201(7)(b), §11.4.273) ──────────────────────────
# Before a single "clean" conclusion, prove the classifier can SEE both classes.
needle_fail=0
_cexp="$(helix_model_tier 'deepseek-v4-pro' 2>/dev/null || true)"
_cchp="$(helix_model_tier 'deepseek-v4-flash' 2>/dev/null || true)"
echo "NEEDLE: expensive-probe=deepseek-v4-pro -> ${_cexp:-<none>} (want expensive)"
echo "NEEDLE: cheap-probe=deepseek-v4-flash -> ${_cchp:-<none>} (want cheap)"
[ "$_cexp" = "expensive" ] || { echo "$GATE: BLIND — control needle FAILED: classifier cannot see an expensive id" >&2; needle_fail=1; }
[ "$_cchp" = "cheap" ]     || { echo "$GATE: BLIND — control needle FAILED: classifier cannot see a cheap id" >&2; needle_fail=1; }
if [ "$needle_fail" -ne 0 ]; then echo "VERDICT: BLIND ($GATE)"; exit 2; fi

opts_in=0; helix_allow_expensive_models && opts_in=1
echo "OPT-IN: HELIX_ALLOW_EXPENSIVE_MODELS=${HELIX_ALLOW_EXPENSIVE_MODELS:-<unset>} -> $([ "$opts_in" -eq 1 ] && echo 'EXPLICITLY-ALLOWED (exactly 1)' || echo 'DENY (default-deny)')"

_allow_reason() {  # $1=alias -> reason on stdout, exit 0 when registered
  [ -r "$allow" ] || return 1
  awk -F'\t' -v a="$1" '
    /^[[:space:]]*#/ { next } NF<2 { next }
    { k=$1; gsub(/[[:space:]]/,"",k); r=$2; if (k==a && length(r)>0) { print r; found=1; exit } }
    END { exit(found?0:1) }' "$allow"
}

fail=0; expired=0; registered=0; clean=0; scanned=0; unclassified=0
for f in "${files[@]}"; do
  alias_name="$(basename "$f" .env)"
  model="$(grep -m1 -E '^CMA_PROVIDER_MODEL=' "$f" 2>/dev/null | cut -d= -f2- | sed -e "s/^'//" -e "s/'$//" -e 's/^"//' -e 's/"$//')"
  fast="$(grep -m1 -E '^CMA_PROVIDER_FAST_MODEL=' "$f" 2>/dev/null | cut -d= -f2- | sed -e "s/^'//" -e "s/'$//" -e 's/^"//' -e 's/"$//')"
  [ -n "$model" ] || model="<unset>"
  scanned=$((scanned+1))

  if [ "$model" = "<unset>" ]; then
    printf '%s: FAIL %-24s CMA_PROVIDER_MODEL is unset — the launch model is undetermined (§11.4.6)\n' "$GATE" "$alias_name" >&2
    fail=$((fail+1)); continue
  fi

  # `fable` is forbidden as a dispatch tier — unconditional, no exception path.
  if printf '%s' "$model" | grep -Eqi 'fable'; then
    printf '%s: FAIL %-24s default model %q is FABLE — forbidden as a dispatch tier by §11.4.209/§11.4.231 (no flag and no allowlist can excuse it)\n' "$GATE" "$alias_name" "$model" >&2
    fail=$((fail+1)); continue
  fi

  tier="$(helix_model_tier "$model" 2>/dev/null)" || tier="unknown"
  if [ "$tier" = "cheap" ]; then
    clean=$((clean+1))
    [ "$verbose" -eq 1 ] && printf '%s: ok   %-24s %s (cheap)\n' "$GATE" "$alias_name" "$model" >&2
    continue
  fi

  # UNCLASSIFIED is a DIFFERENT finding from PROVEN-EXPENSIVE (§11.4.6 honest
  # reporting): the classifier could not decide, so it is neither a proven cost
  # violation nor a pass. Default-deny still applies — it FAILS — but it is
  # counted and reported separately, and its remediation is to declare the tier
  # (or extend the pattern vocabulary), not to switch models.
  if [ "$tier" = "unknown" ]; then
    reason_u="$(_allow_reason "$alias_name" || true)"
    if [ -n "${reason_u:-}" ]; then
      registered=$((registered+1))
      printf '%s: ok   %-24s %q is UNCLASSIFIED but REGISTERED: %s\n' "$GATE" "$alias_name" "$model" "${reason_u:0:110}" >&2
      continue
    fi
    if [ "$opts_in" -eq 1 ]; then
      expired=$((expired+1))
      printf '%s: ok   %-24s %q is UNCLASSIFIED, permitted by the explicit opt-in (§11.4.301) — the operator accepted an undetermined tier\n' "$GATE" "$alias_name" "$model" >&2
      continue
    fi
    unclassified=$((unclassified+1))
    printf '%s: FAIL %-24s default model %q cannot be classified as cheap or expensive — undetermined is denied by default; extend HELIX_EXPENSIVE_MODEL_PATTERNS or register the alias in %s with its declared tier\n' "$GATE" "$alias_name" "$model" "$(basename "$allow")" >&2
    continue
  fi

  # expensive (or unclassifiable => conservative-safe treat as expensive)
  reason="$(_allow_reason "$alias_name" || true)"
  if [ -n "${reason:-}" ]; then
    registered=$((registered+1))
    printf '%s: ok   %-24s %q is expensive but REGISTERED: %s\n' "$GATE" "$alias_name" "$model" "${reason:0:110}" >&2
    continue
  fi
  if [ "$opts_in" -eq 1 ]; then
    expired=$((expired+1))
    printf '%s: ok   %-24s %q is expensive, permitted by the explicit opt-in (§11.4.301)\n' "$GATE" "$alias_name" "$model" >&2
    continue
  fi
  printf '%s: FAIL %-24s defaults to %q (%s) with no registered exception and no opt-in\n' "$GATE" "$alias_name" "$model" "$tier" >&2
  printf '        remediate: set CMA_PROVIDER_MODEL to the provider fast/cheap tier (%s), or register a reasoned exception in %s, or export HELIX_ALLOW_EXPENSIVE_MODELS=1\n' "${fast:-<no fast model recorded>}" "$(basename "$allow")" >&2
  fail=$((fail+1))
done

echo "SCANNED: $scanned alias file(s) in $prov"
echo "CLEAN: $clean cheap-by-default · REGISTERED-EXCEPTION: $registered · OPT-IN-PERMITTED: $expired · UNCLASSIFIED: $unclassified · VIOLATIONS: $fail"
if [ "$fail" -gt 0 ] || [ "$unclassified" -gt 0 ]; then echo "VERDICT: FAIL ($GATE)"; exit 1; fi
echo "VERDICT: PASS ($GATE)"; exit 0
