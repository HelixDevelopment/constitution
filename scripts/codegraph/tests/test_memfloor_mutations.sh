#!/usr/bin/env bash
# ============================================================================
# test_memfloor_mutations.sh — paired §1.1 mutation proof for the consumer-data MemAvailable floor knob
# ============================================================================
# Purpose      A test that cannot fail is decoration. Apply each single-edit MUTANT of
#              codegraph_safe.sh (table: test_memfloor_mutate.py: MF1-MF8 author, R01-R15 independent reviewer,
#              R16-R24 round-2, R26-R29 round-2 re-review, R30-R35 round-2.1 (S-1/T-1..T-3), H01-H24 dynamic limits
#              (H16-H21 = review r3 CM2/CM4/CM5/R3-A/R3-G + r4; H22-H24 = review r4 RV-P2/RV-P4 + the pids.max 0 nit; H25-H32 = review r7 N8/N9), R25 = identity NEGATIVE CONTROL that must stay green)
#              to a COPY of the tooling and require that the NAMED unit case(s) of
#              test_unit_safe.sh (U47-U89) turn RED (exit 1 + each named RESULT line FAIL). The
#              unmutated copy (golden-false) must run every case of ALL_CASES fully GREEN.
# Usage        bash test_memfloor_mutations.sh                 (golden-false + all mutants)
#              ONLY=MF1,R07 bash test_memfloor_mutations.sh    (ONLY=GOLD for golden-false)
# Inputs       TMPDIR (work area), the tooling dir above tests/
# Outputs      one RESULT line per mutant (KILLED = named cases went RED) + SUMMARY;
#              exit 1 if any mutant SURVIVES or the golden-false run is not GREEN
# Side effects copies the tooling under $TMPDIR; never edits the real tree
# Dependencies bash, python3, node (stub runner), test_unit_safe.sh, test_memfloor_mutate.py
# Cross-refs   ../codegraph_safe.sh, ../codegraph_safe_helper.py, lib_test.sh
#              The mutant table is listed once into a file whose exit status is CHECKED before the loop runs
#              (a failed lister used to leave zero mutants and report `SUMMARY cases=0 failed=0`, and the
#              discarded status made the full suite plan a standalone unit for a tool that needs arguments).
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="$(cd "$HERE/.." && pwd)"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
W="$(t_workdir memfloor_mut)"
echo "workdir $W"
ALL_CASES="U47,U48,U49,U50,U51,U52,U53,U54,U55,U56,U57,U58,U59,U60,U61,U62,U63,U66,U67,U68,U69,U70,U71,U72,U73,U74,U75,U76,U77,U78,U79,U80,U81,U83,U84,U85,U86,U87,U88,U89"

make_copy() {
    # make_copy <dir> — the whole tooling dir (small), minus caches
    # §11.4.287(C)(1): the variable naming the path to delete is expanded
    # `${_dir:?}` at the DELETE SITE, never bare — a positional parameter is
    # TAINTED, and an empty value would have made `rm -rf ""` a silent no-op
    # whose `cp -r` then wrote into the caller's cwd instead of the scratch copy.
    local _dir="${1:-}"
    rm -rf "${_dir:?make_copy requires a target dir}"; mkdir -p "$_dir"
    cp -r "$CG_DIR"/. "$_dir/"
    mkdir -p "$(dirname "$_dir")/lib"; cp "$CG_DIR/../lib/host_capacity.sh" "$(dirname "$_dir")/lib/"   # codegraph_safe.sh sources ../lib/host_capacity.sh
    rm -rf "$_dir/__pycache__" "$_dir/tests/__pycache__"
}

run_cases() {
    # run_cases <copy> <label> <ONLY-csv> -> echoes the exit code; full log in $W/<label>.log
    ( cd "$1/tests" && TMPDIR="$W/tmp_$2" ONLY="$3" bash ./test_unit_safe.sh > "$W/$2.log" 2>&1; echo "exit=$?" >> "$W/$2.log" )
    sed -n 's/^exit=//p' "$W/$2.log" | tail -1
}

if t_want GOLD; then
    make_copy "$W/copy_GOLD"
    rc="$(run_cases "$W/copy_GOLD" GOLD "$ALL_CASES")"
    [ "$rc" = "0" ]
    t_check GOLD "unmutated tooling: ALL_CASES (U47-U89) all GREEN (golden-false)" $? "exit=$rc $(grep -E '^SUMMARY' "$W/GOLD.log")"
fi

# The mutant table is listed ONCE into a file whose exit status is CHECKED before the loop runs. It used to be a
# process substitution (`done < <(python3 ... --list)`), which discards the lister's status in two ways that both
# bite (§11.4.201(7)(b) — an instrument's silence read as data): a lister that FAILED left the loop with zero
# mutants and the run reported `SUMMARY cases=0 failed=0`, a PASS that proves nothing; and the discarded status
# made the full-suite runner treat this member as one whose verdict is thrown away, so it planned a STANDALONE
# unit for a tool that only runs with --list/--apply (bare run: usage, rc=2, a false FAIL). Consuming the status
# here closes both: the table is real or the run fails loudly, and no invocation is left unconsumed.
if ! python3 "$HERE/test_memfloor_mutate.py" --list > "$W/mutants.tsv" 2> "$W/mutants.err"; then
    t_bad LIST "the mutant table lists (its status is consumed, never discarded)" \
        "$(head -c 200 "$W/mutants.err")"
fi
if [ ! -s "$W/mutants.tsv" ]; then
    t_bad LIST "the mutant table is not empty (zero mutants would make this run vacuous)" "size=0"
fi
while IFS=$'\t' read -r mid red what; do
    t_want "$mid" || continue
    copy="$W/copy_$mid"; make_copy "$copy"
    if ! python3 "$HERE/test_memfloor_mutate.py" --apply "$mid" "$copy" 2> "$W/$mid.merr"; then
        t_bad "$mid" "mutant applies to exactly one place" "$(head -c 200 "$W/$mid.merr")"; continue
    fi
    if [ "$red" = NONE ]; then   # negative control: an identity edit must leave every case GREEN
        rc="$(run_cases "$copy" "$mid" "$ALL_CASES")"
        [ "$rc" = "0" ]
        t_check "$mid" "negative control ($what): all cases stay GREEN" $? "exit=$rc $(grep -E '^SUMMARY' "$W/$mid.log")"; continue
    fi
    rc="$(run_cases "$copy" "$mid" "$red")"
    missing=""
    for c in $(echo "$red" | tr ',' ' '); do
        grep -q "^RESULT $c FAIL" "$W/$mid.log" || missing="$missing $c"
    done
    if [ "$rc" = "1" ] && [ -z "$missing" ]; then mv_state=KILLED; else mv_state=SURVIVED; fi   # review dynlim_r3 F6: the label follows the result
    t_check "$mid" "mutant $mv_state ($what): named case(s) $red turn RED" $([ "$mv_state" = KILLED ]; echo $?) "exit=$rc not-red:[${missing# }]"
done < "$W/mutants.tsv"
t_finish
