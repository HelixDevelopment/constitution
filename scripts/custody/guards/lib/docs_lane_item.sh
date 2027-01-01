#!/usr/bin/env bash
# scripts/custody/guards/lib/docs_lane_item.sh
#
# Purpose : the ONE implementation behind the per-item custody guards of the
#           2026-12-06 docs lane (CON-008, CON-271, CON-399, CON-252). Every one
#           of those items is graded by a section of
#           docs/qa/docs_lane_2026_12_06/check.sh; this library hands the
#           artifact under test to that REAL check on a small station and reads
#           only the assertion lines of the one item, so the four thin wrappers
#           differ in DATA (item, subject path, line prefix, expected count,
#           support files), never in mechanism (§11.4.251).
# Usage   : . lib/docs_lane_item.sh
#           docs_lane_item_run <ITEM> <subject-rel> <line-prefix> <expect-n> \
#                              <artifact> <repo> [support-rel ...]
# Inputs  : the artifact (a file, or for a directory-class subject a directory);
#           <repo> carrying docs/qa/docs_lane_2026_12_06/check.sh and the support
#           files (repo-relative; copied unchanged beside the artifact).
# Outputs : PASS/FAIL lines copied from check.sh for that item, plus controls
#           E0 (artifact present and non-empty), N0 (the check reported exactly
#           <expect-n> assertion lines for this item: a blind or renamed check
#           cannot read as a pass, §11.4.201(6)), N2 (two runs agree, §11.4.50).
#           Ends with `VERDICT: PASS|FAIL`.
# Exit    : 0 all assertions passed | 1 one failed | 2 unusable input.
# Side-effects: one mktemp station removed on exit via safe_rm_rf (§11.4.287).
# Deps    : bash, grep, cp, mktemp; scripts/lib/safe_rm.sh of <repo>.
# Cross-refs: docs/qa/docs_lane_2026_12_06/check.sh, the four guards
#           con008_/con271_/con399_/con252_*_live.sh, §11.4.115(F), §11.4.273.

docs_lane_item_run() {
    local item="$1" subj="$2" pfx="$3" expect="$4" art="$5" repo="$6"
    shift 6
    local check="${repo}/docs/qa/docs_lane_2026_12_06/check.sh"
    [ -e "$art" ] || { echo "VERDICT: FAIL the artifact under test is absent: $art"; return 2; }
    [ -f "$check" ] || { echo "VERDICT: FAIL the docs-lane check is absent: $check"; return 2; }
    # shellcheck source=/dev/null
    . "${repo}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load safe_rm.sh"; return 2; }
    local st
    st="$(mktemp -d "${TMPDIR:-/tmp}/docslane-${item}.XXXXXX")" || { echo "VERDICT: FAIL no station"; return 2; }
    local pass=0 fail=0 rc=0
    mkdir -p "${st}/$(dirname "$subj")" || { safe_rm_rf "${st:?}" >/dev/null 2>&1; return 2; }
    if [ -d "$art" ]; then
        mkdir -p "${st}/${subj}" && cp -R "$art"/. "${st}/${subj}/" || { safe_rm_rf "${st:?}" >/dev/null 2>&1; return 2; }
    else
        cp -f "$art" "${st}/${subj}" || { safe_rm_rf "${st:?}" >/dev/null 2>&1; return 2; }
    fi
    local s
    for s in "$@"; do
        mkdir -p "${st}/$(dirname "$s")" && cp -f "${repo}/${s}" "${st}/${s}" || {
            echo "VERDICT: FAIL cannot stage support file ${s}"; safe_rm_rf "${st:?}" >/dev/null 2>&1; return 2; }
    done
    if [ -d "$art" ]; then
        [ -n "$(find "$art" -type f -print -quit 2>/dev/null)" ] && echo "PASS E0: identity needle -- the artifact directory holds files" \
            && pass=$((pass + 1)) || { echo "FAIL E0 | the artifact directory is empty"; fail=$((fail + 1)); }
    elif [ -s "$art" ]; then
        echo "PASS E0: identity needle -- the artifact is a non-empty file"; pass=$((pass + 1))
    else
        echo "FAIL E0 | the artifact is empty"; fail=$((fail + 1))
    fi
    local out1 out2 lines1 lines2 n
    out1="$(bash "$check" --root "$st" 2>&1)" || true
    out2="$(bash "$check" --root "$st" 2>&1)" || true
    lines1="$(printf '%s\n' "$out1" | grep -E "^(PASS|FAIL) ${pfx}" || true)"
    lines2="$(printf '%s\n' "$out2" | grep -E "^(PASS|FAIL) ${pfx}" || true)"
    n="$(printf '%s\n' "$lines1" | grep -c . || true)"
    if [ "$n" -eq "$expect" ]; then
        echo "PASS N0: instrument needle -- the docs-lane check reported ${n} assertion line(s) for ${item}"; pass=$((pass + 1))
    else
        echo "FAIL N0 | the docs-lane check reported ${n} assertion line(s) for ${item}, expected ${expect} (blind or renamed instrument)"; fail=$((fail + 1))
    fi
    local l
    while IFS= read -r l; do
        [ -n "$l" ] || continue
        case "$l" in
            PASS\ *) pass=$((pass + 1)); echo "$l" ;;
            *) fail=$((fail + 1)); echo "${l%%:*}"; ;;
        esac
    done <<EOF_LINES
${lines1}
EOF_LINES
    if [ "$lines1" = "$lines2" ]; then
        echo "PASS N2: the observation is repeatable (${n} line(s) both times)"; pass=$((pass + 1))
    else
        echo "FAIL N2 | two runs over the same station disagree"; fail=$((fail + 1))
    fi
    safe_rm_rf "${st:?}" >/dev/null 2>&1 || true
    echo ""
    if [ "$fail" -eq 0 ]; then
        echo "VERDICT: PASS (${pass} assertions; the docs-lane check graded the handed artifact)"; rc=0
    else
        echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"; rc=1
    fi
    return "$rc"
}
