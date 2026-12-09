#!/usr/bin/env bash
# scripts/custody/guards/con513_render_placeholder_live.sh
#
# Purpose : LIVE regression guard for CON-513 — render_release_entry.py accepted
#           DRAFT and lander placeholder text in MANUAL keys (and a cut_date that
#           is not a calendar date) and exited 0, so a release entry could ship
#           with `<CON-NNN>` or `2026-13-45` where a real date belongs. The
#           defect is a property of a REAL interpreter's decision on a REAL
#           input, so this guard OBSERVES that decision: it runs the DEPLOYED
#           renderer as a python3 process, feeds it a template/facts/manual
#           fixture, and reads the process's own exit status and rendered
#           output. No part of the verdict is inferred from the source text:
#           the pre-fix source has no placeholder check at all, which reads as
#           "no bug" to a grep and only a live run distinguishes.
#
# Usage   : con513_render_placeholder_live.sh [--artifact <path>]
#           --artifact   the render_release_entry.py under test. Default: the
#                        repository's own scripts/release/render_release_entry.py.
#                        The CON-513 custody pair points this at the file the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes, not the working tree.
#
# Inputs  : the artifact file; python3; mktemp; the fixture written by this guard
#           (a one-placeholder template, an empty FACTS file, a MANUAL block).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable,
#           python3 is missing, or the sanctioned delete helper cannot load).
# Side-effects: one mktemp station holding the fixture, removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete). The artifact
#           is never modified.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-513 (rehearsal B-M4 of the v73.4 dry run; the fix landed in
#           87923dc6, so `87923dc6^` is the artifact the guard never passed);
#           the item's own regression test tests/release/test_render_release_entry.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); docs/scripts/con513_render_placeholder_live.md
#           (the §11.4.18 guide); §11.4.115(F) (machine-written verdicts),
#           §11.4.50 (determinism), §11.4.289(D) (live target identity),
#           §11.4.292 (reproduce live first), §11.4.273 (control-needled
#           instruments), §11.4.201(1) (the accept-direction needle).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/release/render_release_entry.py}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

# ── the station: the fixture the deployed renderer reads ────────────────────
# The renderer's interface is `[--draft] TEMPLATE FACTS MANUAL`, so the fixture is
# the smallest input that exercises the MANUAL:cut_date path and nothing else:
# one template line, an empty FACTS file (its reader accepts zero lines), and one
# MANUAL block whose single line is the value under observation.
STATION="$(mktemp -d "${TMPDIR:-/tmp}/con513-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT

TPL="${STATION}/template.md"
FACTS="${STATION}/facts.env"
MANUAL="${STATION}/manual.txt"
printf 'cut: {{MANUAL:cut_date}}\n' >"$TPL"
: >"$FACTS"

# run [--draft] VALUE: put VALUE in the MANUAL block, run the DEPLOYED renderer as
# a real process, and set RC to its exit status and OUT to everything it printed.
run() {
    local draft="" val
    if [ "${1:-}" = "--draft" ]; then draft="--draft"; shift; fi
    val="$1"
    printf '@@cut_date\n%s\n' "$val" >"$MANUAL"
    OUT="$(python3 -I "$ARTIFACT" $draft "$TPL" "$FACTS" "$MANUAL" 2>&1)"
    RC=$?
}

# The artifact's own content hash is evidence for the record, never for the
# verdict: it differs between the RED and the GREEN, and is identical for the
# control and the GREEN.
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── N0: control needle — the instrument must SEE an accepted value ──────────
# A real calendar date is the value the renderer was always meant to accept. If
# the deployed renderer refuses it, this run cannot tell "the placeholder check
# works" from "the renderer is broken for every input", so the observation is
# refused rather than passed (§11.4.201(7)(b), §11.4.273).
run "2026-11-16"
if [ "$RC" -eq 0 ] && [ "$OUT" = "cut: 2026-11-16" ]; then
    ok "N0: control needle -- the deployed renderer accepts a real calendar date and renders it verbatim"
else
    bad "N0: the control needle failed -- the deployed renderer did not accept a real calendar date (rc ${RC}: ${OUT//$'\n'/ })" \
        "the instrument cannot see the accept direction, so no later verdict would mean anything"
fi

# ── N1..N3: the defect surface — a placeholder MANUAL value must be refused ─
# Each case is one class of the B-M4 defect. The refusal must be the renderer's
# own PLACEHOLDER refusal, not a crash: a traceback would satisfy "non-zero" while
# proving nothing (§11.4.1 FAIL-bluff).
refused_as_placeholder() { # $1 case id, $2 value under observation
    run "$2"
    case "$OUT" in
        *placeholder*) ;;
        *) bad "$1: the deployed renderer did not refuse '$2' with a placeholder diagnostic (rc ${RC}: ${OUT//$'\n'/ })" \
                "a non-zero exit alone is not the refusal this item is about"; return ;;
    esac
    if [ "$RC" -ne 0 ]; then
        ok "$1: the deployed renderer refuses '$2' (rc ${RC}, placeholder diagnostic)"
    else
        bad "$1: the deployed renderer ACCEPTED '$2' and exited 0 -- the placeholder reaches a real release entry (the CON-513 defect)" \
            "${OUT//$'\n'/ }"
    fi
}

refused_as_placeholder "N1" "2026-13-45"      # month 13: matches YYYY-MM-DD, is not a calendar date
refused_as_placeholder "N2" "<CON-NNN>"       # a lander placeholder token
refused_as_placeholder "N3" "DRAFT"           # the draft word

# ── N4: --draft is the ONE rehearsal path, and it marks its output ──────────
# The fix's contract is "refused unless --draft"; without the flag there is no
# escape and with it the entry is unmistakably marked so tag_and_release.sh can
# refuse to cut a release from it. Both halves are observed here.
run --draft "<CON-NNN>"
case "$OUT$RC" in
    *"DRAFT RENDER"*) ;;
    *) bad "N4: --draft did not mark its render as a draft (rc ${RC}: ${OUT//$'\n'/ })" \
            "an unmarked rehearsal is the bluff the marker exists to prevent" ;;
esac
if [ "$RC" -eq 0 ] && [ "$(printf '%s' "$OUT" | grep -c 'DRAFT RENDER')" -ge 1 ]; then
    ok "N4: --draft renders the placeholder value and marks the output as a draft render"
fi

# ── N5: determinism — the same live observation twice must agree ────────────
# A needle, not a defect assertion: it fails only when two runs of the SAME
# artifact disagree, which would make every other line here untrustworthy.
run "2026-13-45"; rc_a=$RC
run "2026-13-45"; rc_b=$RC
if [ "$rc_a" -eq "$rc_b" ]; then
    ok "N5: the live observation is repeatable (rc ${rc_b} both times)"
else
    bad "N5: the live observation is not repeatable (rc ${rc_a} then ${rc_b})"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed renderer observed through a real python3 process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
