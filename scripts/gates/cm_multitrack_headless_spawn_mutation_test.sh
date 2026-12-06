#!/usr/bin/env bash
# cm_multitrack_headless_spawn_mutation_test.sh — §1.1 paired mutation test for
# CM-MULTITRACK-HEADLESS-SPAWN.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate without a paired mutation proving it CAN fail. This test
# mutates the CONDITION the gate asserts — the headless spawn contract inside
# the real `multitrack_sessions.sh` — and requires the gate to FAIL. Per the
# D43 discipline the mutations change the CONDITION (drop the terminal-result
# verdict, the stream-json invocation, the captured session id) and never an
# artefact the gate merely reads incidentally.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_multitrack_headless_spawn_mutation_test.sh [--engine-dir <dir>]
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --engine-dir <dir>  REAL engine to read the launcher from (default: the
#                       sibling ../multitrack). Every mutant is written to a
#                       fresh mktemp -d sandbox; the real engine is never touched.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One PASS/FAIL line per case, a summary, `VERDICT: PASS|FAIL`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates and removes ONE mktemp -d sandbox. Removal is guarded
#   (`${dir:?}`), §11.4.287(C).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp, sed, grep. Parses clean under bash -n.
#
# ── Cross-references ──────────────────────────────────────────────────────────
#   §1.1, §11.4.187(1), §11.4.115(F) (RED observed before GREEN),
#   §11.4.201(1) (the pristine control must PASS — a reject-everything gate
#   proves nothing), §11.4.273(7)(b) (the BLIND cases prove the needle works),
#   §11.4.287(C) (guarded deletes). Guide:
#   docs/scripts/cm_multitrack_headless_spawn.md
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every case behaved as required; 1 — at least one case misbehaved.
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_multitrack_headless_spawn.sh"
real_engine="${SCRIPT_DIR}/../multitrack"
while [ $# -gt 0 ]; do
    case "$1" in
        --engine-dir) real_engine="$2"; shift 2 ;;
        -h|--help)    sed -n '1,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "mutation_test: unknown arg '$1'" >&2; exit 1 ;;
    esac
done

LAUNCHER="multitrack_sessions.sh"
src="${real_engine}/${LAUNCHER}"
if [ ! -r "$src" ] || [ ! -r "$GATE" ]; then
    echo "❌ mutation_test: BLIND — missing '${src}' or '${GATE}'"; exit 1
fi

sandbox="$(mktemp -d "${TMPDIR:-/tmp}/cm_mths_mut.XXXXXX")" || { echo "❌ mutation_test: cannot create sandbox"; exit 1; }
cleanup() { [ -n "${sandbox:-}" ] && rm -rf "${sandbox:?}"; }
trap cleanup EXIT

fails=0
run_case() { # <label> <expect: PASS|FAIL|BLIND> <dir>
    local label="$1" expect="$2" dir="$3" out rc verdict
    out="$(bash "$GATE" --engine-dir "$dir" --quiet 2>&1)"; rc=$?
    verdict="$(printf '%s\n' "$out" | sed -n 's/^VERDICT: //p' | tail -n 1)"
    if [ "$verdict" = "$expect" ]; then
        echo "✅ ${label}: gate said VERDICT: ${verdict} (exit ${rc}) as required"
    else
        echo "❌ ${label}: expected VERDICT: ${expect}, got '${verdict}' (exit ${rc})"; fails=1
    fi
}

mk_mutant() { # <name> -> prints the mutant engine dir
    local name="$1" d
    d="${sandbox}/${name}"; mkdir -p "$d"
    printf '%s\n' "$d"
}

# C1 — CONTROL NEEDLE / pristine: an unmutated launcher must PASS (a gate that
# rejects the real tree would be the §11.4.201(1) false-positive refusal).
cp -a "$real_engine" "${sandbox}/pristine"
run_case "C1 pristine engine (control)" PASS "${sandbox}/pristine"

# M1 — the terminal-result verdict is the CONDITION: drop the is_error read and
# the launcher is back to exit-code-as-success (the §11.4.6 guess the anchor forbids).
d="$(mk_mutant m1_no_is_error)"; sed 's/is_error/is_err0r/g' "$src" > "${d}/${LAUNCHER}"
run_case "M1 is_error verdict removed" FAIL "$d"

# M2 — without the stream-json invocation no init event (hence no session_id) exists.
d="$(mk_mutant m2_no_streamjson)"; sed 's/stream-json/plain-text/g' "$src" > "${d}/${LAUNCHER}"
run_case "M2 stream-json invocation removed" FAIL "$d"

# M3 — the captured session id is what makes resume real rather than invented.
d="$(mk_mutant m3_no_session_id)"; sed 's/session_id/s3ssion_id/g' "$src" > "${d}/${LAUNCHER}"
run_case "M3 session_id capture removed" FAIL "$d"

# M4 — BENIGN mutation (control): a comment-only change must still PASS, proving
# the gate is not a reject-everything instrument.
d="$(mk_mutant m4_benign_comment)"; { cat "$src"; echo '# a benign trailing comment'; } > "${d}/${LAUNCHER}"
run_case "M4 benign comment appended (control)" PASS "$d"

# M5 — needle case: an empty launcher must be BLIND, never PASS (§11.4.273(7)(b)).
d="$(mk_mutant m5_empty_launcher)"; : > "${d}/${LAUNCHER}"
run_case "M5 empty launcher (needle absent)" BLIND "$d"

# M6 — a missing launcher is an environment error, again never PASS.
d="$(mk_mutant m6_missing_launcher)"; : > "${d}/README.md"
run_case "M6 launcher missing" BLIND "$d"

echo "----------------------------------------------------------------------"
if [ "$fails" -eq 0 ]; then
    echo "✅ CM-MULTITRACK-HEADLESS-SPAWN mutation test: PASS — 7/7 cases behaved as required (4 mutants caught, 2 controls, 1 needle case)"
    echo "VERDICT: PASS"; exit 0
fi
echo "❌ CM-MULTITRACK-HEADLESS-SPAWN mutation test: FAIL — see cases above"
echo "VERDICT: FAIL"; exit 1
