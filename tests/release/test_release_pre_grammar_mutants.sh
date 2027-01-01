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
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
        OLD="$old" NEW="$new" F="$d/scripts/release/$file" python3 - <<'EOF' || { printf 'BROKEN %s (anchor not found exactly once)\n' "$id"; SURV=$((SURV+1)); return; }
import os, sys
p = os.environ["F"]; s = open(p).read(); o = os.environ["OLD"]
if s.count(o) != 1: sys.exit(1)      # the anchor must occur exactly once (else the mutant is ambiguous)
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

# --- reviewer-authored mutants of round 2 (RA..RG), adopted as M22..M28 -----------------------------------
# M22 (RA) version-code domain: a 5-component release admitted (its 5th component dropped from the code)
run_mutant M22 version_grammar.py '    if len(rel) > 4 or any(c > 999 for c in rel):' '    if len(rel) > 5 or any(c > 999 for c in rel):'
# M23 (RB) RETIRED in round 4 as EQUIVALENT: under the §11.4.235(E.5) carry grammar every non-leftmost release
#     position is one digit 0..9, so weighting the 4th position 100 instead of 1000 still gives every carry id a
#     distinct, correctly ordered code (r[3] <= 9 < 100). Only the ORDER and the injectivity of the codes are
#     unchanged: the absolute values differ (`code 74` prints 222000000002000000, the mutant 22200000002000000;
#     review r5 finding F8). The documented contract of `code` is a strictly monotone integer with no caller in
#     the engine, so no test pins an absolute value and this mutant cannot be killed under that contract
#     (§11.4.201(1)). If an absolute code is ever stored (a versionCode), pin one golden value and restore M23.
# M24 (RC) version-code domain: a 4-component dev group admitted (its 4th component dropped)
run_mutant M24 version_grammar.py '        if len(sub) > 3 or any(c > 99 for c in sub):' '        if len(sub) > 4 or any(c > 99 for c in sub):'
# M25 (RD) the -dev-/-pre- mix grouped by the SPELLING of the release (74 vs 74.0) instead of the id
run_mutant M25 version_grammar.py '            lines.setdefault(_strip(rel), set()).add((phase, t))' '            lines.setdefault(rel, set()).add((phase, t))'
# M26 (RE) two spellings of one PRE id (74-pre-1, 74.0-pre-1) no longer one id
run_mutant M26 version_grammar.py '    return (_strip(rel), phase, s)' '    return (_strip(rel) if phase != PHASE_PRE else tuple(rel), phase, s)'
# M27 (RF, INVERTED): round 3 adopted RF's behaviour as the fix (a tag that begins with the prefix must be a
#     grammar id), so RF's edit is now the source; the mutant restores the round-2 digit guard that let
#     `helixconstitution-vnext` through as "foreign"
run_mutant M27 version_grammar.py '    if not tag.startswith(prefix):
        return  # a foreign tag (another prefix)' '    if not tag.startswith(prefix) or not tag[len(prefix):][:1].isdigit():
        return  # a foreign tag (another prefix)'
# M28 (RG) HOME guard, positive half: the token file is never sourced even when HOME is set
run_mutant M28 release_all.sh 'if [ -n "${HOME:-}" ] && [ -f "$HOME/api_keys.sh" ]; then' 'if false && [ -n "${HOME:-}" ] && [ -f "$HOME/api_keys.sh" ]; then'
# --- round 3 (this round's own changes) ---------------------------------------------------------------------
# M29 the release-notes fallback back to the unscoped text sort (F1)
run_mutant M29 release_all.sh 'prev="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg prev "$TAG_PREFIX" "$TAG" 2>/dev/null)" || prev=""' "prev=\"\$(git tag --sort=-v:refname | sed -n '2p')\""
# M30 the no-config multi-prefix refusal dropped (the newest line by date is guessed again; F1 / O-1)
run_mutant M30 release_all.sh 'if [ "$(printf '"'"'%s\n'"'"' "$_vpfx" | grep -c .)" -gt 1 ]; then' 'if false; then'
# M31 the code's trailing-zero stripping dropped (74.0.0.0.0 refused again, two spellings get two answers)
run_mutant M31 version_grammar.py '    rel = _strip(rel)                       # `74.0.0.0.0` is the id `74`: one id, one code' '    pass'

