#!/usr/bin/env bash
# test_owed_accounted_lib.sh — test of scripts/lib/owed_accounted.sh (review r2 of vehicle/gates-main, F6).
#
# owed_accounted <OWED-id> <deferrals-tsv> <canon-block-file> <root> decides whether a deferred gate of an
# anchor is accounted for: EITHER exactly one deferral row for the id that names a CM-* gate the canon block
# names, OR no row plus a retirement record "#   <CM-name> -> scripts/gates/<file>.sh (was <OWED-id>)" whose
# gate the block names, whose script and paired _mutation_test.sh exist, and whose script declares the name.
# Names are matched as WHOLE tokens: the copy-pasted predecessor used `grep -F` (a substring), so a block that
# names only CM-FOO-BAR accounted for a deferral row CM-FOO (cases S1, S2).
#
# Cases (fixture trees under one mktemp root, nothing else written):
#   A1  one row, block names the gate                        -> 0
#   A2  one row, block does not name the gate                -> 1
#   A3  two rows for the id                                  -> 1
#   A4  one row whose gate field is not a CM-* name          -> 1
#   S1  one row CM-FOO, block names only CM-FOO-BAR          -> 1   (substring is not a match)
#   R1  no row, valid retirement record                      -> 0
#   R2  no row, retirement record, paired test missing       -> 1
#   R3  no row, retirement record, script does not declare   -> 1
#   S2  no row, retirement CM-FOO, block names CM-FOO-BAR    -> 1   (substring is not a match)
#   S3  no row, retirement CM-FOO, script declares CM-FOO-BAR only -> 1
#   R4  no row, no retirement record                         -> 1
#   R5  retirement record for a DIFFERENT OWED id            -> 1
#   A5  two rows for the id PLUS a valid retirement record   -> 1   (two rows never fall through to the
#       retirement branch; review r3 N5, kills OA3 which deletes `[ "$n" = 0 ] || return 1`)
#   S4  one row CM-FOO, block names only XCM-FOO             -> 1   (no leading token boundary is not a match;
#   S5  one row CM-FOO, block names only PRE-CM-FOO          -> 1    review r3 N5, kills OA2 which drops the
#   S6  no row, retirement CM-FOO, script declares only XCM-FOO -> 1  leading boundary `(^|[^A-Z0-9-])`)
#   E1  id OWED-GATE-9.0, record (was OWED-GATE-9X0)         -> 1   (the id is a literal in the record
#       pattern, never a regex: an unescaped `.` matched any character; review r3 nit)
#   E2  id OWED-GATE-9.0, record (was OWED-GATE-9.0)         -> 0   (golden-FALSE of E1)
#   A6  one row for the id and one row for OWED-GATE-9001 (the id is a prefix of it), block names the gate
#       -> 0   (field 2 is compared exactly: the second row is not a duplicate; golden-FALSE)
#   A7  one row whose gate field CM-F.O is outside the name character set, block names CM-FXO -> 1
#   Review round 4 (the id-boundary class, §11.4.276(C)): every lookup of an OWED id is exact at BOTH ends.
#   Members: the row count (field 2, line `n=`), the row read (field 2, line `dg=`), the retirement record
#   (`(was <id>)`, both parentheses). Each member has a case where the id is a PREFIX of a longer id and a
#   case where it is a SUFFIX-extended or prefix-shortened form:
#   P1  no row, record (was OWED-GATE-9001), id OWED-GATE-900 -> 1   (kills OAR5: closing `\)` dropped)
#   P2  no row, record (was OWED-GATE-900),  id OWED-GATE-90  -> 1   (same member, other direction)
#   P3  no row, record (was XOWED-GATE-900), id OWED-GATE-900 -> 1   (no text between `(was ` and the id)
#   P4  no row, record (not was OWED-GATE-900), id OWED-GATE-900 -> 1 (the opening `(` is part of the record)
#   Q1  rows OWED-GATE-9001 (CM-OTHER) then OWED-GATE-900 (CM-FOO), block names only CM-OTHER -> 1
#       (kills OAR6: the row read matches `index($2, o)`, picking the earlier OWED-GATE-9001 row)
#   Q2  the same rows, block names only CM-FOO -> 0              (golden-FALSE of Q1; also kills OAR6)
#   Q3  one row OWED-GATE-9000 only, id OWED-GATE-900, block names its gate -> 1 (the count is exact)
# Usage: tests/gates/test_owed_accounted_lib.sh   (exit 0 all pass, 1 any fail, 2 setup error)
#   OWED_ACCOUNTED_LIB=<file> tests another implementation (used to show the RED of the predecessor).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lib="${OWED_ACCOUNTED_LIB:-${here}/../../scripts/lib/owed_accounted.sh}"
[ -r "$lib" ] || { echo "SETUP: lib not found: $lib" >&2; exit 2; }
# shellcheck source=/dev/null
. "$lib" || { echo "SETUP: cannot source $lib" >&2; exit 2; }
command -v owed_accounted >/dev/null 2>&1 || { echo "SETUP: owed_accounted not defined by $lib" >&2; exit 2; }

