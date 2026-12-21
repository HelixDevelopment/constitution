#!/bin/sh
# test_adoption_sweep_fresh.sh — the adoption side of the wiring sweep (FR-021) reads a FRESH result,
# never a tracked copy, and refuses a stale or forged one.
#
# ── Why this test exists ─────────────────────────────────────────────────────
# scripts/gates/wiring_sweep_result.tsv used to be TRACKED. A sweep result is the measurement of ONE tree
# state, so any tracked copy is stale after the next gate edit, and since the sweep stopped rewriting it
# (report-only default) nothing refreshed it. The file is now untracked and ignored; the adoption seam
# (cm_dependency_adoption_admitted.sh, via lib/wiring_sweep_precondition.sh `wiring_sweep_produce`) makes its
# own result into a scratch path and checks it against the sweep's own `--fingerprint`.
#
#   TA  the producer helper runs the REAL sweep into a scratch path: rc 0, prints the current fingerprint,
#       and the file's `tree-fingerprint` row equals it                               (RUNTIME, real sweep)
#   TB  GOLDEN-BAD  forged result: verdict ALLOW but a made-up fingerprint        -> adopt REFUSES
#   TC  GOLDEN-BAD  one character of the real fingerprint changed                  -> adopt REFUSES
#   TD  GOLDEN-BAD  ALLOW result with NO tree-fingerprint row, fingerprint demanded -> adopt REFUSES
#   TE  GOLDEN-BAD  ALLOW result with NO sweep-verdict row, fingerprint demanded    -> adopt REFUSES
#   TF  NEGATIVE CONTROL  ALLOW + the exact current fingerprint                    -> adopt ADMITS
#   TG  tracked copy ABSENT: the file is not tracked, is ignored, and the adoption gate still passes and
#       does not create it
#   TH  producer fails CLOSED: a sweep script that exits 1, one that exits 0 but writes nothing, and a
#       missing one all give a non-zero status and NO fingerprint
#
# TF is not optional: without it TB..TE are satisfiable by a seam that refuses everything (§11.4.201(1)).
# Evidence class: gate logic (§11.4.289(C)(2)); TA and TG run the real sweep and the real gate.
# Exit: 0 all pass | 1 a check failed | 2 cannot run.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
SELF_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
LIB="$SELF_DIR/lib/wiring_sweep_precondition.sh"
DR="$SELF_DIR/lib/dependency_register.sh"
SWEEP="$SELF_DIR/cm_unreferenced_gate_bound_or_retired.sh"
GATE="$SELF_DIR/cm_dependency_adoption_admitted.sh"
GAPS="$SELF_DIR/uncovered_capability_gaps.tsv"
TRACKED_COPY="$SELF_DIR/wiring_sweep_result.tsv"
for f in "$LIB" "$DR" "$SWEEP" "$GATE" "$GAPS"; do [ -r "$f" ] || { echo "REFUSE: missing $f"; exit 2; }; done
TMP=$(mktemp -d "${TMPDIR:-/tmp}/adopt_fresh.XXXXXX") || exit 2
trap 'rm -rf "${TMP:?}"' EXIT INT TERM HUP

pass=0; fail=0
ok()  { pass=$((pass+1)); printf 'PASS  %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL  %s — %s\n' "$1" "$2"; }

# shellcheck disable=SC1090
. "$LIB"

# ── TA: the producer runs the real sweep ─────────────────────────────────────
PRODUCED="$TMP/produced.tsv"
FP=$(wiring_sweep_produce "$SWEEP" "$PRODUCED" 2>"$TMP/ta.err"); rc=$?
rec_fp=$(awk -F'\t' '$1=="tree-fingerprint"{print $2; exit}' "$PRODUCED" 2>/dev/null)
if [ "$rc" -eq 0 ] && [ -n "$FP" ] && [ "$FP" = "$rec_fp" ]; then
    ok "TA producer ran the real sweep into a scratch path; fingerprint $FP equals the recorded row"
else
    bad "TA producer" "rc=$rc fp=[$FP] recorded=[$rec_fp] err=$(head -2 "$TMP/ta.err")"
    printf 'test_adoption_sweep_fresh.sh: pass=%s fail=%s\n' "$pass" "$fail"; exit 1
fi

REG="$TMP/reg.jsonl"
printf '%s\n' '{"name":"fx-ok","verdict":"VERIFIED","artifact_url":"https://example.invalid/ok","gap_mapping":"G1","capability_status":"SHIPPED","covered_by":""}' > "$REG"
adopt() { sh "$DR" adopt "$REG" fx-ok "$GAPS" "$1" "$2" 2>&1; }
mk() {  # <file> <verdict-row-or-empty> <fingerprint-row-or-empty>
    : > "$1"
    [ -z "$2" ] || printf 'sweep-verdict\t%s\t2026-01-01T00:00:00Z\tunbound=0\n' "$2" >> "$1"
    [ -z "$3" ] || printf 'tree-fingerprint\t%s\tgates=1\tseams=1\n' "$3" >> "$1"
    [ -s "$1" ] || printf '# only a comment\n' > "$1"
}

