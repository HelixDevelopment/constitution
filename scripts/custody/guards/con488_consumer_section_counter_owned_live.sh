#!/usr/bin/env bash
# scripts/custody/guards/con488_consumer_section_counter_owned_live.sh
#
# Purpose : LIVE regression guard for CON-488 — `consumer_section.sh` read its
#           skip counter `FC_CONSUMER_SECTIONS_SKIPPED` from whatever the CALLER
#           had exported, so the counter was inherited state rather than a fact
#           the library owns. Two measured consequences, one in each direction:
#
#             an inherited -1 plus ONE real skip   -> -1 + 1 = 0 -> `fc_consumer_exit 0`
#                                                     exits 0: a FALSE PASS, a run
#                                                     with a skipped section
#                                                     reported as a full pass
#             an inherited  1 with NOTHING skipped -> 1 > 0 -> exits 77: a FALSE
#                                                     SKIP, a complete run that is
#                                                     never allowed to pass
#
#           The defect is a property of a REAL shell process and a REAL inherited
#           environment: `sh` execs with the caller's exported counter, the
#           library either owns the counter (first source sets it to 0) or does
#           not, and the exit status is read from the process. Nothing here is
#           inferred from the source text — both revisions contain the same
#           arithmetic; only the OWNERSHIP at source time differs.
#
#           The counter is a COUNT, so the observation is two-sided on purpose:
#           a guard that only proved "one real skip still exits 77" would pass on
#           an artifact that simply STOPPED counting, and a guard that only
#           proved "an inherited 1 no longer fabricates a skip" would pass on an
#           artifact that ignored real skips. L4 holds the other half.
#
# Usage   : con488_consumer_section_counter_owned_live.sh [--artifact <path>]
#           --artifact   the consumer_section.sh under test. Default: this
#                        repository's scripts/fastcycle/tests/lib/
#                        consumer_section.sh. The CON-488 custody pair points
#                        this at the artifact the live deployment target has
#                        installed, so the guard sources the DEPLOYED bytes.
#
# Inputs  : the artifact file; sh; a writable $TMPDIR. The caller fixture this
#           guard writes is a FIXTURE INPUT (§11.4.289(C)(3)): it is the real
#           consumer of the real library, four directory levels below the
#           consumer root the library derives from $0, which is exactly how
#           every fastcycle test sources it.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact is absent, `sh` is missing,
#           or the artifact does not define the two functions under test, in
#           which case a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287). Nothing outside the station is written.
# Deps    : bash, sh, mktemp, sha256sum, the repository's scripts/lib/safe_rm.sh.
# Cross-refs: CON-488 (the defect; review fc097 F2); the subject
#           scripts/fastcycle/tests/lib/consumer_section.sh; its own tests
#           scripts/fastcycle/tests/test_consumer_section_con092_red.sh and
#           test_consumer_section_con092_mutations.sh; CON-092 / CON-093 (the
#           section-skip behaviour this guard must NOT break);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and
#           its per-item DATA row); §11.4.115(F), §11.4.50, §11.4.273
#           (control-needled instruments), §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           path and the counter variable the library owns.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/fastcycle/tests/lib/consumer_section.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v sh >/dev/null 2>&1 || { echo "VERDICT: FAIL sh is missing; it is the interpreter the library is written for"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con488-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── the caller fixture ──────────────────────────────────────────────────────
# Four levels below the consumer root, because the library derives that root
# from the caller's own $0 (`dirname "$0"/../../../..`). The root holds a real
# `specs` directory (a section that must RUN) and no `specs_absent`, so one
# section is present and one is genuinely absent.
CALLER_ROOT="${STATION}/consumer"
CALLER_DIR="${CALLER_ROOT}/a/b/c/d"
mkdir -p "$CALLER_DIR" "${CALLER_ROOT}/specs" || { echo "VERDICT: FAIL could not build the consumer tree"; exit 2; }
CALLER="${CALLER_DIR}/caller_section.sh"
cat >"$CALLER" <<EOF
#!/bin/sh
# the real consumer: sources the artifact under test, runs one present section,
# optionally one absent section, and lets the library decide the exit status.
. "${ARTIFACT}" || exit 90
fc_consumer_section "present" specs || exit 91
if [ "\${1:-}" = "with-one-skip" ]; then
    fc_consumer_section "absent" specs_absent || :
