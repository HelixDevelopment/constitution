#!/usr/bin/env bash
# scripts/custody/guards/con674_destructive_guard_home_guarded_expansion_live.sh
#
# Purpose : LIVE regression guard for CON-674 — Destructive-path guard: class H does not fire on the 2026-10-23 incident shape when the delete uses ${HOME:?}.
#           Class H was decided on the expansion at the delete site, so the guarded `${HOME:?}` laundered a tainted HOME assignment (`W="$2"; export HOME="$W/home"; ...`).
#
#           The defect is the DEPLOYED guard's DECISION on a real hook payload, so
#           this guard runs `scripts/hooks/guard-destructive-paths.py` as a real
#           python3 process, feeds it PreToolUse JSON on stdin and reads its exit
#           status (0 allow, 2 block) — never a grep of the source text. The payloads
#           are DATA assembled by `lib/destructive_guard_payloads.py` and travel only
#           over stdin, so no payload is ever shell text (§11.4.287(D)).
#
#           Fix: class H is decided on the ASSIGNMENT, not on the delete-site expansion (first blocking revision 1aabae517).
#           Measured polarity (2026-12-07 worktree measurement): the guard blob
#           `git:1aabae517^:scripts/hooks/guard-destructive-paths.py` ALLOWS the item's
#           shape (rc 0) and the blob at 1aabae517 and at HEAD BLOCKS it (rc 2).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)), carried by the shared runner:
#             E0  identity needle: the artifact is the §11.4.287 destructive-path guard.
#             N0  positive needle: a plain recursive delete of the home root is BLOCKED,
#                 so an allowed item case later is a measurement, not a dead instrument.
#             N1  golden-FALSE: a harmless command is ALLOWED.
#             N2  golden-FALSE carrier: prose that only mentions the trigger words is
#                 ALLOWED, so an "arm everything" guard cannot pass this either.
#             N3  determinism: the whole observation runs twice and must agree (§11.4.50).
#
# Usage   : con674_destructive_guard_home_guarded_expansion_live.sh [--artifact <path>]
#           --artifact  the guard under test. Default: this repository's
#                       `scripts/hooks/guard-destructive-paths.py`. The custody pair
#                       points this at the file the live deployment target installed.
#
# Inputs  : the artifact file; `scripts/custody/guards/lib/destructive_guard_payloads.py`;
#           python3 (3.9+), sha256sum.
# Outputs : one PASS/FAIL line per case plus a final VERDICT: line. Lines carry case
#           ids and counts only — never a temporary path — so three iterations are
#           byte-identical apart from the ARTIFACT_SHA256 line, which is evidence.
# Exit    : 0 every observation passed | 1 an observation failed |
#           2 the artifact, the runner or a prerequisite binary is unusable.
# Side-effects: none. The guard under test only reads the JSON it is given; nothing is
#           written and nothing is deleted.
# Deps    : bash, python3 (3.9+), sha256sum.
# Cross-refs: CON-674 (the item), CON-373 / CON-674 / CON-675 (the sibling guard
#           items sharing `lib/destructive_guard_payloads.py`),
#           `scripts/hooks/guard-destructive-paths.py` (subject),
#           `scripts/hooks/test_guard_destructive_paths.sh` (the guard's own suite),
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (live target driver and row),
#           `docs/scripts/con674_destructive_guard_home_guarded_expansion_live.md` (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273,
#           §11.4.287.
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter (§11.4.35).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied line:
# $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel` of this guard,
# then the guard's own relative fallback. See guard_paths.sh.
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/hooks/guard-destructive-paths.py"
ITEM="674"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,62p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }
RUNNER="${REPO}/scripts/custody/guards/lib/destructive_guard_payloads.py"
[ -f "$RUNNER" ] || { echo "VERDICT: FAIL the shared payload runner is absent: $RUNNER"; exit 2; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

fail=0
# E0: identity needle — the artifact is the section 11.4.287 guard, not some other file.
if grep -qF '11.4.287' "$ARTIFACT" 2>/dev/null; then
    echo "PASS E0: identity needle -- the artifact names section 11.4.287, so it is the destructive-path guard"
else
    echo "FAIL E0: the artifact does not name section 11.4.287 | refusing to grade a file that is not the guard under test"
    fail=1
fi

out1="$(python3 -I "$RUNNER" --guard "$ARTIFACT" --item "$ITEM" 2>&1)"; rc1=$?
printf '%s\n' "$out1" | grep -v '^SUMMARY '
if [ "$rc1" -eq 2 ]; then
    echo "VERDICT: FAIL the payload runner could not drive the guard (rc 2)"
    exit 2
fi
[ "$rc1" -eq 0 ] || fail=1

# N3: determinism — the same observation twice must agree.
out2="$(python3 -I "$RUNNER" --guard "$ARTIFACT" --item "$ITEM" 2>&1)"
if [ "$out2" = "$out1" ]; then
    echo "PASS N3: the live observation is repeatable (identical verdict lines both times)"
else
    echo "FAIL N3: the live observation is not repeatable | the two runs differed (§11.4.50)"
    fail=1
fi

echo ""
nfail="$(printf '%s\n' "$out1" | grep -c '^FAIL ' || true)"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS ($(printf '%s\n' "$out1" | grep -c '^PASS ') runner cases + identity + determinism; the deployed guard decided every CON-674 payload through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${nfail} runner case(s) failed or a control failed)"
exit 1
