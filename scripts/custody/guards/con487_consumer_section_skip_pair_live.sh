#!/usr/bin/env bash
# scripts/custody/guards/con487_consumer_section_skip_pair_live.sh
#
# Purpose : LIVE regression guard for CON-487 — `fc097` review F1: the suite
#           `test_consumer_section_con092_red.sh` had NO leg that ran a skip and
#           a present section in the same run, so two real reviewer mutants of
#           `lib/consumer_section.sh` SURVIVED it:
#
#             RV4 (H9)  sticky section skip  — a skip stays sticky, so a later
#                       PRESENT section is skipped too and stops running;
#             RV7 (H10) skip-count reset on a present section — the counter is
#                       zeroed, so the run exits 0 where it must exit 77: a
#                       false PASS on a run that really skipped a section.
#
#           The defect is NOT the text of the suite: it is that a real mutant of
#           the real helper passes the suite unflagged. So this guard does not
#           grep the suite — it APPLIES each catalogued mutant to a replica of
#           the DEPLOYED helper and RUNS the artifact suite against it, reading
#           its exit status. A suite that cannot kill either mutant is grading
#           nothing, and the guard says so.
#
#           Discrimination (why this is not decoration, §1.1): the pre-fix
#           suite (the parent of the commit that landed the fix) has no
#           skip-then-present leg, so both mutant runs EXIT 0 — measured — and
#           the guard FAILS on it. The current suite kills both and PASSES. The
#           control needle (L0) runs the SAME artifact against the UNMUTATED
#           helper and must exit 0 on both sides, which is what makes the RED a
#           property of the artifact and not of a broken sandbox.
#
#           The mutant TEXT is never duplicated here: it is read out of the
#           canonical §1.1 mutant table in
#           `test_consumer_section_con092_mutations.sh` (H9 / H10), so the guard
#           and the mutation sweep cannot drift apart (§11.4.251).
#
# Usage   : con487_consumer_section_skip_pair_live.sh [--artifact <suite>]
#                                                     [--lib <helper>]
#                                                     [--mutants <table>]
#           --artifact  the suite under test (default: this repo's
#                       scripts/fastcycle/tests/test_consumer_section_con092_red.sh)
#           --lib       the helper the suite grades (default: `lib/` beside the
#                       artifact). Absent => exit 2, never a guess.
#           --mutants   the canonical mutant table (default:
#                       test_consumer_section_con092_mutations.sh beside the
#                       artifact). Absent => exit 2.
#
# Inputs  : the artifact suite, the helper replica, the canonical mutant table.
# Outputs : one PASS/FAIL line per assertion, each carrying its own case id so
#           the harness can compare verdict signatures across iterations
#           (§11.4.50), plus a final `VERDICT:` line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the
#           environment cannot support the observation (artifact, helper or
#           mutant table absent, `sh` missing, or a catalogued mutant no longer
#           applies), in which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). Nothing outside the station is written.
# Deps    : bash, sh, python3, mktemp, the repository's scripts/lib/safe_rm.sh.
# Cross-refs: CON-487 (the defect), CON-488 (the sibling counter-ownership
#           defect), the subject
#           scripts/fastcycle/tests/test_consumer_section_con092_red.sh, the
#           helper scripts/fastcycle/tests/lib/consumer_section.sh, the
#           canonical mutant table
#           scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh,
#           docs/qa/fastcycle_consumer_section_con487_con488_2026_12_07/README.md
#           (the captured RED/GREEN), §11.4.115(F), §11.4.50, §11.4.273,
#           §11.4.289, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           and helper paths this item names.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }

ARTIFACT="${REPO}/scripts/fastcycle/tests/test_consumer_section_con092_red.sh"
LIB=""
MUTANTS=""

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --lib)        shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --lib needs a value"; exit 2; }; LIB="$1" ;;
        --lib=*)      LIB="${1#--lib=}" ;;
        --mutants)    shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --mutants needs a value"; exit 2; }; MUTANTS="$1" ;;
        --mutants=*)  MUTANTS="${1#--mutants=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is unreadable: $ARTIFACT"; exit 2; }