fi
fc_consumer_exit 0
EOF
chmod +x "$CALLER"

# run_case <inherited-counter|-> <present-only|with-one-skip> -> exit status
run_case() {
    local inherited="$1" mode="$2"
    if [ "$inherited" = "-" ]; then
        env -u FC_CONSUMER_SECTIONS_SKIPPED sh "$CALLER" "$mode" >/dev/null 2>&1
        return $?
    fi
    env -u FC_CONSUMER_SECTIONS_SKIPPED "FC_CONSUMER_SECTIONS_SKIPPED=${inherited}" \
        sh "$CALLER" "$mode" >/dev/null 2>&1
    return $?
}

# ── E0 control needle: the artifact really defines the two entry points ─────
if ( . "$ARTIFACT" >/dev/null 2>&1 && command -v fc_consumer_section >/dev/null 2>&1 && command -v fc_consumer_exit >/dev/null 2>&1 ) >/dev/null 2>&1; then
    ok "E0: control needle -- sourcing the artifact defines fc_consumer_section and fc_consumer_exit, so the exit status below is the library's own decision"
    NEEDLE_OK=1
else
    bad "E0: sourcing the artifact did not define its two entry points -- this is not the subject under test, refusing rather than passing"
    NEEDLE_OK=0
fi

# ── L1 the defect, direction 1: an inherited -1 must not eat a real skip ────
run_case -1 with-one-skip; L1_RC=$?
case "$L1_RC" in
    77) ok "L1: an inherited FC_CONSUMER_SECTIONS_SKIPPED=-1 plus one real skip exits 77 (SKIP), so the real skip survives the inherited value" ;;
    0)  bad "L1: an inherited -1 plus one real skip exits 0 -- a run with a skipped section is reported as a FULL PASS (the CON-488 false-PASS direction)" ;;
    *)  bad "L1: an inherited -1 plus one real skip exits ${L1_RC} instead of 77 or 0 -- the observation is not the one the defect produces" ;;
esac

# ── L2 the defect, direction 2: an inherited 1 must not fabricate a skip ────
run_case 1 present-only; L2_RC=$?
case "$L2_RC" in
    0)  ok "L2: an inherited FC_CONSUMER_SECTIONS_SKIPPED=1 with nothing skipped exits 0 (PASS), so the caller's value cannot fabricate a SKIP" ;;
    77) bad "L2: an inherited 1 with nothing skipped exits 77 -- a complete run is never allowed to pass (the CON-488 false-SKIP direction)" ;;
    *)  bad "L2: an inherited 1 with nothing skipped exits ${L2_RC} instead of 0 or 77 -- the observation is not the one the defect produces" ;;
esac

# ── L3 positive control: a clean environment still passes ──────────────────
# If this failed, L2 would be meaningless: it would mean the library refuses to
# pass at all, not that it stopped trusting the caller's counter.
run_case - present-only; L3_RC=$?
if [ "$L3_RC" -eq 0 ]; then
    ok "L3: positive control -- a clean environment with no skipped section exits 0, so L2 is not an artifact that can never pass"
else
    bad "L3: a clean environment with no skipped section exits ${L3_RC} instead of 0 -- the harness cannot produce a passing run, so L2 proves nothing"
fi

# ── L4 negative control: a REAL skip is still honoured ─────────────────────
# The other half of the two-sided observation: an artifact that simply stopped
# counting would pass L1 and L2 and report every skipped section as a PASS.
run_case - with-one-skip; L4_RC=$?
if [ "$L4_RC" -eq 77 ]; then
    ok "L4: negative control -- a clean environment with one real skip exits 77, so a genuine skipped section is still reported as a SKIP (the fix did not stop counting)"
else
    bad "L4: a clean environment with one real skip exits ${L4_RC} instead of 77 -- real skips are no longer honoured, so L1 could be satisfied by an artifact that ignores the counter"
fi

echo ""
if [ "${NEEDLE_OK:-0}" != 1 ]; then
    echo "VERDICT: FAIL (control needle blind: the artifact under test is not the section-skip library)"
    exit 1
fi
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; sh $(command -v sh), artifact $(sha256sum "$ARTIFACT" | cut -d' ' -f1))"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
