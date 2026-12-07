#!/usr/bin/env bash
# tests/extensions/test_pi_render_budget_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 / §11.4.107(10) mutation suite for the Pi render-budget seam
#   (§11.4.304). test_pi_render_budget.sh must be able to turn RED, or its 54
#   assertions are decoration (§11.4.201(1): a check that cannot fail proves
#   nothing). Each mutation below breaks EXACTLY ONE guarantee the seam claims —
#   the three the operator's order names, plus the apply path itself:
#
#     M1  APPLY IS A NO-OP          the tuner is never invoked, so nothing is
#                                   written        => T1/T2 MUST FAIL
#     M2  OPT-OUT IGNORED           PI_RENDER_BUDGET=off no longer short-circuits,
#                                   so the opt-out run WRITES
#                                                  => T5/T6 MUST FAIL
#     M3  REFUSAL OVERWRITES        an unparsable settings file is replaced
#                                   instead of refused
#                                                  => T8 MUST FAIL
#     M4  NOT IDEMPOTENT            every apply run mutates the file, so a second
#                                   run is no longer byte-identical
#                                                  => T3 MUST FAIL
#
# ── Method ──────────────────────────────────────────────────────────────────
#   Each mutation is a byte-level edit of a COPY of the real policy script inside
#   its own directory of an explicit `mktemp -d` sandbox (§11.4.287); the real
#   scripts are never touched. The copy is handed to the suite through
#   CONSTITUTION_PI_RB_POLICY and the suite must exit non-zero. A mutation that
#   SURVIVES is reported as a FAILURE of this file — never as a pass.
#
#   The mutation programs live as separate files written into the sandbox, so no
#   Python source is ever embedded in a shell string (a mis-quoted payload is
#   itself an executable hazard, §11.4.287(D)).
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   No network. No ~/.pi, ~/.claude or ~/.config write (the suite it drives keeps
#   HOME as a fixture inside its own sandbox). The real repository is only read.

set -uo pipefail
export CONSTITUTION_JEV_HOOK=off

T_NAME=test_pi_render_budget_mutation
T_PASS=0
T_FAIL=0
ok()  { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
finish() { printf '%s: PASS %d FAIL %d\n' "$T_NAME" "$T_PASS" "$T_FAIL"; [ "$T_FAIL" -eq 0 ]; }

SB=$(mktemp -d "${TMPDIR:-/tmp}/con304-pirender-mut.XXXXXX") || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() {
    case "$SB" in
        "${TMPDIR:-/tmp}"/con304-pirender-mut.*) rm -rf -- "${SB:?}" ;;
        *) printf 'refusing to remove unexpected sandbox %s\n' "$SB" >&2 ;;
    esac
}
trap cleanup EXIT INT TERM

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
POLICY=$ROOT/scripts/agent_extensions/apply_pi_render_budget.sh
TUNER=$ROOT/scripts/agent_extensions/tune_pi_render_budget.sh
SUITE=$HERE/test_pi_render_budget.sh
[ -f "$POLICY" ] && [ -f "$TUNER" ] && [ -f "$SUITE" ] || { printf 'missing inputs\n' >&2; exit 2; }

# ── mutation programs (files, never shell-embedded source) ─────────────────
write_mutator() { cat > "$SB/$1.py"; }

# M1: the tuner is never called, so an apply run writes nothing.
write_mutator M1 <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = 'RB_OUT=$(bash "$TUNER" ${ARGS[@]+"${ARGS[@]}"} 2>&1) || RB_RC=$?'
new = 'RB_OUT=""; RB_RC=0'
assert old in s, "M1 anchor not found"
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY

# M2: the `off` arm no longer exits, so an opted-out run falls through and TUNES.
write_mutator M2 <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = ("settings untouched\\n' \"$MODE\"\n        exit 0\n")
new = ("settings untouched\\n' \"$MODE\"\n")
assert old in s, "M2 anchor not found"
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY

# M3: the settings file is OVERWRITTEN before the tuner sees it, so a malformed
# file is destroyed instead of refused.
write_mutator M3 <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = 'RB_OUT=$(bash "$TUNER" ${ARGS[@]+"${ARGS[@]}"} 2>&1) || RB_RC=$?'
new = ('printf \'{"hideThinkingBlock":true}\\n\' >"$SETTINGS"\n'
       'RB_OUT=$(bash "$TUNER" ${ARGS[@]+"${ARGS[@]}"} 2>&1) || RB_RC=$?')
assert old in s, "M3 anchor not found"
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY

# M4: every apply run writes DIFFERENT bytes, so a second run is no longer
# byte-identical. This targets the TUNER, not the policy: appending a byte from
# the policy side is self-compensating, because the tuner rewrites the whole file
# from its parsed document on every run and therefore erases what was appended
# before the policy adds it back (measured — a mutation that does not break the
# property it claims proves nothing). A content-dependent write is the mutation
# that genuinely breaks idempotency.
write_mutator M4 <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = '    p.write_text(json.dumps(d, indent=2) + "\\n")'
new = ('    d["_rbRuns"] = d.get("_rbRuns", 0) + 1\n'
       '    p.write_text(json.dumps(d, indent=2) + "\\n")')
assert old in s, "M4 anchor not found"
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
PY

# Baseline first: an already-red suite kills nothing, so every verdict below would
# be meaningless.
if timeout 600 bash "$SUITE" >"$SB/baseline.log" 2>&1; then
    ok "M0 baseline suite is GREEN (the mutations below are meaningful)"
else
    nok "M0 baseline suite is RED — mutation verdicts would be meaningless"
    tail -n 20 "$SB/baseline.log"
fi

mutant() { # mutant <label> <policy|tuner> <what-it-breaks>
    local label=$1 target=$2 what=$3
    local dir=$SB/mut-$label
    local mutfile=""
    mkdir -p "$dir" || { nok "$label sandbox could not be created"; return; }
    # The policy resolves the tuner from ITS OWN directory, so the real tuner is
    # placed beside every copy (the mutation must not accidentally delete it).
    cp -- "$TUNER" "$dir/tune_pi_render_budget.sh" || { nok "$label tuner copy failed"; return; }
    cp -- "$POLICY" "$dir/apply_pi_render_budget.sh" || { nok "$label policy copy failed"; return; }
    case "$target" in
        policy) mutfile=$dir/apply_pi_render_budget.sh ;;
        tuner)  mutfile=$dir/tune_pi_render_budget.sh ;;
        *) nok "$label names an unknown mutation target: $target"; return ;;
    esac
    if ! python3 "$SB/$label.py" "$mutfile" >"$SB/$label.apply.log" 2>&1; then
        nok "$label mutation could not be applied (an unapplied mutation proves nothing)"
        sed -n '1,3p' "$SB/$label.apply.log"
        return
    fi
    if bash -n "$mutfile" 2>/dev/null; then
        ok "$label the mutated $target still parses (the mutation is a behaviour change, not a syntax error)"
    else
        nok "$label the mutated $target does not parse — it would fail for the wrong reason"
        return
    fi
    if CONSTITUTION_PI_RB_POLICY=$dir/apply_pi_render_budget.sh \
       timeout 600 bash "$SUITE" >"$SB/$label.suite.log" 2>&1; then
        nok "$label SURVIVED — $what is unproven (the suite stayed green)"
        sed -n '/^  FAIL/p' "$SB/$label.suite.log" | head -n 5
    else
        ok "$label KILLED — $what is load-bearing (the suite turned RED)"
    fi
}

mutant M1 policy "an apply run that writes nothing"
mutant M2 policy "PI_RENDER_BUDGET=off being a no-op"
mutant M3 policy "a malformed settings file being refused, not overwritten"
mutant M4 tuner  "a second run being byte-identical (idempotent)"

finish