ARTIFACT_DIR="$(cd "$(dirname "$ARTIFACT")" && pwd)"
[ -n "$LIB" ]     || LIB="${ARTIFACT_DIR}/lib/consumer_section.sh"
[ -n "$MUTANTS" ] || MUTANTS="${ARTIFACT_DIR}/test_consumer_section_con092_mutations.sh"
[ -f "$LIB" ]     || { echo "VERDICT: FAIL the helper under test is absent: $LIB"; exit 2; }
[ -r "$LIB" ]     || { echo "VERDICT: FAIL the helper under test is unreadable: $LIB"; exit 2; }
[ -f "$MUTANTS" ] || { echo "VERDICT: FAIL the canonical mutant table is absent: $MUTANTS"; exit 2; }
command -v sh      >/dev/null 2>&1 || { echo "VERDICT: FAIL sh is missing; it is the interpreter the suite runs under"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing; it applies the catalogued mutants"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con487-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ARTIFACT_SHA256="$(sha256sum "$ARTIFACT" | awk '{print $1}')"
printf 'ARTIFACT_SHA256: %s\n' "$ARTIFACT_SHA256"

# ── extract the catalogued mutants from the canonical table ─────────────────
# The table lives in a heredoc delimited by EOM; a mutant starts with an id line
# "<Hn> <name>|" and its body is `<old>=>"<new>`. Both are read, never retyped.
for pair in "RV4:^H9 " "RV7:^H10 "; do
    tag="${pair%%:*}"; key="${pair#*:}"
    out="${STATION}/${tag}"
    python3 -I - "$MUTANTS" "$key" "$out" <<'PY' || { echo "VERDICT: FAIL the catalogued mutant ${tag} could not be extracted from the table"; exit 2; }
import re, sys
table, key, out = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(table, encoding="utf-8").read()
start = text.find("<<'EOM'")
end = text.find("\nEOM", start)
if start < 0 or end < 0:
    sys.exit("no EOM mutant block in %s" % table)
body = text[text.find("\n", start) + 1:end]
parts = re.split(r"(?m)^(H\d+ [^|]+)\|", body)[1:]
hits = [(parts[i], parts[i + 1]) for i in range(0, len(parts), 2)
        if re.match(key, parts[i])]
if len(hits) != 1:
    sys.exit("want exactly 1 mutant matching %r, found %d" % (key, len(hits)))
name, body_txt = hits[0]
if "=>" not in body_txt:
    sys.exit("mutant %r has no old=>new separator" % name)
open(out, "w", encoding="utf-8").write(name + "\n" + body_txt.rstrip("\n"))
PY
done

# apply_mutant <tag> <dst>  — writes the mutated helper, refusing a no-op edit
apply_mutant() { # $1 tag, $2 destination path
    python3 -I - "${STATION}/$1" "$LIB" "$2" <<'PY'
import sys
spec, real, dst = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(spec, encoding="utf-8").read().split("\n", 1)
old, new = lines[1].split("=>", 1)
src = open(real, encoding="utf-8").read()
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(old))
open(dst, "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
}

# run_suite <helper> -> prints the suite's exit status
run_suite() { # $1 helper under test
    FC_CONSUMER_LIB_UNDER_TEST="$1" FC_TEST_FAILFAST=1 sh "$ARTIFACT" >"${STATION}/last.out" 2>&1
    printf '%s\n' "$?"
}

# ── L0 control needle: the SAME artifact passes on the UNMUTATED helper ─────
# Without this a "both mutants killed" result could come from a suite that fails
# for any reason at all, which would be an instrument artefact, not a kill.
rc_real="$(run_suite "$LIB")"
if [ "$rc_real" -eq 0 ]; then
    ok "L0 control-needle-unmutated-helper-passes (rc=${rc_real})"
else
    bad "L0 control-needle-unmutated-helper-passes" "rc=${rc_real}; the suite does not pass on the real helper, so a mutant 'kill' would prove nothing"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
fi

# ── L1/L2: each catalogued mutant must be KILLED by the artifact suite ──────
declare -A CASE_NAME=( [RV4]="sticky-section-skip" [RV7]="skip-count-reset-on-present-section" )
for tag in RV4 RV7; do
    mutant_helper="${STATION}/lib_${tag}.sh"
    if ! apply_mutant "$tag" "$mutant_helper" 2>"${STATION}/apply.err"; then
        echo "VERDICT: FAIL the catalogued mutant ${tag} could not be applied to the helper: $(tr '\n' ' ' <"${STATION}/apply.err")"
        exit 2
    fi
    rc1="$(run_suite "$mutant_helper")"
    verdict1="survived"; [ "$rc1" -ne 0 ] && verdict1="killed"
    # L3 determinism: the SAME pair observed twice must agree (§11.4.50)
    rc2="$(run_suite "$mutant_helper")"
    if [ "$rc1" -ne "$rc2" ]; then
        bad "L1-${tag}-${CASE_NAME[$tag]}-killed" "non-deterministic: rc ${rc1} then ${rc2}"
        continue
    fi
    if [ "$rc1" -ne 0 ]; then
        ok "L1-${tag}-${CASE_NAME[$tag]}-killed (rc=${rc1}x2)"
    else
        bad "L1-${tag}-${CASE_NAME[$tag]}-killed" "the mutant SURVIVED the artifact suite (rc=0): the suite does not exercise this behaviour"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
    fi
done

printf 'CASES: pass=%d fail=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
