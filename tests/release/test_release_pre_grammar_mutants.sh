#!/usr/bin/env bash
# Purpose:  Paired §1.1 mutation test for tests/release/test_release_pre_grammar.sh. Each mutant copies
#           scripts/release/ into a scratch tree, re-introduces ONE defect in the engine or the version tool
#           (a grammar regression, an ordering regression, a dropped refusal), and runs the suite against it
#           through SRC_OVERRIDE. A mutant the suite does not fail SURVIVED and fails this test.
#           M0 is the control: the unmutated copy must PASS (otherwise every "kill" would be meaningless).
#
# Usage:    bash tests/release/test_release_pre_grammar_mutants.sh
#           Hermetic run: bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR="$TMPDIR" bash <this>
# Outputs:  KILLED/SURVIVED per mutant + a total; exit 0 iff M0 passes and every mutant is killed
# Side-effects: a mktemp -d removed by a ${VAR:?}-guarded trap; HOME is never assigned
# Dependencies: bash, git, python3
# Cross-references: §1.1, §11.4.115(F), §11.4.224(A), tests/release/test_release_pre_grammar.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUITE="$REPO/tests/release/test_release_pre_grammar.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/release-pre-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
KILLED=0; SURV=0

# mutant id | file (relative to scripts/release) | python old string | python new string
run_mutant() { # id file old new
    local id="$1" file="$2" old="$3" new="$4" d="$W/$1"
    mkdir -p "$d/scripts"; cp -a "$REPO/scripts/release" "$d/scripts/release"
    if [ -n "$file" ]; then
        OLD="$old" NEW="$new" F="$d/scripts/release/$file" python3 - <<'EOF' || { printf 'BROKEN %s (pattern not found)\n' "$id"; SURV=$((SURV+1)); return; }
import os, sys
p = os.environ["F"]; s = open(p).read(); o = os.environ["OLD"]
if s.count(o) < 1: sys.exit(1)
open(p, "w").write(s.replace(o, os.environ["NEW"], 1))
EOF
    fi
    local out rc; out="$(SRC_OVERRIDE="$d/scripts/release/release_all.sh" bash "$SUITE" 2>&1)"; rc=$?
    local fails; fails="$(printf '%s\n' "$out" | grep -c '^FAIL ')"
    if [ "$id" = M0 ]; then
        if [ "$rc" -eq 0 ]; then printf 'CONTROL-PASS M0 (unmutated copy passes)\n'
        else printf 'CONTROL-FAIL M0 rc=%s fails=%s\n' "$rc" "$fails"; SURV=$((SURV+1)); fi
    elif [ "$rc" -ne 0 ] && [ "$fails" -gt 0 ]; then
        KILLED=$((KILLED+1)); printf 'KILLED %s (%s failing cases, first: %s)\n' "$id" "$fails" "$(printf '%s\n' "$out" | grep -m1 '^FAIL ' | cut -c1-90)"
    else
        SURV=$((SURV+1)); printf 'SURVIVED %s rc=%s\n' "$id" "$rc"
    fi
}

run_mutant M0 "" "" ""
# engine: back to the text sort that reads v74-pre-1 as newer than v74 (the ordering defect)
run_mutant M1 release_all.sh 'CUR_TAG="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg newest "$TAG_PREFIX" 2>"$_vg_err")"' \
    'CUR_TAG="$(git tag -l "${TAG_PREFIX}[0-9]*" --sort=-v:refname 2>/dev/null | head -1)"'
