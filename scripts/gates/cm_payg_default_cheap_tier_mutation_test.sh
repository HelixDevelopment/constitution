#!/usr/bin/env bash
# cm_payg_default_cheap_tier_mutation_test.sh — paired §1.1 mutation test for
# CM-PAYG-DEFAULT-CHEAP-TIER and the §11.4.301 policy resolver.
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Proves the §11.4.301 gate and resolver are LOAD-BEARING, not decoration: each
# case mutates exactly the condition the rule asserts and requires the gate to
# flip. This is the §1.1 paired mutation and the §11.4.115(F) RED/GREEN evidence
# for the anchor. It is ALSO the executable definition of "default-deny": the
# accepted value is exactly `1` and every plausible-but-not-explicit spelling
# (`true`, `yes`, `on`, `0`, empty, unset) MUST deny.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_payg_default_cheap_tier_mutation_test.sh [--verbose]
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   None from the host. Every case builds its OWN temp providers dir, so this
#   test never reads, and never mutates, a real provider .env (§11.4.10).
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   `PASS`/`FAIL` per case, a summary, and exit 0 only when every case passes.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   Creates and removes ONE mktemp -d sandbox. Touches nothing outside it.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, mktemp, grep, awk, sed · cm_payg_default_cheap_tier.sh
#   · ../lib/model_cost_policy.sh
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.301 · §1.1 · §11.4.115(F) · §11.4.201(6)(7)
#   · §11.4.273 · §11.4.10.
#   Guide: docs/scripts/cm_payg_default_cheap_tier.md
#
# Classification: universal (§11.4.17).
set -uo pipefail
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE_SH="$_here/cm_payg_default_cheap_tier.sh"
POLICY="$_here/../lib/model_cost_policy.sh"
VERBOSE=0
[ "${1:-}" = "--verbose" ] && VERBOSE=1

fails=0; passes=0
ok()   { passes=$((passes+1)); printf 'PASS  %s\n' "$1"; }
bad()  { fails=$((fails+1));  printf 'FAIL  %s\n' "$1"; }

[ -x "$GATE_SH" ] || { echo "FAIL  gate not executable: $GATE_SH" >&2; exit 1; }
[ -r "$POLICY" ]  || { echo "FAIL  policy library missing: $POLICY" >&2; exit 1; }

SAND="$(mktemp -d "${TMPDIR:-/tmp}/cm-payg-301.XXXXXX")" || { echo "FAIL  mktemp" >&2; exit 1; }
# §11.4.287: refuse to remove anything that is not our own sandbox child.
case "$SAND" in "${TMPDIR:-/tmp}"/cm-payg-301.*) ;; *) echo "FAIL  unsafe sandbox $SAND" >&2; exit 1 ;; esac
cleanup() { rm -rf -- "${SAND:?must be non-empty}"; }
trap cleanup EXIT INT TERM

mk() {  # mk <dir> <alias> <model> [fast]
  mkdir -p "$1"; printf "CMA_PROVIDER_MODEL='%s'\nCMA_PROVIDER_FAST_MODEL='%s'\n" "$3" "${4:-deepseek-v4-flash}" > "$1/$2.env"
}

run_gate() {  # run_gate <providers-dir> [env assignments...] -> exit code, output in $OUT
  local dir="$1"; shift
  OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS "$@" "$GATE_SH" --providers-dir "$dir" 2>&1)"; local rc=$?
  [ "$VERBOSE" -eq 1 ] && printf '    [rc=%d] %s\n' "$rc" "$(printf '%s' "$OUT" | tr '\n' '|' | cut -c1-200)"
  return $rc
}

expect() {  # expect <label> <want-rc> <got-rc> [must-contain]
  local label="$1" want="$2" got="$3" needle="${4:-}"
  if [ "$got" -eq "$want" ] && { [ -z "$needle" ] || printf '%s' "$OUT" | grep -qF -- "$needle"; }; then
    ok "$label"
  else
    bad "$label (want rc=$want${needle:+ containing '$needle'}, got rc=$got)"
  fi
}

# ── 1. THE CONTROL: a cheap default PASSES ────────────────────────────────
D="$SAND/cheap"; mk "$D" deepseek deepseek-v4-flash
run_gate "$D"; expect "cheap default PASSES (negative control — the gate must not be a blanket refuser)" 0 $? "VERDICT: PASS"

