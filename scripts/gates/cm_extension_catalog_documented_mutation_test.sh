#!/usr/bin/env bash
# cm_extension_catalog_documented_mutation_test.sh — paired §1.1 meta-test for
# cm_extension_catalog_documented.sh (CM-EXTENSION-CATALOG-DOCUMENTED, §11.4.228(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL: each check must be able to FAIL on a catalog that
# violates exactly that property, and the gate must never refuse a catalog that
# satisfies §11.4.228(C) — a false-positive refusal is a §11.4.201(1) FAIL-bluff
# of the same severity as a false pass. Each fixture is a scratch project root
# holding only a synthetic catalog; the real repository is never modified
# (§11.4.84) and the real catalog is never edited.
#
# Cases (golden):
#   G1 valid catalog (4 governed columns + one extra, all cells in vocab) -> exit 0
#   G2 catalog file absent                                                -> exit 1
#   G3 no per-platform matrix section                                     -> exit 1
#   G4 matrix header missing the 'Qwen Code' governed column              -> exit 1
#   G5 data row with one cell fewer than the header                       -> exit 1
#   G6 cell outside the closed vocabulary ('yes')                         -> exit 1
#   G7 no liveness-evidence section                                       -> exit 1
#   G8 matrix section present but holding no table                        -> exit 1
#
# Paired mutations (each a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control          — the identity copy passes every case
#   GM1 missing-catalog check disabled   -> G2 must be caught
#   GM2 matrix check disabled            -> G3 and G8 must be caught
#   GM3 platform-column check disabled   -> G4 must be caught
#   GM4 row-width check disabled         -> G5 must be caught
#   GM5 closed-vocabulary check disabled -> G6 must be caught
#   GM6 liveness-section check disabled  -> G7 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_extension_catalog_documented_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_EXTENSION_CATALOG_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants).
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
#   §1.1 (paired mutation), §11.4.228(C), §11.4.201(1)(6)(7), §11.4.6,
#   §11.4.18 (the gate's guide:
#   docs/scripts/cm_extension_catalog_documented.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_EXTENSION_CATALOG_GATE_UNDER_TEST:-$HERE/cm_extension_catalog_documented.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_ext_catalog_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    mkdir -p "$d/docs/extensions"
    local f="$d/docs/extensions/EXTENSIONS_CATALOG.md"
    case "$mode" in
        valid)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code | pi |
| --- | --- | --- | --- | --- | --- |
| skill-catalog | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | CONFIG-ONLY |
| pi-constitution | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | CONFIG-ONLY |

## Liveness evidence

- skill-catalog: CONFIG-ONLY everywhere; no platform load probe exists.
MD
            ;;
        absent) : ;; # the catalog is never created
        no-matrix)
            cat > "$f" <<'MD'
# Extensions Catalog

## Catalogue

| Extension | Status |
| --- | --- |
| skill-catalog | CONFIG-ONLY |

## Liveness evidence
MD
            ;;
        missing-platform)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI |
| --- | --- | --- | --- |
| skill-catalog | CONFIG-ONLY | CONFIG-ONLY | UNTESTED |

## Liveness evidence
MD
            ;;
        short-row)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code |
| --- | --- | --- | --- | --- |
| skill-catalog | CONFIG-ONLY | CONFIG-ONLY | UNTESTED |

## Liveness evidence
MD
            ;;
        bad-vocab)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code |
| --- | --- | --- | --- | --- |
| skill-catalog | yes | CONFIG-ONLY | UNTESTED | UNTESTED |

## Liveness evidence
MD
            ;;
        section-no-table)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

No table here at all — the section heading exists but nothing is readable at a
glance.

## Liveness evidence
MD
            ;;
        no-liveness)
            cat > "$f" <<'MD'
# Extensions Catalog

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code |
| --- | --- | --- | --- | --- |
| skill-catalog | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED |
MD
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <fixture-mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 valid            "$g"
    expect G2 1 absent           "$g"
    expect G3 1 no-matrix        "$g"
    expect G4 1 missing-platform "$g"
    expect G5 1 short-row        "$g"
    expect G6 1 bad-vocab        "$g"
    expect G7 1 no-liveness      "$g"
    expect G8 1 section-no-table "$g"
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
mutate GM1_missing_catalog_check_disabled \
    'if [ ! -f "$CATALOG_ABS" ]; then' \
    'if false; then'
mutate GM2_matrix_check_disabled \
    'if [ -n "$matrix_problem" ]; then
    fail "C2' \
    'if false; then
    fail "C2'
mutate GM3_platform_column_check_disabled \
    '        fail "C3 matrix is missing governed platform column(s):$missing — §11.4.228(A)(1) names them as the minimum"' \
    '        : "C3 disabled by the mutation harness"'
mutate GM4_row_width_check_disabled \
    '        fail "C4 matrix row(s) do not match the ${ncols} header columns: ${short_rows} — a short row silently drops a platform"' \
    '        : "C4 disabled by the mutation harness"'
mutate GM5_vocabulary_check_disabled \
    '    fail "C5 cell(s) outside the closed vocabulary {$VOCAB}: ${bad_cells} — an invented status is not a §11.4.228(A)(1) classification"' \
    '    : "C5 disabled by the mutation harness"'
mutate GM6_liveness_section_check_disabled \
    '    fail "C6 no '"'"'Liveness evidence'"'"' section — §11.4.228(C)(3) requires per extension × platform probe evidence"' \
    '    : "C6 disabled by the mutation harness"'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
echo "MUTATION PAIR INVALID"
exit 1
