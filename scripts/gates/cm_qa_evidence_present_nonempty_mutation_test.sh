#!/usr/bin/env bash
# cm_qa_evidence_present_nonempty_mutation_test.sh — paired §1.1 mutation test
# for CM-QA-EVIDENCE-PRESENT-NONEMPTY (v74 / P4).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §1.1: every gate lands with a mutation that mutates the asserted condition and
# proves the gate now FAILs. Each case builds a FIXTURE docs/qa tree in a mktemp
# sandbox, runs the real gate against it with --dir, and asserts the exit code.
# Nothing here touches the repository's own evidence tree.
#
# ── Cases ───────────────────────────────────────────────────────────────────
#   Q1  golden-good: two run dirs, non-zero evidence            → 0 PASS
#   Q2  a run directory with NO file                            → 1 (hollow claim)
#   Q3  a run directory whose every file is zero bytes          → 1 (hollow claim)
#   Q4  a ZERO-BYTE COMPANION beside non-zero siblings          → 0 golden-FALSE
#       (an empty findings/diff/exclusion file records a meaningful zero; a gate
#       that failed this would be the §11.4.201(1) false-positive refusal —
#       measured on the live tree, the naive rule produced 38 such false hits)
#   Q5  a run-id containing whitespace                          → 1
#   Q6  a tree holding only root-level files, no run directory   → 2 (BLIND)
#   Q7  an absent tree, absence NOT declared                    → 1
#   Q8  an absent tree, absence DECLARED via --allow-absent      → 3 (SKIP, never PASS)
#   Q9  an unreadable/absent tree with a fabricated path         → 1
#   Q10 --selftest on a populated fixture                        → 0
#
# Usage   : cm_qa_evidence_present_nonempty_mutation_test.sh
# Outputs : one MUTANT line per case, then a SUMMARY line.
# Exit    : 0 every case matched; 1 otherwise.
# Deps    : bash, mktemp, printf. Read-only w.r.t. the repository.
# Xref    : §1.1 · §11.4.201(1)(6) · §11.4.83 · §11.4.3
#           scripts/gates/cm_qa_evidence_present_nonempty.sh
#           docs/scripts/cm_qa_evidence_present_nonempty_mutation_test.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
GATE="$ROOT/scripts/gates/cm_qa_evidence_present_nonempty.sh"
[ -x "$GATE" ] || { echo "MUTANT Q1 FAIL gate not executable: $GATE" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT

fails=0
case_no=0
expect() {
    case_no=$((case_no + 1))
    if [ "$2" -eq "$3" ]; then
        echo "MUTANT $1 MATCHED (want=$2 got=$3) $4"
    else
        echo "MUTANT $1 MISMATCHED (want=$2 got=$3) $4"
        fails=$((fails + 1))
    fi
}
run_gate() {  # run_gate <dir> [extra...] → exit code
    local d="$1"; shift
    bash "$GATE" --dir "$d" "$@" >"$TMP/out" 2>"$TMP/err"
    echo $?
}

# ── Q1 golden-good ─────────────────────────────────────────────────────────
G="$TMP/good"; mkdir -p "$G/run-a" "$G/run-b"
printf 'transcript\n' > "$G/run-a/transcript.txt"
printf 'shot-bytes\n'  > "$G/run-b/shot.png"
printf '# index\n'     > "$G/README.md"
expect Q1 0 "$(run_gate "$G")" "two populated run dirs"

# ── Q2 empty run dir ───────────────────────────────────────────────────────
H="$TMP/hollow"; cp -a "$G" "$H"; mkdir -p "$H/run-empty"
expect Q2 1 "$(run_gate "$H")" "run directory with no file"

# ── Q3 all-zero run dir ────────────────────────────────────────────────────
Z="$TMP/allzero"; cp -a "$G" "$Z"; mkdir -p "$Z/run-zero"; : > "$Z/run-zero/a.txt"; : > "$Z/run-zero/b.jsonl"
expect Q3 1 "$(run_gate "$Z")" "every file in the run dir is zero bytes"

# ── Q4 zero-byte companion is NOT a violation (golden-FALSE) ───────────────
C="$TMP/companion"; cp -a "$G" "$C"; : > "$C/run-a/findings.txt"
expect Q4 0 "$(run_gate "$C")" "zero-byte companion beside non-zero evidence is legitimate"

# ── Q5 whitespace run-id ───────────────────────────────────────────────────
W="$TMP/space"; cp -a "$G" "$W"; mkdir -p "$W/run with spaces"; printf 'x\n' > "$W/run with spaces/e.txt"
expect Q5 1 "$(run_gate "$W")" "run-id with whitespace is not greppable"

# ── Q6 no run directory at all ─────────────────────────────────────────────
N="$TMP/norun"; mkdir -p "$N"; printf '# index\n' > "$N/README.md"
expect Q6 2 "$(run_gate "$N")" "root files only, zero run directories is BLIND"

# ── Q7/Q8 absent tree ──────────────────────────────────────────────────────
A="$TMP/does-not-exist"
expect Q7 1 "$(run_gate "$A")" "absent tree with no declared absence"
expect Q8 3 "$(run_gate "$A" --allow-absent)" "absent tree with declared absence is SKIP, never PASS"
expect Q9 1 "$(run_gate "$TMP/also-missing")" "a second absent path behaves identically (no accidental clean)"

# ── Q10 selftest ───────────────────────────────────────────────────────────
bash "$GATE" --dir "$G" --selftest >"$TMP/st" 2>&1; got=$?
expect Q10 0 "$got" "--selftest certifies the enumerator on a populated tree"

echo "SUMMARY: cases=$case_no mismatched=$fails verdict=$([ "$fails" -eq 0 ] && echo PASS || echo FAIL)"
[ "$fails" -eq 0 ] && exit 0
exit 1