# M32 the no-config discovery back to the dotted-only pattern (an undotted line reads as "no version tag")
run_mutant M32 release_all.sh "| grep -E 'v[0-9]+(\\.[0-9]+)*(-(dev|pre)-[0-9]+(\\.[0-9]+)*)?\$')\"" "| grep -E 'v[0-9]+\\.[0-9]+')\""
# M33 the discovery pattern unanchored (a name merely containing v1.2 counts as a version tag again)
run_mutant M33 release_all.sh "(-(dev|pre)-[0-9]+(\\.[0-9]+)*)?\$')\"" "(-(dev|pre)-[0-9]+(\\.[0-9]+)*)?')\""
# --- round 4 (r3 review F2/F4/F5/F6) ---------------------------------------------------------------------------
# M34 the r3 notes fallback restored verbatim: the newest OTHER grammar tag (F5: with v75 present, v74's notes
#     were computed from v75)
run_mutant M34 release_all.sh 'prev="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg prev "$TAG_PREFIX" "$TAG" 2>/dev/null)" || prev=""' 'prev="$(git tag -l "${TAG_PREFIX}[0-9]*" 2>/dev/null | vg sort "$TAG_PREFIX" 2>/dev/null | grep -vxF -- "$TAG" | tail -1)"'
# M35 (RA analog) `vg prev` returns the OLDEST earlier tag instead of the immediate predecessor
run_mutant M35 version_grammar.py '    return before[-1] if before else None' '    return before[0] if before else None'
# M36 (RB analog) `vg prev` picks the newest tag that is merely DIFFERENT from TAG (a later one included)
run_mutant M36 version_grammar.py '    before = [t for t, v in versions_of(prefix, [t for t in tags if t.strip() != tag]) if key(v) < k]' '    before = [t for t, v in versions_of(prefix, [t for t in tags if t.strip() != tag]) if key(v) != k]'
# M37 the log range ends at HEAD again for a tag that already exists (publishing v74 lists commits after v74)
run_mutant M37 release_all.sh 'git rev-parse -q --verify "refs/tags/$TAG" >/dev/null 2>&1 && end="$TAG"' 'git rev-parse -q --verify "refs/tags/$TAG" >/dev/null 2>&1 && end=HEAD'
# M38 (RC, r3 review F6) the next pre number counted instead of continued: with only -pre-2 present, -pre-2 is
#     wanted again (len 1 + 1) and -pre-3 refused
run_mutant M38 version_grammar.py '        want = (max(pres) + 1) if pres else 1' '        want = (len(pres) + 1) if pres else 1'
# M39 (F2) the r3 component form restored: a non-leftmost position may be 10 or more, so `74-dev-0.0.10` and
#     `73.10` are accepted (and bumped) while the carry gate FAILs them
run_mutant M39 version_grammar.py 'DOTTED = LEFT + r"(?:\.[0-9])*"' 'DOTTED = LEFT + r"(?:\.[0-9]+)*"'
# M40 the `prev` subcommand dropped (the notes fallback then has no predecessor and falls back to -20)
run_mutant M40 version_grammar.py '        elif cmd == "prev" and len(args) == 2:' '        elif False:'
# --- round 2 (review r1 F4): the trailing-newline refusal; fullmatch put back to match in parse
# M41 parse accepts a trailing newline again
run_mutant M41 version_grammar.py '    m = VER_RE.fullmatch(ver)' '    m = VER_RE.match(ver)'
# (a second mutant on check-explicit's own `fullmatch` is EQUIVALENT: check-explicit then calls parse, which
#  refuses the newline; measured, the suite output is unchanged)
# --- round 3 structural: the O-3 / O-2 spotted items live in release_changelog.py and the carry gate; their
#     paired mutants are in tests/release/test_release_changelog.sh (M4) and
#     scripts/gates/cm_release_tag_carry_mutation_test.sh (O-2-reverted)
printf '\nmutants: KILLED=%d SURVIVED_OR_BROKEN=%d\n' "$KILLED" "$SURV"
[ "$SURV" -eq 0 ] && [ "$KILLED" -ge 40 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
