#!/usr/bin/env bash
# cm_script_target_shell_parseable_mutation_test.sh — paired §1.1 meta-test for
# cm_script_target_shell_parseable.sh (CM-SCRIPT-TARGET-SHELL-PARSEABLE, §11.4.67).
#
# ── Purpose ───────────────────────────────���──────────────────────────────────
# Proves the gate is REAL, and proves it on the CONDITION rather than on an
# artefact the gate happens to read. The condition of §11.4.67 is "every
# in-scope shell script parses under the shell its shebang declares", so every
# case below builds a scratch PROJECT TREE carrying real `.sh` files and asks
# the gate to judge it — no ledger, register or record is mutated anywhere in
# this harness.
#
# Cases (each a whole tree):
#   G1 clean tree: one bash script + one POSIX sh script    -> exit 0
#   G2 a script with an unclosed `if` (broken under bash)   -> exit 1
#   G3 a `#!/bin/sh` script using process substitution
#      (`<(...)`) — the EXACT §11.4.67 incident class      -> exit 1
#   G4 the same broken file UNDER a `fixtures/` directory
#      (a golden-bad fixture is deliberately malformed)     -> exit 0
#                                                             (§11.4.201(1):
#                                                              the exemption must
#                                                              not become a
#                                                              false refusal)
#   G5 a tree with no in-scope script at all                -> exit 3, never 0
#
# Paired mutations (each is a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control — an unmodified copy passes every case (the harness
#                          itself is not the reason a mutant is caught)
#   GM1 C1 disabled      -> G2 must be caught (bash parse check is load-bearing)
#   GM2 C2 disabled      -> G3 must be caught (target-shell check load-bearing)
#   GM3 scope widened    -> G4 must be caught (the fixtures exemption must not
#                          swallow unbounded breakage: with the exemption
#                          removed from the scope rule the golden-bad fixture
#                          becomes a FAIL, proving the exemption line is the
#                          thing that produces G4's exit 0 and is itself live)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_script_target_shell_parseable_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_SHELLPARSE_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants; it never affects the real gate's verdict logic,
#   which reads only --root/--roots).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). Read-only w.r.t. the repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, sh, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.67, §11.4.201(1)/(6)/(7)(b), §11.4.6,
#   §11.4.18 (the gate's guide:
#   docs/scripts/cm_script_target_shell_parseable.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_SHELLPARSE_GATE_UNDER_TEST:-$HERE/cm_script_target_shell_parseable.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_shellparse_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# fixture <dir> <mode> : build a whole scratch PROJECT TREE for one case
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d/scripts"
    case "$mode" in
        clean)
            printf '%s\n' '#!/bin/bash' 'set -eu' 'echo clean' > "$d/scripts/ok_bash.sh"
            printf '%s\n' '#!/bin/sh' 'echo "clean"' 'exit 0' > "$d/scripts/ok_posix.sh"
            ;;
        broken-bash)
            printf '%s\n' '#!/bin/bash' 'if true; then' '  echo unclosed' > "$d/scripts/broken.sh"
            ;;
        bashonly-sh)
            printf '%s\n' '#!/bin/sh' 'cmp <(echo a) <(echo b)' > "$d/scripts/bashonly.sh"
            ;;
        fixture-broken)
            mkdir -p "$d/scripts/x/tests/fixtures/case_bad"
            printf '%s\n' '#!/bin/sh' 'if true; then' '  echo deliberately broken golden-bad fixture' \
                > "$d/scripts/x/tests/fixtures/case_bad/broken_syntax_gate.sh"
            printf '%s\n' '#!/bin/sh' 'echo "clean"' > "$d/scripts/ok_posix.sh"
            ;;
        empty)
            rmdir "$d/scripts"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

# expect <case-id> <expected-rc> <fixture-mode> <gate>
expect() {
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 clean          "$g"
    expect G2 1 broken-bash    "$g"
    expect G3 1 bashonly-sh    "$g"
    expect G4 0 fixture-broken "$g"
    expect G5 3 empty          "$g"
}

echo "== the real gate, judged on the CONDITION (a scratch project tree) =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_C1_bash_parse_disabled \
    '    if ! err="$("${TIMEOUT_CMD[@]}" bash -n "$f" 2>&1)"; then' \
    '    if false; then'
mutate GM2_C2_target_shell_disabled \
    '    if ! err="$("${TIMEOUT_CMD[@]}" sh -n "$f" 2>&1)"; then' \
    '    if false; then'
mutate GM3_fixtures_exemption_removed \
    '            */fixtures/*) EXEMPT_N=$((EXEMPT_N + 1)) ;;' \
    '            */fixtures/*) printf "%s\n" "$_f" >> "$IN_SCOPE_LIST" ;;'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
