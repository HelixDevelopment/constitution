#!/usr/bin/env bash
# scripts/custody/guards/con514_render_verdict_vocab_live.sh
#
# Purpose : LIVE regression guard for CON-514 — render_release_entry.py accepted
#           only four retest verdict words (PASS-FULL, PARTIAL-TOPOLOGY, FAIL,
#           NOT RUN) while the full-suite runner ends a run with eleven, so a
#           true result could only be written as a word the entry never used.
#           The defect is a property of a REAL interpreter's decision against
#           the REAL runner's table, so this guard OBSERVES both live: it reads
#           the deployed runner's RETEST_RESULTS with a python3 process (the
#           same `ast` table the fix reads, never an import and never a copy),
#           then feeds EVERY word of that table to the DEPLOYED renderer through
#           its real CLI and reads the process's own exit status and output.
#           No part of the verdict is inferred from either file's source text.
#
# Usage   : con514_render_verdict_vocab_live.sh [--artifact <path>]
#           --artifact   the render_release_entry.py under test. Default: the
#                        repository's own scripts/release/render_release_entry.py.
#                        The CON-514 custody pair points this at the file the
#                        live deployment target has installed, so the guard runs
#                        the DEPLOYED bytes, not the working tree.
#
# Inputs  : the artifact file; the runner beside it (the artifact resolves its
#           own table at `../full_suite/run_full_suite.py`, so the guard resolves
#           the SAME path and refuses when it is absent); python3; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact or the runner is absent, the
#           runner's table is unreadable, python3 is missing, or the sanctioned
#           delete helper cannot load) — a refusal, never a PASS.
# Side-effects: one mktemp station holding the fixture, removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete). Neither the
#           artifact nor the runner is modified.
# Deps    : bash, python3 (3.9+), mktemp, sha256sum, grep.
# Cross-refs: CON-514 (rehearsal B-M1 of the v73.4 dry run; the fix landed in
#           87d61ba4, so `87d61ba4^` is the artifact the guard never passed);
#           RETEST_RESULTS in scripts/full_suite/run_full_suite.py (the one
#           source of the words); the item's own regression test
#           tests/release/test_render_release_entry.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); docs/scripts/con514_render_verdict_vocab_live.md
#           (the §11.4.18 guide); §11.4.115(F) (machine-written verdicts),
#           §11.4.50 (determinism), §11.4.289(D) (live target identity),
#           §11.4.292 (reproduce live first), §11.4.273 (control-needled
#           instruments), §11.4.201(1) (the accept and refuse needles).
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
        -h|--help)    sed -n '2,52p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

# The renderer resolves its verdict table relative to ITSELF, so the guard
# resolves the SAME path: a deployment that carries the script without its table
# is exactly the "nothing is guessed" refusal the artifact itself makes.
RUNNER_DIR="$(cd "$(dirname "$ARTIFACT")/../full_suite" 2>/dev/null && pwd)" || RUNNER_DIR=""
RUNNER="${RUNNER_DIR}/run_full_suite.py"
[ -n "$RUNNER_DIR" ] && [ -f "$RUNNER" ] && [ -r "$RUNNER" ] || {
    echo "VERDICT: FAIL the runner beside the artifact is absent or unreadable: ${RUNNER:-<no full_suite directory beside $(dirname "$ARTIFACT")>}"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con514-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT

TPL="${STATION}/template.md"
FACTS="${STATION}/facts.env"
MANUAL="${STATION}/manual.txt"
printf 'retest: {{MANUAL:retest_statement}}\n' >"$TPL"
: >"$FACTS"

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"
printf 'RUNNER_SHA256: %s\n' "$(sha256sum "$RUNNER" 2>/dev/null | cut -d' ' -f1)"

# ── R: read the runner's OWN table with a real interpreter ──────────────────
# `word<TAB>class` per row, exactly as RETEST_RESULTS declares them. The guard
# does not carry a word list of its own: a guard with a copied list would keep
# passing after the runner gained a twelfth word, which is the same drift this
# item is about (§11.4.251: one source, never a copy).
TABLE="$(python3 -I - "$RUNNER" <<'PY' 2>&1
import ast, sys
path = sys.argv[1]
try:
    tree = ast.parse(open(path, encoding="utf-8").read())
except (OSError, SyntaxError) as exc:
    sys.exit("cannot read the runner's table: %s" % exc)
node = [n for n in tree.body if isinstance(n, ast.Assign)
        and any(getattr(t, "id", "") == "RETEST_RESULTS" for t in n.targets)]
if len(node) != 1:
    sys.exit("RETEST_RESULTS is missing or duplicated in the runner")
try:
    table = ast.literal_eval(node[0].value)
except (ValueError, TypeError) as exc:
    sys.exit("RETEST_RESULTS is not a literal table: %s" % exc)
rows = []
for row in table:
    if not (isinstance(row, tuple) and len(row) == 3):
        sys.exit("RETEST_RESULTS holds a row that is not (word, rc, class)")
    word, rc, cls = row
    if not isinstance(word, str) or not isinstance(rc, int) or not isinstance(cls, str):
        sys.exit("RETEST_RESULTS holds a row with a mistyped field")
    rows.append((word, cls))
if not rows:
    sys.exit("RETEST_RESULTS is empty")
for word, cls in rows:
    print("%s\t%s" % (word, cls))
PY
)" || { echo "VERDICT: FAIL ${TABLE}"; exit 2; }

