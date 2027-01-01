#!/usr/bin/env bash
# cm_anchor_block_integrity_mutation_test.sh — paired §1.1 meta-test for
# cm_anchor_block_integrity.sh (CM-ANCHOR-BLOCK-INTEGRITY, §11.4.227(B)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL: every check it claims to perform must be able to FAIL
# on a tree that violates exactly that property, and the gate must never refuse
# a tree that satisfies §11.4.227(B) — a false-positive refusal is a
# §11.4.201(1) FAIL-bluff of the same severity as a false pass. Each fixture is
# a scratch project root holding only the carrier registry and the carrier
# files; the real repository is never modified (§11.4.84).
#
# Cases (golden):
#   G1 clean: canonical + mirror, each anchor defined once      -> exit 0
#   G2 duplicate anchor block in the canonical (heading) file   -> exit 1
#   G3 duplicate anchor block in a mirror (bold) file           -> exit 1
#   G4 declared carrier file absent                             -> exit 1
#   G5 carrier present but zero block-starts                    -> exit 2 (BLIND)
#   G6 carrier registry row with an out-of-vocabulary form      -> exit 1
#   G7 parent + sub-anchor in one file, no duplicate            -> exit 0
#      (the §11.4.227(B) full-dotted-id fact: a prefix-matching extractor
#       reports the sub-anchor as a duplicate of its parent and would FAIL here)
#
# Paired mutations (each a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control            — the identity copy passes every case (the
#                                     harness itself is not the reason a mutant
#                                     is caught)
#   GM1 duplication check disabled   -> G2 and G3 must be caught
#   GM2 missing-carrier check disabled -> G4 must be caught
#   GM3 zero-block BLIND relaxed     -> G5 must be caught
#   GM4 registry form check disabled -> G6 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_anchor_block_integrity_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_ANCHOR_BLOCK_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants; the real gate reads only --root/--carriers).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` (removed on exit). Read-only w.r.t. the repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, grep, sed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.227(B), §11.4.201(1)(6)(7), §11.4.6,
#   §11.4.18 (the gate's guide:
#   docs/scripts/cm_anchor_block_integrity.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_ANCHOR_BLOCK_GATE_UNDER_TEST:-$HERE/cm_anchor_block_integrity.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

# The mutants live in a scratch dir, so the gate cannot resolve its sibling
# extractor relative to its own path. Pin the REAL extractor explicitly: a
# mutant must be caught for the check it disables, never merely for being blind.
REAL_SCAN="$HERE/lib/anchor_block_scan.py"
[ -r "$REAL_SCAN" ] || { echo "BLIND: shared extractor missing at $REAL_SCAN" >&2; exit 2; }
export CM_ANCHOR_BLOCK_SCAN="$REAL_SCAN"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_anchor_block_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
# scratch mirror of the layout the gate resolves its siblings from (HERE/lib extractor, HERE/../lib guard lib)
mkdir -p "$TMP/gates/lib" "$TMP/lib"
cp -- "$REAL_SCAN" "$TMP/gates/lib/anchor_block_scan.py" || exit 2
[ -r "$HERE/../lib/gate_env_override.sh" ] || { echo "BLIND: guard lib missing at $HERE/../lib/gate_env_override.sh" >&2; exit 2; }
cp -- "$HERE/../lib/gate_env_override.sh" "$TMP/lib/gate_env_override.sh" || exit 2
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# fixture <dir> <mode> : build a carrier registry + carrier files for one case
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d/config"
    case "$mode" in
        clean)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
# path	form	role
Constitution.md	heading	canonical
AGENTS.md	bold	mirror
TSV
            cat > "$d/Constitution.md" <<'MD'
# Canonical
### §11.4.10 — Credentials-handling mandate
body
### §11.4.27 — No-Fakes mandate
body
MD
            cat > "$d/AGENTS.md" <<'MD'
# Mirror
**§11.4.10 — Credentials-handling mandate** body
**§11.4.27 — No-Fakes mandate** body
MD
            ;;
        dup-canonical)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
Constitution.md	heading	canonical
TSV
            cat > "$d/Constitution.md" <<'MD'
# Canonical
### §11.4.10 — Credentials-handling mandate
body
### §11.4.10 — Credentials-handling mandate (second, re-minted)
body
MD
            ;;
        dup-mirror)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
AGENTS.md	bold	mirror
TSV
            cat > "$d/AGENTS.md" <<'MD'
# Mirror
**§11.4.27 — No-Fakes mandate** body
text between the two blocks keeps them separate lines
**§11.4.27 — No-Fakes mandate (again)** body
MD
            ;;
        absent-carrier)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
GEMINI.md	bold	lockstep-subject
TSV
            : ;; # the declared carrier is never created
        zero-blocks)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
GEMINI.md	bold	lockstep-subject
TSV
            cat > "$d/GEMINI.md" <<'MD'
# Mirror with no anchor block-starts
Plain prose only. A mid-body mention of **§11.4.10 — Credentials** is a
carrier, never a block (§11.4.227(B)).
MD
            ;;
        bad-registry)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
QWEN.md	markdown-ish	mirror
TSV
            cat > "$d/QWEN.md" <<'MD'
**§11.4.10 — Credentials-handling mandate** body
MD
            ;;
        sub-anchor)
            cat > "$d/config/anchor_block_carriers.tsv" <<'TSV'
Constitution.md	heading	canonical
TSV
            cat > "$d/Constitution.md" <<'MD'
# Canonical
### §11.4.10 — Credentials-handling mandate
body
### §11.4.10.A — Pre-store credential leak audit
body
MD
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

# expect <case-id> <expected-rc> <fixture-mode> <gate>
expect() {
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    # A mutant sits in a scratch layout that mirrors the repo ($TMP/gates + $TMP/lib), so the gate's own
    # self-relative lookups (guard lib, trusted extractor) resolve to byte-identical copies of the sanctioned
    # files; the extractor passed in is the one trusted next to THAT gate (the real one for the real gate).
    local scan="$REAL_SCAN"; [ "$(dirname "$gate")" = "$HERE" ] || scan="$(dirname "$gate")/lib/anchor_block_scan.py"
    out="$(CM_ANCHOR_BLOCK_SCAN="$scan" bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 clean         "$g"
    expect G2 1 dup-canonical "$g"
    expect G3 1 dup-mirror    "$g"
    expect G4 1 absent-carrier "$g"
    expect G5 2 zero-blocks   "$g"
    expect G6 1 bad-registry  "$g"
    expect G7 0 sub-anchor    "$g"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/gates/mut_${name}.sh"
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
mutate GM1_duplication_check_disabled \
    '    if [ -z "$dups" ]; then' \
    '    if true; then'
mutate GM2_missing_carrier_check_disabled \
    '        fail "C2 declared carrier '"'"'$c_path'"'"' (role $c_role) is absent — a vanished carrier is §11.4.157 drift, not an empty result"
        continue' \
    '        : "C2 disabled by the mutation harness"
        continue'
mutate GM3_zero_block_blind_relaxed \
    '        blind "C3 $c_path yields ZERO '"'"'${c_form}'"'"'-form block-starts — that is blindness (or an empty carrier), never a clean file (§11.4.201(6))"' \
    '        pass "C3 disabled by the mutation harness"'
mutate GM4_registry_form_check_disabled \
    "        *) echo \"❌ FAIL  C1 \$CARRIERS:\$lineno — form '\${c_form:-}' is not heading|bold\" >&2; bad_rows=\$((bad_rows + 1)); continue ;;" \
    '        *) ;;'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
echo "MUTATION PAIR INVALID"
exit 1