root="$(mktemp -d)" || exit 2
cleanup() { [ -n "${root:-}" ] && case "$root" in /tmp/*|/mnt/*|/var/tmp/*|"${HOME:?}"/.cache/*) rm -rf -- "${root:?}";; esac; }
trap cleanup EXIT

fails=0; total=0
# case_run <id> <expected-rc> <deferrals-text> <block-text> [<script-name> <script-text> <with-paired-test 0|1>]
#   Optional, set for one call only: CASE_OWED=<id> replaces the default OWED-GATE-900.
case_run() {
    local id="$1" want="$2" deftxt="$3" blktxt="$4" sname="${5:-}" stext="${6:-}" paired="${7:-1}"
    local d="${root:?}/${id}" rc
    total=$((total + 1))
    mkdir -p "$d/scripts/gates" || return 2
    printf '%b' "$deftxt" > "$d/scripts/gates/gate_ledger_deferrals.tsv"
    printf '%b' "$blktxt" > "$d/block.txt"
    if [ -n "$sname" ]; then
        printf '%b' "$stext" > "$d/scripts/gates/${sname}"
        [ "$paired" = 1 ] && printf '#!/usr/bin/env bash\n' > "$d/scripts/gates/${sname%.sh}_mutation_test.sh"
    fi
    owed_accounted "${CASE_OWED:-OWED-GATE-900}" "$d/scripts/gates/gate_ledger_deferrals.tsv" "$d/block.txt" "$d"
    rc=$?
    if [ "$rc" = "$want" ]; then echo "PASS $id (rc=$rc)"; else echo "FAIL $id — rc=$rc, expected $want"; fails=$((fails + 1)); fi
}

RET='# retired\n#   CM-FOO -> scripts/gates/cm_foo.sh (was OWED-GATE-900) — note\n'
case_run A1 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `CM-FOO` + paired mutation.\n'
case_run A2 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `CM-OTHER` + paired mutation.\n'
case_run A3 1 'CM-FOO\tOWED-GATE-900\tx\nCM-FOO\tOWED-GATE-900\ty\n' 'Gate `CM-FOO`.\n'
case_run A4 1 'FOO\tOWED-GATE-900\tx\n' 'Gate `FOO`.\n'
case_run S1 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `CM-FOO-BAR` only.\n'
case_run R1 0 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run R2 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 0
case_run R3 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-OTHER"\n' 1
case_run S2 1 "$RET" 'Gate `CM-FOO-BAR` only.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run S3 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO-BAR"\n' 1
case_run R4 1 '# nothing here\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run R5 1 '#   CM-FOO -> scripts/gates/cm_foo.sh (was OWED-GATE-901)\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
# Review round 3 (N5 and a nit): A5 kills OA3, S4-S6 kill OA2, E1 pins the escaped id.
case_run A5 1 "CM-FOO\tOWED-GATE-900\tx\nCM-FOO\tOWED-GATE-900\ty\n${RET}" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run S4 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `XCM-FOO` only.\n'
case_run S5 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `PRE-CM-FOO` only.\n'
case_run S6 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="XCM-FOO"\n' 1
CASE_OWED=OWED-GATE-9.0 case_run E1 1 '#   CM-FOO -> scripts/gates/cm_foo.sh (was OWED-GATE-9X0) — note\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
CASE_OWED=OWED-GATE-9.0 case_run E2 0 '#   CM-FOO -> scripts/gates/cm_foo.sh (was OWED-GATE-9.0) — note\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
# Own mutants of round 3: A6 kills `$2 == o` -> `index($2, o)`, A7 kills dropping the character-set check.
case_run A6 0 'CM-FOO\tOWED-GATE-900\tx\nCM-BAR\tOWED-GATE-9001\ty\n' 'Gate `CM-FOO`.\n'
case_run A7 1 'CM-F.O\tOWED-GATE-900\tx\n' 'Gate `CM-FXO`.\n'
# Review round 4: the id-boundary class (P1-P3 record, Q1-Q3 rows).
case_run P1 1 '#   CM-FOO -> scripts/gates/cm_foo.sh (was OWED-GATE-9001) — note\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
CASE_OWED=OWED-GATE-90 case_run P2 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run P3 1 '#   CM-FOO -> scripts/gates/cm_foo.sh (was XOWED-GATE-900) — note\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run P4 1 '#   CM-FOO -> scripts/gates/cm_foo.sh (not was OWED-GATE-900) — note\n' 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO"\n' 1
case_run Q1 1 'CM-OTHER\tOWED-GATE-9001\tx\nCM-FOO\tOWED-GATE-900\ty\n' 'Gate `CM-OTHER`.\n'
case_run Q2 0 'CM-OTHER\tOWED-GATE-9001\tx\nCM-FOO\tOWED-GATE-900\ty\n' 'Gate `CM-FOO`.\n'
case_run Q3 1 'CM-FOO\tOWED-GATE-9000\tx\n' 'Gate `CM-FOO`.\n'

# Review round 5 (F2, the name-boundary class): owed_token_in, the gate-site grep and the extraction regex take ONE
# boundary from scripts/lib/gate_name_boundary.sh: no [A-Za-z0-9_-] on either side. B1-B4 are the reviewer's shapes
# (`xCM-FOO`, `_CM-FOO`, `CM-FOOx`, `CM-FOO_v2` returned rc 0 before); B5 is the golden-FALSE; B6 a lowercase
# prefix with a dash; B7 the retirement script side; B8 the block with the name at a line end and in punctuation.
case_run B1 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `xCM-FOO` only.\n'
case_run B2 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `_CM-FOO` only.\n'
case_run B3 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `CM-FOOx` only.\n'
case_run B4 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `CM-FOO_v2` only.\n'
# OL1 (review gm_s1 G4, kills OA1: owed_token_in without LC_ALL=C): a non-ASCII letter next to the name is a boundary by bytes under every locale.
LC_ALL=en_US.UTF-8 case_run OL1 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate éCM-FOO and CM-FOOé here.\n'
LC_ALL=C case_run OL1c 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate éCM-FOO and CM-FOOé here.\n'
case_run B5 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate (CM-FOO), and CM-FOO.\n'
case_run B6 1 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate `a-CM-FOO` only.\n'
case_run B7 1 "$RET" 'Gate `CM-FOO`.\n' cm_foo.sh 'GATE="CM-FOO_v2"\n' 1
case_run B8 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Gate named at the end CM-FOO'
case_run B9 0 'CM-FOO\tOWED-GATE-900\tx\n' 'Row WV-001\\tCM-FOO\\tx.\n'   # a printf escape before the name is a boundary
# The ONE definition: the inline fallback of gate_ledger.sh must equal gate_name_boundary.sh (drift pin).
total=$((total + 1))
_gl="${here}/../../scripts/gates/gate_ledger.sh"; _gb="${here}/../../scripts/lib/gate_name_boundary.sh"
if [ -r "$_gl" ] && [ -r "$_gb" ] \
   && [ "$(grep -F -c -- "$(grep -m1 "^GATE_NAME_BOUND_CLASS=" "$_gb")" "$_gl")" = 1 ] \
   && [ "$(grep -F -c -- "$(grep -m1 "^GATE_NAME_ESCAPE_PRE=" "$_gb")" "$_gl")" = 1 ] \
   && [ "$(grep -F -c -- "$(grep -m1 "printf '(^|" "$_gb" | sed 's/^ *//')" "$_gl")" = 1 ]; then
    echo "PASS D1 (gate_ledger.sh inline fallback equals gate_name_boundary.sh)"
else echo "FAIL D1 — the inline fallback of gate_ledger.sh differs from scripts/lib/gate_name_boundary.sh"; fails=$((fails + 1)); fi

if [ "$fails" -eq 0 ]; then echo "RESULT: PASS (${total}/${total})"; exit 0; fi
echo "RESULT: FAIL ($fails of ${total})"; exit 1
