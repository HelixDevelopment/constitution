#!/usr/bin/env bash
# cm_gemini_md_lockstep_mutation_test.sh — paired §1.1 meta-test for
# cm_gemini_md_lockstep.sh (CM-GEMINI-MD-LOCKSTEP, §11.4.157).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL: each of its checks must be able to FAIL on a tree
# that violates exactly that property, and the gate must never refuse a tree
# that IS in lockstep — a false-positive refusal is a §11.4.201(1) FAIL-bluff of
# the same severity as a false pass. Each fixture is a scratch project root
# holding only the carrier registry and the carrier files; the real repository
# is never modified (§11.4.84).
#
# Cases (golden):
#   G1 subject and mirrors carry the same anchors at the same depth  -> exit 0
#   G2 subject LAGS in depth (mirror reaches a higher anchor)         -> exit 1
#   G3 subject is MISSING an anchor a mirror carries                  -> exit 1
#   G4 subject carries an anchor a mirror does not (reverse drift)    -> exit 1
#   G5 subject carrier file absent                                    -> exit 1
#   G6 registry declares no mirror (nothing to lock against)          -> exit 2 BLIND
#   G7 subject yields zero block-starts                               -> exit 2 BLIND
#
# Paired mutations (each a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control               — the identity copy passes every case
#   GM1 missing-literals check disabled -> G2 and G3 must be caught
#   GM2 reverse-drift check disabled    -> G4 must be caught
#   GM3 zero-block BLIND relaxed        -> G7 must be caught
#   GM4 no-mirror BLIND relaxed         -> G6 must be caught
# (The clause-(B) depth lag has no separate FAIL path by design: with the id
#  sets required to be equal, a lag can only exist as a set difference, so it is
#  REPORTED by C2 and DECIDED by C3. A separate check would be unreachable dead
#  code — and that is precisely what this harness exists to expose.)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_gemini_md_lockstep_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_GEMINI_LOCKSTEP_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants). CM_ANCHOR_BLOCK_SCAN is pinned to a scratch COPY
#   of the REAL extractor so a mutant living in a scratch dir is caught for the
#   check it disables, never merely for being unable to find its sibling extractor
#   (the gate guards that variable: a pin is honoured only under HELIX_TEST_MODE=1
#   and under the temp root, which is exactly where the copy is made).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). Read-only w.r.t. the repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, grep.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.157, §11.4.201(1)(6)(7), §11.4.6,
#   §11.4.18 (the gate's guide: docs/scripts/cm_gemini_md_lockstep.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_GEMINI_LOCKSTEP_GATE_UNDER_TEST:-$HERE/cm_gemini_md_lockstep.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

REAL_SCAN="$HERE/lib/anchor_block_scan.py"
[ -r "$REAL_SCAN" ] || { echo "BLIND: shared extractor missing at $REAL_SCAN" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_gemini_lock_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
# This harness points gates at fixture roots and at a pinned extractor: a guarded override
# (scripts/lib/gate_env_override.sh) is honoured only under the test switch, and a path only
# under the temp root. Mutant copies live in $TMP, so a scratch copy of the REAL extractor is
# what keeps a mutant BLIND-proof without weakening the gate's own guard.
export HELIX_TEST_MODE=1
mkdir -p "${TMP:?}/lib" || exit 2
cp -p "$REAL_SCAN" "${TMP:?}/lib/anchor_block_scan.py" || exit 2
PINNED_SCAN="${TMP:?}/lib/anchor_block_scan.py"
export CM_ANCHOR_BLOCK_SCAN="$PINNED_SCAN"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    mkdir -p "$d/config"
    case "$mode" in
        clean)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
Constitution.md	heading	canonical
AGENTS.md	bold	mirror
CLAUDE.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '### §11.4.10 — Credentials\n' > "$d/Constitution.md"
            printf '**§11.4.10 — Credentials** x\n**§11.4.27 — No-Fakes** x\n' > "$d/AGENTS.md"
            printf '**§11.4.10 — Credentials** x\n**§11.4.27 — No-Fakes** x\n' > "$d/CLAUDE.md"
            printf '**§11.4.10 — Credentials** x\n**§11.4.27 — No-Fakes** x\n' > "$d/GEMINI.md"
            ;;
        subject-lags)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n**§11.4.141 — Files-present-before-edits** x\n' > "$d/AGENTS.md"
            printf '**§11.4.10 — Credentials** x\n' > "$d/GEMINI.md"
            ;;
        subject-missing-literal)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n**§11.4.27 — No-Fakes** x\n' > "$d/AGENTS.md"
            printf '**§11.4.10 — Credentials** x\n' > "$d/GEMINI.md"
            ;;
        subject-over-carries)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n' > "$d/AGENTS.md"
            printf '**§11.4.10 — Credentials** x\n**§11.4.99 — Only-here** x\n' > "$d/GEMINI.md"
            ;;
        subject-absent)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n' > "$d/AGENTS.md"
            : ;; # the declared subject is never created
        no-mirror)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n' > "$d/GEMINI.md"
            ;;
        subject-zero-blocks)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
GEMINI.md	bold	lockstep-subject
TSV
            printf '**§11.4.10 — Credentials** x\n' > "$d/AGENTS.md"
            printf 'Prose only; a mid-body **§11.4.10 — Credentials** carrier is not a block.\n' > "$d/GEMINI.md"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <fixture-mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(CM_ANCHOR_BLOCK_SCAN="$PINNED_SCAN" bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 clean                  "$g"
    expect G2 1 subject-lags           "$g"
    expect G3 1 subject-missing-literal "$g"
    expect G4 1 subject-over-carries   "$g"
    expect G5 1 subject-absent         "$g"
    expect G6 2 no-mirror              "$g"
    expect G7 2 subject-zero-blocks    "$g"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_missing_literal_check_disabled \
    '        [ -z "$only_mirror" ] || fail "C3 $m_path carries anchor(s) $subj_path does not (subject is missing literals the fleet propagates): $(printf '"'"'%s'"'"' "$only_mirror" | tr '"'"'\n'"'"' '"'"' '"'"')"' \
    '        : "C3 missing-literal check disabled by the mutation harness"'
mutate GM2_reverse_drift_check_disabled \
    '        [ -z "$only_subj" ] || fail "C3 $subj_path carries anchor(s) $m_path does not: $(printf '"'"'%s'"'"' "$only_subj" | tr '"'"'\n'"'"' '"'"' '"'"')"' \
    '        : "C3 reverse-drift check disabled by the mutation harness"'
mutate GM3_zero_block_blind_relaxed \
    'blind "C2 $subj_path yields ZERO block-starts' \
    'pass "C2 disabled by the mutation harness'
mutate GM4_no_mirror_blind_relaxed \
    '    || blind "the registry declares no mirror carrier — there is nothing to lock the subject against"' \
    '    || pass "C1 no-mirror disabled by the mutation harness"'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
echo "MUTATION PAIR INVALID"
exit 1
