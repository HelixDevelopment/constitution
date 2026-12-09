#!/usr/bin/env bash
# ============================================================================
# test_memlimit_mutations.sh — paired §1.1 mutation proof for the COMPUTED memory limits of codegraph_safe.sh
# ============================================================================
# Purpose      A test that cannot fail is decoration. Apply each single-edit MUTANT (table: test_memlimit_mutate.py:
#              A1-A7 = the round-1 reviewer's mutants re-expressed for the computed design, M01-M21, A9 = author mutants,
#              NC = identity NEGATIVE CONTROL that must stay green) to a COPY of the tooling and require that the NAMED
#              unit case(s) of test_unit_safe.sh (U71-U87, U89-U90) turn RED (exit 1 + each named RESULT line FAIL). The unmutated
#              copy (golden-false) must run U71-U87, U89-U90 fully GREEN; it runs from a relocated copy, which is the reviewer's A8.
# Usage        bash test_memlimit_mutations.sh                 (golden-false + all mutants)
#              ONLY=A1,M05 bash test_memlimit_mutations.sh     (ONLY=GOLD for golden-false)
# Inputs       TMPDIR (work area), the tooling dir above tests/
# Outputs      one RESULT line per mutant (KILLED = named cases went RED) + SUMMARY;
#              exit 1 if any mutant SURVIVES or the golden-false run is not GREEN
# Side effects copies the tooling under $TMPDIR; never edits the real tree
# Dependencies bash, python3, node (stub runner), test_unit_safe.sh, test_memlimit_mutate.py
# Cross-refs   ../codegraph_safe.sh, ../mem_policy.conf, ../heap_probe.cjs, lib_test.sh, test_memlimit_mutations.sh
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="$(cd "$HERE/.." && pwd)"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
W="$(t_workdir memlimit_mut)"
echo "workdir $W"
ALL_CASES="U71,U72,U73,U74,U75,U76,U77,U78,U79,U80,U81,U82,U83,U84,U85,U86,U87,U89,U90"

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
    t_check GOLD "unmutated tooling, relocated copy (A8): U71-U87, U89-U90 all GREEN (golden-false)" $? "exit=$rc $(grep -E '^SUMMARY' "$W/GOLD.log")"
fi

# The mutant table is listed ONCE into a file whose exit status is CHECKED before the loop runs. It used to be a
# process substitution (`done < <(python3 ... --list)`), which discards the lister's status in two ways that both
# bite (§11.4.201(7)(b) — an instrument's silence read as data): a lister that FAILED left the loop with zero
# mutants and the run reported `SUMMARY cases=0 failed=0`, a PASS that proves nothing; and the discarded status
# made the full-suite runner treat this member as one whose verdict is thrown away, so it planned a STANDALONE
# unit for a tool that only runs with --list/--apply (bare run: usage, rc=2, a false FAIL). Consuming the status
# here closes both: the table is real or the run fails loudly, and no invocation is left unconsumed.
if ! python3 "$HERE/test_memlimit_mutate.py" --list > "$W/mutants.tsv" 2> "$W/mutants.err"; then
    t_bad LIST "the mutant table lists (its status is consumed, never discarded)" \
        "$(head -c 200 "$W/mutants.err")"
fi
if [ ! -s "$W/mutants.tsv" ]; then
    t_bad LIST "the mutant table is not empty (zero mutants would make this run vacuous)" "size=0"
fi
while IFS=$'\t' read -r mid red what; do
    t_want "$mid" || continue
    copy="$W/copy_$mid"; make_copy "$copy"
    if ! python3 "$HERE/test_memlimit_mutate.py" --apply "$mid" "$copy" 2> "$W/$mid.merr"; then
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
    [ "$rc" = "1" ] && [ -z "$missing" ]
    t_check "$mid" "mutant KILLED ($what): named case(s) $red turn RED" $? "exit=$rc not-red:[${missing# }]"
done < "$W/mutants.tsv"
t_finish
