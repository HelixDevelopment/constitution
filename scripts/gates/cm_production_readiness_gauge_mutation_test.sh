#!/usr/bin/env bash
# cm_production_readiness_gauge_mutation_test.sh — §1.1 paired mutation test for
# CM-PRODUCTION-READINESS-GAUGE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Every mutation changes the CONDITION
# §11.4.259 states — the gauge's COLOUR, its WORD, its PRESENCE, its
# UNIQUENESS, or the ROW it is the composite of (D43: the property the anchor
# states, never an artefact the gate merely reads) — and the control needles
# make it impossible for a gate that rejects every row to score here
# (§11.4.201(1)):
#
#   control 1  all-green row + green "ready" gauge   -> PASS
#   control 2  hexadecimal static badge              -> NON-PARTICIPANT (inert)
#   control 3  "Readiness" in PROSE only             -> no gauge is found
#              (label matching is on badges, never on substrings)
#
# Disposable `mktemp -d` scratch trees; the real tree is never touched.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_production_readiness_gauge_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_production_readiness_gauge.sh · §1.1 · §11.4.259 · §11.4.201(1)
#   guide: docs/scripts/cm_production_readiness_gauge_mutation_test.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_production_readiness_gauge.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT

run() { # run <want_rc> <label> <root>
    local want="$1" label="$2" root="$3" out rc
    out=$("$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

B() { printf '![%s](https://img.shields.io/badge/%s)' "$1" "$2"; }

mk() { # mk <dir> <sibling-colour> <gauge-word> <gauge-colour> [extra-badge]
    local d="$1" sib="$2" gw="$3" gc="$4" extra="${5:-}"
    mkdir -p "$d"
    {
        echo "# Fixture project"
        echo
        printf '%s %s %s %s' \
            "$(B Version version-v1.0.0-green)" \
            "$(B Anchors anchors-12-green)" \
            "$(B Twins "twins-6%2F7-$sib")" \
            "$(B Readiness "readiness-$gw-$gc")"
        [ -n "$extra" ] && printf ' %s' "$extra"
        echo
        echo
        echo "## Introduction"
        echo "Prose that mentions Readiness in passing, which is NOT a badge."
    } >"$d/README.md"
}

STATIC=$(B 'Ask DeepWiki' 'Ask-DeepWiki-6E4AFF')
unset CM_README_PATH CM_READINESS_BADGE_LABEL CM_BADGE_CLOSED_COLORS CM_READINESS_WORDS

# 0. BLIND, never a silent PASS: an absent README is unresolvable, not green.
t0="$scratch/t0"; mkdir -p "$t0"
run 2 "BLIND — no README at all (unresolvable, never PASS)" "$t0"

# 1. control needle 1: a fully-green row with a green 'ready' gauge MUST PASS.
t1="$scratch/t1"; mk "$t1" green ready green "$STATIC"
run 0 "control needle — all-green row + green 'ready' gauge PASSes (not a reject-everything gate)" "$t1"

# 2. control needle 2: the hexadecimal static badge is inert; it changes nothing.
t2="$scratch/t2"; mk "$t2" red blocked red "$STATIC"
run 0 "control needle — a hex-colour static badge is a NON-PARTICIPANT and never moves the gauge" "$t2"

# 3. golden-good: this tree's own shape (one RED sibling => red/'blocked').
t3="$scratch/t3"; mk "$t3" red blocked red
run 0 "golden-good — one RED sibling composes to a red 'blocked' gauge" "$t3"

# 4. MUTATION — condition: THE GAUGE CONTRADICTS THE ROW (green while a sibling is red).
t4="$scratch/t4"; mk "$t4" red ready green
run 1 "mutation colour — GREEN readiness gauge while a sibling badge is RED" "$t4"

# 5. MUTATION — condition: THE GAUGE IS GREEN WHILE A SIBLING IS AMBER.
t5="$scratch/t5"; mk "$t5" amber ready green
run 1 "mutation colour — GREEN readiness gauge while a sibling badge is AMBER" "$t5"

# 6. MUTATION — condition: WORD AND COLOUR DISAGREE (green badge labelled 'blocked').
t6="$scratch/t6"; mk "$t6" green blocked green
run 1 "mutation word — 'blocked' painted green" "$t6"

# 7. MUTATION — condition: THE GAUGE IS OUTSIDE THE CLOSED VOCABULARY.
t7="$scratch/t7"; mk "$t7" green ready brightgreen
run 1 "mutation vocabulary — the readiness colour is outside the closed set" "$t7"

# 8. MUTATION — condition: THE GAUGE IS ABSENT (row present, readiness badge removed).
t8="$scratch/t8"; mkdir -p "$t8"
{ echo "# Fixture project"; echo
  printf '%s %s\n\n## Introduction\nbody\n' \
      "$(B Version version-v1.0.0-green)" "$(B Twins "twins-6%2F7-green")"; } >"$t8/README.md"
run 1 "mutation absent — a badge row with no readiness gauge" "$t8"

# 9. MUTATION — condition: THE GAUGE IS STATED TWICE (two answers, no answer).
t9="$scratch/t9"; mkdir -p "$t9"
{ echo "# Fixture project"; echo
  printf '%s %s %s %s\n\n## Introduction\nbody\n' \
      "$(B Version version-v1.0.0-green)" "$(B Twins "twins-6%2F7-green")" \
      "$(B Readiness readiness-ready-green)" "$(B Readiness readiness-ready-green)"; } >"$t9/README.md"
run 1 "mutation duplicate — two readiness badges" "$t9"

# 10. control needle 3: 'Readiness' in PROSE only is not a gauge (no substring match).
t10="$scratch/t10"; mkdir -p "$t10"
{ echo "# Fixture project"; echo
  printf '%s\n\n## Readiness\nProse only: readiness ready green.\n' \
      "$(B Version version-v1.0.0-green)"; } >"$t10/README.md"
run 1 "control needle — 'Readiness' in prose is not a badge, so no gauge is found" "$t10"

# 11. restore-to-PASS: the gate re-evaluates live, it is not stuck on a verdict.
mk "$t4" red blocked red
run 0 "restore — the row corrected, the gate PASSes again" "$t4"

# 12/13. consumer DATA: the gauge label is configured, never a project literal. The label is an
# env read a stray value could use to steer the verdict, so it is a TEST SEAM honoured only under HELIX_TEST_MODE=1
# (scripts/lib/gate_env_override.sh, §11.4.201(6)-(8)): the switch is set here and nowhere in a real run.
t12="$scratch/t12"; mk "$t12" red blocked red
sed -i 's/\[Readiness\]/[Go-live]/; s#readiness-blocked-red#go--live-blocked-red#' "$t12/README.md"
out=$(HELIX_TEST_MODE=1 CM_READINESS_BADGE_LABEL='Go-live' "$GATE" --root "$t12" 2>&1); rc=$?
if [ "$rc" -eq 0 ]; then ok "consumer DATA — CM_READINESS_BADGE_LABEL selects the gauge badge (rc=0)"; else
    bad "consumer DATA — CM_READINESS_BADGE_LABEL did not select the gauge (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/    /'; fi
out=$(HELIX_TEST_MODE=1 CM_READINESS_BADGE_LABEL='Absent-label' "$GATE" --root "$t12" 2>&1); rc=$?
if [ "$rc" -eq 1 ]; then ok "consumer DATA — a label the row does not carry makes the gauge missing (rc=1)"; else
    bad "consumer DATA — absent label was not reported as a missing gauge (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/    /'; fi
# and with the switch OFF the same ambient value must be ignored (fail closed, the census contract)
out=$(CM_READINESS_BADGE_LABEL='Go-live' "$GATE" --root "$t12" 2>&1); rc=$?
if [ "$rc" -eq 1 ]; then ok "guard — an ambient CM_READINESS_BADGE_LABEL without HELIX_TEST_MODE=1 is IGNORED (defaults used, rc=1)"; else
    bad "guard — an ambient CM_READINESS_BADGE_LABEL steered the verdict without the test switch (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/    /'; fi

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
