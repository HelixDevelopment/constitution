#!/usr/bin/env bash
# scripts/custody/guards/con652_full_suite_tree_ident_submodule_argv_live.sh
#
# Purpose : LIVE regression guard for CON-652 — full-suite tree_ident: the submodule
#           foreach command became TWO argv entries in a lint change (fce6556f), so every
#           checkout with an initialised submodule reported dirty=unknown
#           (PARTIAL-DIRTY-TREE rc 10, never a §11.4.40 retest). The fix (1ea5e59c, the
#           commit that restored the single-argv-entry command) makes tree_ident read
#           the per-submodule status again.
#
#           The defect is the DEPLOYED engine's DECISION on a real git checkout, so this
#           guard builds a throwaway repository with ONE initialised submodule, loads
#           the artifact `scripts/full_suite/run_full_suite.py` as a real python3 module
#           and calls its own `tree_ident(root)` — never a grep of the source text: the
#           pre-fix argv shape reads as an ordinary list of strings and only git's exit
#           status on the real fixture tells the two artifacts apart.
#           Measured polarity (2026-12-07 worktree measurement): the blob
#           `git:1ea5e59c^:scripts/full_suite/run_full_suite.py` yields `dirty=unknown`;
#           the blob at 1ea5e59c and at HEAD yields `dirty=clean`.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             E0  identity needle: the artifact defines tree_ident.
#             N0  control needle: the fixture really has exactly one initialised
#                 submodule, so the foreach body really runs (a zero-submodule fixture
#                 would make every shape pass and prove nothing).
#             N1  positive needle: after an untracked file is added the SAME engine
#                 reports a dirty tree (a non-empty dirty list, dirty != clean), so a
#                 `clean` reading is a measurement and not an engine that never looks.
#             N2  determinism: the artifact observation runs twice and must agree (§11.4.50).
#
# Usage   : con652_full_suite_tree_ident_submodule_argv_live.sh [--artifact <path>]
#           --artifact  the engine under test. Default: this repository's
#                       `scripts/full_suite/run_full_suite.py`. The custody pair points
#                       this at the file the live deployment target installed.
#
# Inputs  : the artifact file; git, python3 (3.9+), mktemp, sha256sum, scripts/lib/safe_rm.sh.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line. Lines carry case
#           ids only — never a temporary path — so three iterations are byte-identical
#           apart from the ARTIFACT_SHA256 line, which is evidence, not verdict.
# Exit    : 0 every observation passed | 1 an observation failed |
#           2 the artifact or a prerequisite is unusable (a PASS there would be a bluff).
# Side-effects: one mktemp station under $TMPDIR holding the fixture repositories,
#           removed on exit through `safe_rm_rf` (§11.4.287). Nothing else is written.
# Deps    : bash, git, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-652 (the item), `scripts/full_suite/run_full_suite.py` (subject),
#           `tests/test_full_suite_tree_ident_submodules.sh` (the item's own regression
#           test, whose fixture this guard reuses in spirit), CON-030 (the item whose
#           end-to-end assertion surfaced it),
#           `scripts/custody/probes/live_artifact_probe.sh` and
#           `scripts/custody/probes/live_items.tsv` (live target driver and row),
#           `docs/scripts/con652_full_suite_tree_ident_submodule_argv_live.md` (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273,
#           §11.4.199 (the exact reproduction sequence), §11.4.287.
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
ARTIFACT="${REPO}/scripts/full_suite/run_full_suite.py"
ITEM="652"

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
for b in python3 git sha256sum mktemp; do
    command -v "$b" >/dev/null 2>&1 || { echo "VERDICT: FAIL $b is missing"; exit 2; }
done
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con652-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

if grep -q '^def tree_ident(' "$ARTIFACT" 2>/dev/null; then
    ok "E0: identity needle -- the artifact defines tree_ident, so it is the engine under test"
else
    bad "E0: the artifact defines no tree_ident" "refusing to grade a file that is not the CON-652 subject"
fi

gitc() { git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
# Fixture: a repository with ONE initialised submodule, the most ordinary path possible
# (the defect is the ARGV SHAPE, not a special character).
git init -q "${STATION}/lib" && gitc "${STATION}/lib" commit -q --allow-empty -m i || { echo "VERDICT: FAIL fixture lib"; exit 2; }
git init -q "${STATION}/root" && gitc "${STATION}/root" commit -q --allow-empty -m init || { echo "VERDICT: FAIL fixture root"; exit 2; }
git -C "${STATION}/root" -c protocol.file.allow=always submodule add -q "${STATION}/lib" sub >/dev/null 2>&1 || { echo "VERDICT: FAIL fixture submodule add"; exit 2; }
gitc "${STATION}/root" add -A && gitc "${STATION}/root" commit -q -m s || { echo "VERDICT: FAIL fixture commit"; exit 2; }

nsub="$(git -C "${STATION}/root" submodule status --recursive 2>/dev/null | grep -c .)"
if [ "$nsub" = "1" ]; then
    ok "N0: control needle -- the fixture has exactly one initialised submodule (the foreach body really runs)"
else
    bad "N0: the fixture has ${nsub} initialised submodules, expected 1" "a zero-submodule fixture would prove nothing"
fi

cp -f "$ARTIFACT" "${STATION}/engine.py" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
IDENT_PY="${STATION}/ident.py"
cat >"$IDENT_PY" <<'PY'
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("engine_under_test", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
ident, dirty = mod.tree_ident(sys.argv[2])
word = ident.split("dirty=")[-1].split(" ign=")[0]
print("clean" if word == "clean" else ("unknown" if word == "unknown" else "dirty"), len(dirty))
PY
observe() { python3 -I "$IDENT_PY" "${STATION}/engine.py" "${STATION}/root" 2>&1; }

obs1="$(observe)" || { echo "VERDICT: FAIL the engine could not be loaded or tree_ident raised: $(printf '%s' "$obs1" | tail -1 | cut -c1-120)"; exit 2; }
if [ "$obs1" = "clean 0" ]; then
    ok "A0: tree_ident on a clean checkout with an initialised submodule reads dirty=clean with no dirty path (the CON-652 defect is absent)"
else
    bad "A0: tree_ident on a clean checkout with an initialised submodule reads '${obs1}'" "expected 'clean 0'; 'unknown' is the two-argv defect (PARTIAL-DIRTY-TREE, never a §11.4.40 retest)"
fi

obs2="$(observe)" || obs2="unreadable"
if [ "$obs2" = "$obs1" ]; then
    ok "N2: the live observation is repeatable (identical reading both times)"
else
    bad "N2: the live observation is not repeatable" "the two readings differed (§11.4.50)"
fi

: >"${STATION}/root/untracked_needle.txt"
obs3="$(observe)" || obs3="unreadable"
case "$obs3" in
    "dirty "*) ok "N1: positive needle -- an untracked file makes the SAME engine report a dirty tree, so 'clean' above is a measurement" ;;
    *) bad "N1: the engine did not report the untracked file as dirty ('${obs3}')" "the instrument cannot see a dirty tree, so 'clean' would mean nothing (§11.4.201(6))" ;;
esac

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the deployed engine's tree_ident read a real checkout with an initialised submodule through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