# ── 2. MUTATION: expensive default FAILS ──────────────────────────────────
D="$SAND/exp"; mk "$D" deepseek deepseek-v4-pro deepseek-v4-flash
run_gate "$D"; expect "MUTATION expensive default FAILS with no opt-in" 1 $? "VERDICT: FAIL"

# ── 3. MUTATION: explicit opt-in (exactly 1) ALLOWS it ────────────────────
run_gate "$D" HELIX_ALLOW_EXPENSIVE_MODELS=1
expect "MUTATION HELIX_ALLOW_EXPENSIVE_MODELS=1 ALLOWS the expensive tier" 0 $? "EXPLICITLY-ALLOWED"

# ── 4-7. DEFAULT-DENY: every non-explicit spelling still FAILS ────────────
for v in true yes on TRUE 0 2 01 false " 1" "1 "; do
  run_gate "$D" "HELIX_ALLOW_EXPENSIVE_MODELS=$v"
  expect "DEFAULT-DENY HELIX_ALLOW_EXPENSIVE_MODELS='$v' is REFUSED" 1 $? "DENY (default-deny)"
done
# empty string (exported but blank) and fully unset
run_gate "$D" HELIX_ALLOW_EXPENSIVE_MODELS=
expect "DEFAULT-DENY HELIX_ALLOW_EXPENSIVE_MODELS='' is REFUSED" 1 $?
run_gate "$D"
expect "DEFAULT-DENY HELIX_ALLOW_EXPENSIVE_MODELS unset is REFUSED" 1 $?

# ── 8. MUTATION: a registered reasoned exception PASSES ───────────────────
AL="$SAND/allow.tsv"; printf '# header\ndeepseek\tSubscription plan: flat fee, strong model is the product.\n' > "$AL"
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS "$GATE_SH" --providers-dir "$D" --allowlist "$AL" 2>&1)"; rc=$?
expect "MUTATION registered reasoned exception PASSES" 0 $rc "REGISTERED-EXCEPTION: 1"

# ── 9. MUTATION: a blank reason is NOT an exception ───────────────────────
printf 'deepseek\t\n' > "$AL"
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS "$GATE_SH" --providers-dir "$D" --allowlist "$AL" 2>&1)"; rc=$?
expect "MUTATION blank allowlist reason does NOT excuse an expensive default" 1 $rc

# ── 10. MUTATION: fable is unconditional, even WITH the opt-in ────────────
D="$SAND/fable"; mk "$D" opencode-zen1 claude-fable-5 deepseek-v4-flash
run_gate "$D" HELIX_ALLOW_EXPENSIVE_MODELS=1
expect "MUTATION fable default FAILS even with the explicit opt-in (§11.4.209/.231)" 1 $? "FABLE"
AL2="$SAND/allow2.tsv"; printf 'opencode-zen1\tPlease excuse fable.\n' > "$AL2"
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS "$GATE_SH" --providers-dir "$D" --allowlist "$AL2" 2>&1)"; rc=$?
expect "MUTATION fable default FAILS even when allowlisted" 1 $rc

# ── 10b. MUTATION: an UNCLASSIFIED model is default-denied AND reported apart ─
D="$SAND/unclass"; mk "$D" mystery zzz-unheard-of-model deepseek-v4-flash
run_gate "$D"; expect "MUTATION unclassified model is default-DENIED (never a silent pass)" 1 $? "UNCLASSIFIED"
run_gate "$D"; expect "MUTATION unclassified model is counted separately from a cost violation" 1 $? "UNCLASSIFIED: 1"
run_gate "$D" HELIX_ALLOW_EXPENSIVE_MODELS=1
expect "MUTATION the explicit opt-in also covers an unclassified id (operator accepted the risk)" 0 $?

# ── 11. MUTATION: unset model FAILS (undetermined launch model) ───────────
D="$SAND/unset"; mkdir -p "$D"; printf "CMA_PROVIDER_FAST_MODEL='x'\n" > "$D/broken.env"
run_gate "$D"; expect "MUTATION CMA_PROVIDER_MODEL unset FAILS (§11.4.6)" 1 $? "unset"

