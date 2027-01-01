#!/usr/bin/env bash
# cm_exported_doc_visually_validated_html_oracle_test.sh — runs the HTML-identity ORACLE against a gate, row by row.
#
# What it proves: for every row of cm_exported_doc_visually_validated_html_expect.tsv (hand-written expectations, one
# builder: scripts/gates/lib/html_identity_fixtures.py) the gate's verdict for that pair equals the row's `verdict`
# (PASS = the twin's own identity is the source H1, FAIL = it is not). The tests of the helper itself live in
# cm_exported_doc_visually_validated_html_helper_test.py.
#
# Usage:
#   bash scripts/gates/cm_exported_doc_visually_validated_html_oracle_test.sh            # strict: exit 1 on any mismatch
#   bash ... --gate PATH                  # measure another gate file (the RED run uses `git show d5087203:<gate>`)
#   bash ... --report                     # print every row, exit 0 (used to record a RED)
#   bash ... --only NAME                  # one row
# Output: one line per row `ROW <name> expect=<PASS|FAIL> got=<PASS|FAIL|BLIND> <OK|MISMATCH>`, then a summary with the
#   gate's sha256, the counts, and the lists of false PASS / false FAIL rows. Exit 0 all rows agree (or --report), 1 mismatch,
#   2 the instrument could not run (builder, TSV drift, gate unreadable).
# Side effects: one 0700 scratch directory, removed on exit. No network. Needs python3 (builder) and the gate's own tools.
# Dependencies: bash >= 4.4, python3, awk, sha256sum, mktemp.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_exported_doc_visually_validated.sh"
TSV="$HERE/cm_exported_doc_visually_validated_html_expect.tsv"
BUILDER="$HERE/lib/html_identity_fixtures.py"
mode=strict; only=""
while [ $# -gt 0 ]; do
    case "$1" in
        --gate) GATE="${2:?--gate needs a path}"; shift 2 ;;
        --report) mode=report; shift ;;
        --only) only="${2:?--only needs a row name}"; shift 2 ;;
        --help|-h) sed -n '2,19p' "$0"; exit 0 ;;
        *) echo "oracle-test: unknown argument '$1'" >&2; exit 2 ;;
    esac
done
[ -r "$GATE" ] && [ -r "$TSV" ] && [ -r "$BUILDER" ] || { echo "oracle-test: BLIND — gate, TSV or builder unreadable" >&2; exit 2; }
T="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_oracle.XXXXXX")" || exit 2
trap 'rm -rf -- "${T:?}"' EXIT
python3 -I "$BUILDER" --tsv >"$T/emitted.tsv" 2>"$T/builder.err" || { echo "oracle-test: BLIND — the builder failed: $(head -3 "$T/builder.err")" >&2; exit 2; }
if ! cmp -s "$T/emitted.tsv" "$TSV"; then
    echo "oracle-test: BLIND — the committed oracle TSV differs from the builder's table (drift): regenerate with  python3 -I scripts/gates/lib/html_identity_fixtures.py --tsv" >&2
    exit 2
fi
mkdir -p "$T/root" && python3 -I "$BUILDER" --write "$T/root" || exit 2
if [ -n "$only" ]; then
    for d in "$T/root"/*/; do [ "$(basename "$d")" = "$only" ] || rm -rf -- "${d:?}"; done
fi
gate_sha="$(sha256sum <"$GATE" | cut -d' ' -f1)"
# the gate is run ONCE over every fixture; each FAIL line names the offending twin, so each pair's verdict is read from it
# host-limit: test-fixture per-command wall-clock cap of 1800 s on this one fixture invocation so a hang fails the test, not the suite
timeout 1800 env -i PATH="$PATH" HOME="$T" LC_ALL=C TMPDIR="$T" \
    bash "$GATE" --root "$T/root" --no-pdf >"$T/gate.out" 2>&1; grc=$?
gate_verdict="$(tail -1 "$T/gate.out" | cut -c1-120)"
# UNMEASURED is not PASS (round-6 review F2, mutant R01: a gate that reported every matching twin as unmeasured still "agreed" with the table
# because a row with no FAIL line was read as PASS): when the gate says its HTML arm could not run, or could not read a twin, a row with no FAIL line
# is UNMEASURED, a mismatch(a gate older than the HTML arm, replayed with --gate for a RED, prints neither line and is measured as before)
unm=0
{ grep -Fq 'HTML arm CANNOT run' "$T/gate.out" || grep -Fq 'DISCLOSURE: the HTML arm could not read' "$T/gate.out"; } && unm=1
bad=0; n=0; fp=""; ff=""; blind=0; fu=""
while IFS=$'\t' read -r name _ _ verdict _ _ _; do
    [ -z "$only" ] || [ "$name" = "$only" ] || continue
    n=$((n + 1))
    case "$grc" in
        0|1) if grep -Fq -- "FAIL: $T/root/$name/doc.html " "$T/gate.out"; then got=FAIL; elif [ "$unm" -eq 1 ]; then got=UNMEASURED; else got=PASS; fi ;;
        *)   got=BLIND ;;
    esac
    if [ "$got" = "$verdict" ]; then st=OK; else st=MISMATCH; bad=$((bad + 1)); [ "$got" = PASS ] && fp="$fp $name"; [ "$got" = FAIL ] && ff="$ff $name"; [ "$got" = BLIND ] && blind=1; [ "$got" = UNMEASURED ] && fu="$fu $name"; fi
    [ "$mode" = report ] || [ "$st" = MISMATCH ] && printf 'ROW %s expect=%s got=%s %s\n' "$name" "$verdict" "$got" "$st"
done <"$TSV"
echo "oracle-test: gate=$GATE sha256=$gate_sha gate-rc=$grc gate-verdict=[$gate_verdict]"
echo "oracle-test: rows=$n mismatches=$bad"
echo "oracle-test: false-PASS rows:${fp:- none}"
echo "oracle-test: false-FAIL rows:${ff:- none}"
echo "oracle-test: unmeasured rows (the gate printed a DISCLOSURE or its HTML arm did not run):${fu:- none}"
[ "$blind" -eq 0 ] || echo "oracle-test: the gate answered rc $grc (not 0/1): its rows are BLIND"
if [ "$mode" = report ]; then exit 0; fi
[ "$bad" -eq 0 ] && { echo "oracle-test: PASS — every row agrees"; exit 0; }
echo "oracle-test: FAIL — $bad row(s) disagree"; exit 1