# ── N0: control needles on the table itself (§11.4.201(7)(b), §11.4.273) ────
# A known-present word must be found and a fabricated one must not be: without
# both, a later "every word refused" could be a blind instrument rather than a
# defective renderer.
case "$TABLE" in
    *$'PASS-FULL\t'*) ok "N0: control needle -- the runner's table was read and holds the known-present word PASS-FULL" ;;
    *) bad "N0: the runner's table does not hold the known-present word PASS-FULL -- the instrument is blind" ;;
esac
case "$TABLE" in
    *NO-SUCH-VERDICT-WORD*) bad "N0b: the negative control was found in the runner's table -- the read is not discriminating" ;;
    *) ok "N0b: negative control -- a fabricated word is not in the runner's table" ;;
esac

# run WORD: put `WORD base=B tier=T log=L` in the MANUAL block, run the DEPLOYED
# renderer as a real process; RC is its exit status, OUT everything it printed.
run() {
    printf '@@retest_statement\n%s base=B tier=T log=L\n' "$1" >"$MANUAL"
    OUT="$(python3 -I "$ARTIFACT" "$TPL" "$FACTS" "$MANUAL" 2>&1)"
    RC=$?
}

# ── N1: the accept-direction needle ─────────────────────────────────────────
run "PASS-FULL"
if [ "$RC" -eq 0 ]; then
    ok "N1: control needle -- the deployed renderer accepts PASS-FULL (the word it always accepted)"
else
    bad "N1: the deployed renderer refuses PASS-FULL (rc ${RC}: ${OUT//$'\n'/ })" \
        "the accept direction is blind, so the later verdicts would mean nothing"
fi

# ── N2: EVERY word the runner declares must be writable in a release entry ──
# The union of both classes is the defect: a word the runner really ends a run
# with, that the renderer refuses, forces a true result to be written as a wrong
# word (the CON-514 symptom).
accepted=0; total_words=0; refused_words=0; refused=""
while IFS=$'\t' read -r word cls; do
    [ -n "$word" ] || continue
    total_words=$((total_words + 1))
    run "$word"
    if [ "$RC" -eq 0 ]; then
        accepted=$((accepted + 1))
    else
        refused_words=$((refused_words + 1))
        refused="${refused}${refused:+, }${word}"
    fi
done <<<"$TABLE"
if [ -z "$refused" ]; then
    ok "N2: the deployed renderer writes every one of the ${accepted} verdict words the runner declares"
else
    bad "N2: the deployed renderer refuses ${refused_words} of the runner's ${total_words} verdict words (${refused}) -- a true result can only be written as a wrong word (the CON-514 defect)" \
        "${accepted} accepted"
fi

# ── N3: a gap word must render as a gap, never as a bare retest claim ───────
gap_rows=0; gap_bad=""
while IFS=$'\t' read -r word cls; do
    [ -n "$word" ] || continue
    case "$cls" in gap|gap-not-run) ;; *) continue ;; esac
    gap_rows=$((gap_rows + 1))
    run "$word"
    case "$OUT" in
        *"[gap:"*) ;;
        *) gap_bad="${gap_bad}${gap_bad:+, }${word}" ;;
    esac
done <<<"$TABLE"
if [ "$gap_rows" -eq 0 ]; then
    bad "N3: the runner declares no gap-class verdict word -- the observation has no subject here, refusing rather than passing" \
        "a guard that cannot see its own subject is blind (§11.4.201(6))"
elif [ -z "$gap_bad" ]; then
    ok "N3: every one of the ${gap_rows} gap-class words renders with an explicit gap note"
else
    bad "N3: a gap word renders with no gap note (${gap_bad}) -- a gap would read as a section 11.4.40 retest" "$OUT"
fi

# ── N4: the longest word wins -- PASS-FULL-WITH-KNOWN is never PASS-FULL ────
run "PASS-FULL-WITH-KNOWN"
case "$OUT" in
    "retest: PASS-FULL-WITH-KNOWN "*) ok "N4: the renderer matches the longest verdict word first (PASS-FULL-WITH-KNOWN is not truncated to PASS-FULL)" ;;
    *) bad "N4: a PASS-FULL-WITH-KNOWN statement did not render as that word (rc ${RC}: ${OUT//$'\n'/ })" ;;
esac

# ── N5: the refuse direction stays live -- a word nobody declared is refused ─
run "NO-SUCH-VERDICT-WORD"
if [ "$RC" -ne 0 ]; then
    ok "N5: negative control -- the deployed renderer refuses a verdict word no runner declares (rc ${RC})"
else
    bad "N5: the deployed renderer accepts a fabricated verdict word and exits 0 -- its vocabulary check is gone" "${OUT//$'\n'/ }"
fi

# ── N6: determinism — the same live observation twice must agree ────────────
run "MANIFEST-MISMATCH"; out_a="$OUT"; rc_a=$RC
run "MANIFEST-MISMATCH"; rc_b=$RC
if [ "$rc_a" -eq "$rc_b" ] && [ "$out_a" = "$OUT" ]; then
    ok "N6: the live observation is repeatable (rc ${rc_b} and identical output both times)"
else
    bad "N6: the live observation is not repeatable (rc ${rc_a} then ${rc_b})"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed renderer observed against the runner's own ${accepted}-word table)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