# ── 12. NO-ALIASES => SKIP (3), never PASS ────────────────────────────────
D="$SAND/empty"; mkdir -p "$D"
run_gate "$D"; expect "zero alias files SKIPs (exit 3), never PASS" 3 $? "VERDICT: SKIP"

# ── 13. MISSING providers dir => SKIP (3) ─────────────────────────────────
run_gate "$SAND/does-not-exist"; expect "missing providers dir SKIPs (exit 3)" 3 $?

# ── 14. BROKEN instrument => BLIND (2), never PASS ────────────────────────
# Copy the gate + a deliberately broken policy lib into a fake root and assert
# the gate refuses to report PASS when its classifier is unavailable.
FR="$SAND/fakeroot"; mkdir -p "$FR/scripts/lib" "$FR/scripts/gates"
cp "$GATE_SH" "$FR/scripts/gates/gate.sh"; cp "$_here/payg_expensive_default_allowlist.tsv" "$FR/scripts/gates/" 2>/dev/null || true
printf '#!/usr/bin/env bash\n# broken: defines nothing\n' > "$FR/scripts/lib/model_cost_policy.sh"
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS bash "$FR/scripts/gates/gate.sh" --providers-dir "$SAND/cheap" 2>&1)"; rc=$?
expect "MUTATION broken classifier => BLIND (exit 2), never PASS" 2 $rc "VERDICT: BLIND"

# ── 15. CONTROL NEEDLE: the gate must be able to SEE an expensive id at all ─
D="$SAND/needle"; mk "$D" a deepseek-v4-pro; mk "$D" b deepseek-v4-flash
run_gate "$D"; expect "control needles printed and did not trip BLIND" 1 $? "NEEDLE: expensive-probe=deepseek-v4-pro -> expensive"

# ── 16. RESOLVER UNIT MATRIX (the library the gate and the selection sites share) ─
# shellcheck disable=SC1090
( . "$POLICY"
  t() { helix_model_tier "$1" 2>/dev/null; }
  [ "$(t deepseek-v4-flash)" = cheap ]                                    || exit 10
  [ "$(t 'deepseek-v4-flash-vision-exp')" = cheap ]                       || exit 11
  [ "$(t claude-haiku-4-5)" = cheap ]                                     || exit 12
  [ "$(t anthropic/claude-haiku-4-5)" = cheap ]                           || exit 13
  [ "$(t deepseek-v4-pro)" = expensive ]                                  || exit 14
  [ "$(t anthropic/claude-opus-5)" = expensive ]                          || exit 15
  [ "$(t claude-fable-5)" = expensive ]                                   || exit 16
  [ "$(t gemini-3.1-pro)" = expensive ]                                   || exit 17
  [ "$(t /home/x/models/local-q4.gguf)" = cheap ]                         || exit 18
  # A GGUF quantisation marker proves an on-host weight file (§11.4.301: a
  # local model is free at the margin), and a NON-quantised bare name is still
  # unknown — the rule must not become "anything looks local".
  [ "$(t 'qwen2.5-coder-3b-instruct-q4_k_m')" = cheap ]                   || exit 26
  [ "$(t 'helixllm-anton-qwen2-5-coder-3b-instruct-q4_k_m-f6771589d190')" = cheap ] || exit 27
  helix_model_tier 'qwen-3.7' >/dev/null 2>&1; [ $? -eq 2 ]                || exit 28
  helix_model_tier 'glm-5.2' >/dev/null 2>&1; [ $? -eq 2 ]                 || exit 29
  helix_model_tier "" >/dev/null 2>&1; [ $? -eq 2 ]                       || exit 19
  helix_model_tier "zzz-unknown-thing" >/dev/null 2>&1; [ $? -eq 2 ]      || exit 20
  # permission matrix
  HELIX_ALLOW_EXPENSIVE_MODELS= helix_expensive_model_permitted deepseek-v4-pro   && exit 21
  HELIX_ALLOW_EXPENSIVE_MODELS=1 helix_expensive_model_permitted deepseek-v4-pro  || exit 22
  HELIX_ALLOW_EXPENSIVE_MODELS=true helix_expensive_model_permitted deepseek-v4-pro && exit 23
  HELIX_ALLOW_EXPENSIVE_MODELS= helix_expensive_model_permitted deepseek-v4-flash || exit 24
  HELIX_ALLOW_EXPENSIVE_MODELS= helix_expensive_model_permitted zzz-unknown && exit 25
  exit 0 ) ; rc=$?