# engine: the explicit-tag grammar check dropped (skipped / reused / backward pre numbers accepted)
run_mutant M2 release_all.sh 'git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg check-explicit' 'true || git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg check-explicit'
# grammar: the pre number may carry a leading zero or be 0
run_mutant M3 version_grammar.py '|-(pre)-([1-9][0-9]*))?$' '|-(pre)-([0-9]+))?$'
# grammar: a pre-release orders AFTER its release
run_mutant M4 version_grammar.py 'PHASE_DEV, PHASE_PRE, PHASE_REL = 0, 1, 2' 'PHASE_DEV, PHASE_PRE, PHASE_REL = 0, 3, 2'
# grammar: pre numbers compared as text (pre-10 < pre-2)
run_mutant M5 version_grammar.py '        s = (sub,)' '        s = (str(sub),)'
# grammar: the next id from REL-pre-N is the next pre-release instead of the release
run_mutant M6 version_grammar.py '        return rels' '        return "%s-pre-%d" % (rels, sub + 1)'
# grammar: a skipped pre number accepted
run_mutant M7 version_grammar.py '        if sub != want:' '        if sub < want:'
# grammar: an explicit id that orders before the newest accepted
run_mutant M8 version_grammar.py '        if not key(ver) > key(nv):' '        if False:'
# grammar: a non-grammar prefixed tag silently skipped (the "ignored" notice dropped)
run_mutant M9 version_grammar.py '            print("ignored (not the version grammar): %s" % t, file=sys.stderr)' '            pass'
# grammar: a non-grammar prefixed tag used for the order instead of ignored (the old refusal / the rc1 shape)
run_mutant M15 version_grammar.py '            print("ignored (not the version grammar): %s" % t, file=sys.stderr)
            continue' '            print("ignored (not the version grammar): %s" % t, file=sys.stderr)'
# engine: the ignored notices swallowed by --quiet-style filtering
run_mutant M16 release_all.sh "while IFS= read -r _ign; do printf '  %s\n' \"\$_ign\" >&2; done" "while IFS= read -r _ign; do :; done"
# grammar: one release line carrying -dev- and -pre- ids no longer refused
run_mutant M10 version_grammar.py '        if PHASE_DEV in phases and PHASE_PRE in phases:' '        if False:'
# grammar: version code without the phase weight (a pre-release code exceeds its release code)
run_mutant M11 version_grammar.py '    return (rel_num * 3 + phase) * 1000000 + s' '    return rel_num * 1000000 + s'
# grammar: two spellings of one id (74, 74.0) no longer recognised as the same id
run_mutant M12 version_grammar.py '    return (_strip(rel), phase, s)' '    return (rel, phase, s)'
# engine: the no-config prefix derivation no longer strips a -pre- suffix
run_mutant M13 release_all.sh "sed -E 's/(.*v)[0-9][0-9.]*(-(dev|pre)-[0-9.]+)?\$/\\1/'" "sed -E 's/(.*v)[0-9][0-9.]*\$/\\1/'"
# grammar: the code domain check removed (out-of-domain ids wrap instead of refusing)
run_mutant M14 version_grammar.py '    if len(rel) > 4 or any(c > 999 for c in rel):' '    if len(rel) > 4:'

# --- reviewer-authored mutants of round 1 (RM1, RM2, RM3, RM8, RM4), adopted verbatim ----------------------
# grammar: the mixed-kind re-check with the new explicit id dropped (a -pre- id accepted into a -dev- line)
run_mutant M17 version_grammar.py '        versions_of(prefix, [t for t, _ in existing] + [tag])  # the mixed-kind rule, with the new id' '        pass'
# grammar: pre-release phase multiplier narrowed (code(74-pre-999999) overtakes code(74))
run_mutant M18 version_grammar.py '    return (rel_num * 3 + phase) * 1000000 + s' '    return (rel_num * 3 + phase) * 100000 + s'
# grammar: dev group compared without trailing-zero stripping (-dev-0.1 and -dev-0.1.0 become two ids)
run_mutant M19 version_grammar.py '        s = _strip(sub)
    elif phase == PHASE_PRE:' '        s = tuple(sub)
    elif phase == PHASE_PRE:'
# grammar: dev-group component bound removed (code(74-dev-0.0.100) collides with code(74-dev-0.1.0))
run_mutant M20 version_grammar.py 'any(c > 99 for c in sub)' 'False'
# engine: the HOME guard reverted (needs HOME set); only a run with HOME unset can see it
run_mutant M21 release_all.sh 'if [ -n "${HOME:-}" ] && [ -f "$HOME/api_keys.sh" ]; then' 'if [ -f "$HOME/api_keys.sh" ]; then'

printf '\nmutants: KILLED=%d SURVIVED_OR_BROKEN=%d\n' "$KILLED" "$SURV"
[ "$SURV" -eq 0 ] && [ "$KILLED" -ge 21 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
