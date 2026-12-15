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
    owed_accounted OWED-GATE-900 "$d/scripts/gates/gate_ledger_deferrals.tsv" "$d/block.txt" "$d"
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

if [ "$fails" -eq 0 ]; then echo "RESULT: PASS (${total}/${total})"; exit 0; fi
echo "RESULT: FAIL ($fails of ${total})"; exit 1