expect "RESOLVER matrix (cheap/expensive/unknown + default-deny permissions, rc=$rc)" 0 $rc

# ── 17. PRICE EVIDENCE: a generation-only id is tiered from its PUBLISHED price ─
# `glm-5.2` says nothing about its tier, so the vocabulary answers `unknown`.
# The documented price table ($5.80/M completion vs the $0.18/M reference) is
# what makes it a PROVEN cost violation instead of an unclassified finding.
D="$SAND/priced"; mk "$D" glm glm-5.2 deepseek-v4-flash
run_gate "$D"
expect "PRICE-EVIDENCE tiers a generation-only id as a PROVEN cost violation" 1 $? "documented price"
run_gate "$D"
expect "PRICE-EVIDENCE leaves nothing UNCLASSIFIED when the price table answers" 1 $? "UNCLASSIFIED: 0"
run_gate "$D"
expect "PRICE-EVIDENCE reports which source tiered the alias" 1 $? "PRICE-EVIDENCE: 1 alias(es) tiered from documented per-token prices"
run_gate "$D" HELIX_ALLOW_EXPENSIVE_MODELS=1
expect "PRICE-EVIDENCE the explicit opt-in still permits a priced-expensive id" 0 $? "VERDICT: PASS"

# ── 18. MUTATION: disable the price table -> the same id reverts to UNCLASSIFIED ─
# Proves the table is LOAD-BEARING rather than cosmetic: remove it and the
# classification the operator acts on disappears (§1.1, §11.4.115(F)).
FR2="$SAND/fakeroot2"; mkdir -p "$FR2/scripts/lib" "$FR2/scripts/gates"
cp "$GATE_SH" "$FR2/scripts/gates/gate.sh"
cp "$POLICY" "$FR2/scripts/lib/model_cost_policy.sh"
cp "$_here/payg_expensive_default_allowlist.tsv" "$FR2/scripts/gates/" 2>/dev/null || true
sed -i 's|if _payg_ev=.*then|if false; then|' "$FR2/scripts/gates/gate.sh"
grep -qF 'if false; then' "$FR2/scripts/gates/gate.sh" || bad "MUTATION harness could not disable the price table"
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS bash "$FR2/scripts/gates/gate.sh" --providers-dir "$D" 2>&1)"; rc=$?
expect "MUTATION price table disabled => glm-5.2 falls back to UNCLASSIFIED: 1" 1 $rc "UNCLASSIFIED: 1"

# ── 19. A local GGUF model id defaults cheap and PASSES ───────────────────
D="$SAND/localgguf"; mk "$D" helixcoder qwen2.5-coder-3b-instruct-q4_k_m qwen2.5-coder-3b-instruct-q4_k_m
run_gate "$D"; expect "a local GGUF model id defaults cheap and PASSES" 0 $? "VERDICT: PASS"

# ── 20. MUTATION: neuter the GGUF rule -> the same id becomes UNCLASSIFIED ─
sed -i 's|^_HELIX_GGUF_RE=.*|_HELIX_GGUF_RE="a^"|' "$FR2/scripts/lib/model_cost_policy.sh"
grep -qF '_HELIX_GGUF_RE="a^"' "$FR2/scripts/lib/model_cost_policy.sh" || bad "MUTATION harness could not neuter the GGUF rule"
cp "$GATE_SH" "$FR2/scripts/gates/gate.sh"   # restore the UNMUTATED gate
OUT="$(env -u HELIX_ALLOW_EXPENSIVE_MODELS bash "$FR2/scripts/gates/gate.sh" --providers-dir "$D" 2>&1)"; rc=$?
expect "MUTATION GGUF rule neutered => the local id becomes UNCLASSIFIED, never a silent pass" 1 $rc "UNCLASSIFIED: 1"

printf '\n──── summary ────\nPASS %d · FAIL %d\n' "$passes" "$fails"
[ "$fails" -eq 0 ] || exit 1
exit 0
