#!/usr/bin/env bash
# ============================================================================
# test_resolve1_mutations.sh — paired §1.1 mutation proof for runner patch resolve1
# ============================================================================
# Purpose      A test that cannot fail is decoration. Apply each single-edit MUTANT of
#              runner_patches/resolve1.py (table: test_resolve1_mutate.py) to a COPY of
#              the tooling and require that the NAMED test(s) in test_resolve1.sh turn RED
#              (exit 1 + each named RESULT line FAIL). The unmutated tooling (golden-false)
#              must stay GREEN (exit 0).
#                M1 memo bypass         => R1 + R4      M4 (WITHDRAWN — see test_resolve1_mutate.py)
#                M2 not frozen          => R1           M5 vue subset uncached   => R5
#                M3 no clearCaches reset=> R2 + R3      M6 in-loop .vue re-probe => R5
#                M7 plan() drops the conditional initialize() reset => R3i
#              GOLD runs R1,R2,R3,R3o,R3i,R4,R5: the two oracle-side cases (R3o = the order-aware
#              predicate, R3i = the insertion plan() actually emits) are part of the golden-false run so
#              an unmutated patch is proved GREEN on them too (§11.4.201(1) — a case that fails on
#              everything is as useless as one that passes on everything).
# Usage        bash test_resolve1_mutations.sh                 (golden-false + all mutants)
#              ONLY=M1,M5 bash test_resolve1_mutations.sh      (ONLY=GOLD for golden-false)
# Inputs       STOCK (default: globally installed codegraph-linux-x64), TMPDIR
# Outputs      one RESULT line per mutant (KILLED = named tests went RED) + SUMMARY;
#              exit 1 if any mutant SURVIVES or the golden-false run is not GREEN
# Side effects copies the tooling under $TMPDIR; never edits the real tree
# Dependencies bash, python3, test_resolve1.sh (+ helpers), test_resolve1_mutate.py
# Cross-refs   ../runner_patches/resolve1.py, test_resolve1.sh
#              The mutant table is listed once into a file whose exit status is CHECKED before the loop runs
#              (a failed lister used to leave zero mutants and report `SUMMARY cases=0 failed=0`, and the
#              discarded status made the full suite plan a standalone unit for a tool that needs arguments).
# ============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CG_DIR="$(cd "$HERE/.." && pwd)"
# shellcheck source=lib_test.sh
. "$HERE/lib_test.sh"
W="$(t_workdir resolve1_mut)"
echo "workdir $W"

make_copy() {
    # make_copy <dir> — copy exactly what test_resolve1.sh needs from the tooling dir
    # §11.4.287(C)(1): the variable naming the path to delete is expanded
    # `${_dir:?}` at the DELETE SITE, never bare — a positional parameter is
    # TAINTED, and an empty value would have made `rm -rf ""` a silent no-op
    # whose `cp -r` then wrote into the caller's cwd instead of the scratch copy.
    local _dir="${1:-}"
    rm -rf "${_dir:?make_copy requires a target dir}"; mkdir -p "$_dir"
    cp -r "$CG_DIR/runner_patches" "$CG_DIR/tests" "$_dir/"
    cp "$CG_DIR"/*.py "$_dir/" 2>/dev/null
}

run_tests() {
    # run_tests <copy> <label> <ONLY-csv> -> echoes the test exit code; log in $W/<label>.log
    ( cd "$1/tests" && TMPDIR="$W/tmp_$2" ONLY="$3" bash ./test_resolve1.sh > "$W/$2.log" 2>&1; echo "exit=$?" >> "$W/$2.log" )
    sed -n 's/^exit=//p' "$W/$2.log" | tail -1
}

if t_want GOLD; then
    make_copy "$W/copy_GOLD"
    rc="$(run_tests "$W/copy_GOLD" GOLD R1,R2,R3,R3o,R3i,R4,R5)"
    [ "$rc" = "0" ]
    t_check GOLD "unmutated tooling stays GREEN (golden-false)" $? "exit=$rc $(grep -E '^SUMMARY' "$W/GOLD.log")"
fi

# The mutant table is listed ONCE into a file whose exit status is CHECKED before the loop runs. It used to be a
# process substitution (`done < <(python3 ... --list)`), which discards the lister's status in two ways that both
# bite (§11.4.201(7)(b) — an instrument's silence read as data): a lister that FAILED left the loop with zero
# mutants and the run reported `SUMMARY cases=0 failed=0`, a PASS that proves nothing; and the discarded status
# made the full-suite runner treat this member as one whose verdict is thrown away, so it planned a STANDALONE
# unit for a tool that only runs with --list/--apply (bare run: usage, rc=2, a false FAIL). Consuming the status
# here closes both: the table is real or the run fails loudly, and no invocation is left unconsumed.
if ! python3 "$HERE/test_resolve1_mutate.py" --list > "$W/mutants.tsv" 2> "$W/mutants.err"; then
    t_bad LIST "the mutant table lists (its status is consumed, never discarded)" \
        "$(head -c 200 "$W/mutants.err")"
fi
if [ ! -s "$W/mutants.tsv" ]; then
    t_bad LIST "the mutant table is not empty (zero mutants would make this run vacuous)" "size=0"
fi
while IFS=$'\t' read -r mid red; do
    t_want "$mid" || continue
    copy="$W/copy_$mid"; make_copy "$copy"
    if ! python3 "$HERE/test_resolve1_mutate.py" --apply "$mid" "$copy/runner_patches/resolve1.py" 2> "$W/$mid.merr"; then
        t_bad "$mid" "mutant applies to exactly one place" "$(head -c 200 "$W/$mid.merr")"; continue
    fi
    rc="$(run_tests "$copy" "$mid" "$red")"
    missing=""
    for c in $(echo "$red" | tr ',' ' '); do
        grep -q "^RESULT $c FAIL" "$W/$mid.log" || missing="$missing $c"
    done
    [ "$rc" = "1" ] && [ -z "$missing" ]
    t_check "$mid" "mutant KILLED (named test(s) $red turn RED)" $? "exit=$rc not-red:[${missing# }]"
done < "$W/mutants.tsv"
t_finish