# ── TB forged ────────────────────────────────────────────────────────────────
mk "$TMP/forged.tsv" ALLOW deadbeef
out=$(adopt "$TMP/forged.tsv" "$FP"); rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'DIFFERENT tree state'; then ok "TB forged ALLOW with a made-up fingerprint is refused (stale/forged named)"
else bad "TB forged" "rc=$rc out=$out"; fi

# ── TC one character changed ─────────────────────────────────────────────────
last=${FP#"${FP%?}"}; if [ "$last" = a ]; then swap=b; else swap=a; fi
mk "$TMP/tamper.tsv" ALLOW "${FP%?}$swap"
out=$(adopt "$TMP/tamper.tsv" "$FP"); rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'DIFFERENT tree state'; then ok "TC a one-character change of the real fingerprint is refused"
else bad "TC tamper" "rc=$rc out=$out"; fi

# ── TD / TE missing rows ─────────────────────────────────────────────────────
mk "$TMP/nofp.tsv" ALLOW ''
out=$(adopt "$TMP/nofp.tsv" "$FP"); rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'tree-fingerprint'; then ok "TD an ALLOW result without a tree-fingerprint row is refused when a fingerprint is demanded"
else bad "TD no fingerprint row" "rc=$rc out=$out"; fi
mk "$TMP/nover.tsv" '' "$FP"
out=$(adopt "$TMP/nover.tsv" "$FP"); rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'sweep-verdict'; then ok "TE a result without a sweep-verdict row is refused when a fingerprint is demanded"
else bad "TE no verdict row" "rc=$rc out=$out"; fi

# ── TF negative control ──────────────────────────────────────────────────────
mk "$TMP/good.tsv" ALLOW "$FP"
out=$(adopt "$TMP/good.tsv" "$FP"); rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q '^ALLOW'; then ok "TF negative control: ALLOW + the exact current fingerprint IS admitted (the check is not refuse-everything)"
else bad "TF negative control" "rc=$rc out=$out"; fi

# ── TG tracked copy absent ───────────────────────────────────────────────────
if git -C "$SELF_DIR" ls-files --error-unmatch -- wiring_sweep_result.tsv >/dev/null 2>&1; then
    bad "TG tracked copy" "scripts/gates/wiring_sweep_result.tsv is still TRACKED"
elif [ -e "$TRACKED_COPY" ]; then
    # an ignored leftover from an old checkout is tolerated for the first check, but the gate must not need it
    ok "TG1 the result file is not tracked (an ignored leftover exists; the gate must not depend on it)"
else
    ok "TG1 the result file is not tracked and is absent from the tree"
fi
if git -C "$SELF_DIR" check-ignore -q -- wiring_sweep_result.tsv 2>/dev/null; then ok "TG2 the path is ignored by .gitignore"
else bad "TG2 ignore rule" "scripts/gates/wiring_sweep_result.tsv is not ignored"; fi
if [ -e "$TRACKED_COPY" ]; then hold="$TMP/hold.tsv"; mv "$TRACKED_COPY" "$hold"; else hold=''; fi
out=$(sh "$GATE" 2>&1); rc=$?
created=0; [ -e "$TRACKED_COPY" ] && created=1
[ -z "$hold" ] || mv "$hold" "$TRACKED_COPY"
if [ "$rc" -eq 0 ] && [ "$created" -eq 0 ] && printf '%s' "$out" | grep -q 'DAA-A7'; then
    ok "TG3 with no tracked copy the adoption gate passes, runs the fresh-sweep check, and writes no result into the tree"
else bad "TG3 gate without a tracked copy" "rc=$rc created=$created out=$(printf '%s' "$out" | tail -5)"; fi

# ── TH producer fails closed ─────────────────────────────────────────────────
printf '#!/bin/sh\nexit 1\n' > "$TMP/fake_exit1.sh"; chmod +x "$TMP/fake_exit1.sh"
printf '#!/bin/sh\nif [ "${1:-}" = "--fingerprint" ]; then echo abc; fi\nexit 0\n' > "$TMP/fake_nowrite.sh"; chmod +x "$TMP/fake_nowrite.sh"
for fake in "$TMP/fake_exit1.sh" "$TMP/fake_nowrite.sh" "$TMP/does_not_exist.sh"; do
    o=$(wiring_sweep_produce "$fake" "$TMP/th.tsv" 2>/dev/null); rc=$?
    if [ "$rc" -ne 0 ] && [ -z "$o" ]; then ok "TH producer fails closed for $(basename "$fake") (rc=$rc, no fingerprint printed)"
    else bad "TH $(basename "$fake")" "rc=$rc out=[$o]"; fi
done

printf '\ntest_adoption_sweep_fresh.sh: pass=%s fail=%s\n' "$pass" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
