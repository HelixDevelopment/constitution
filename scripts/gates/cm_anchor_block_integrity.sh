#!/usr/bin/env bash
# cm_anchor_block_integrity.sh — CM-ANCHOR-BLOCK-INTEGRITY gate (§11.4.227(B)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.227(B) replaces the presence-grep idiom ("the anchor literal occurs at
# least once") with BLOCK-START counting, and states three decidable
# obligations:
#
#   "every propagation-class gate counts BLOCK-STARTS (structural line-anchored
#    heading patterns), never bare literals: exactly ONE block per anchor per
#    governance file (0 = absence, >1 = DUPLICATION, FAIL naming anchor + file);
#    ... mid-body citations are CARRIERS and never count; ZERO blocks extracted
#    = BLIND-OR-EMPTY never clean (§11.4.201(6)); an anchor NUMBER heading two
#    mandates is a COLLISION and FAILs".
#
# This gate asserts the WITHIN-FILE half of that clause:
#
#   C1 the declared carrier registry parses (path, form, role);
#   C2 every declared carrier file exists;
#   C3 each carrier yields a non-empty block-start set (a zero extraction from a
#      non-empty governance file is BLINDNESS, never cleanliness);
#   C4 no anchor id is a block-start more than once in the SAME file
#      (DUPLICATION / number-collision), cited as file:line1,line2.
#
# ── What this gate does NOT assert (§11.4.6 honest boundary) ────────────────
# §11.4.227(B) also asks for "content-hash EQUALITY across the declared §11.4.157
# lockstep mirror set". That is the SIBLING gate `CM-GEMINI-MD-LOCKSTEP`
# (cm_gemini_md_lockstep.sh), which compares the carriers against each other.
# Cross-file body-hash parity is deliberately NOT asserted here: the measured
# carriers legitimately differ in block BOUNDARY because a compact mirror embeds
# full-body `### §11.4.N` restatements, so a naive body hash reports drift that
# is not drift (§11.4.201(1)). One mechanism per obligation (§11.4.251).
#
# ── Control needle (§11.4.201(6)/(7)(b)) ────────────────────────────────────
# Before any verdict is reported, the SAME extractor, through the SAME code
# path, is run against a synthetic sample holding four planted facts:
#   * a parent anchor block          -> must be extracted, exactly once;
#   * a sub-anchor `§11.4.10.A`      -> must be extracted AS ITS OWN id and MUST
#                                       NOT be counted as a second `§11.4.10`
#                                       (the measured prefix-match defect);
#   * a mid-body citation            -> must NOT be extracted (carrier);
#   * a deliberate duplicate         -> must be counted twice.
# If any needle is missed the instrument is BLIND (exit 2) and no claim is made
# about the governance files.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_anchor_block_integrity.sh [--root <root>] [--carriers <file>] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --carriers FILE  carrier registry (default <root>/config/anchor_block_carriers.tsv)
#     --quiet          suppress PASS lines (FAIL/BLIND are always printed)
#     -h|--help        print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <root>/config/anchor_block_carriers.tsv — TAB, `#` comments, columns:
#     1 path   repository-relative governance file
#     2 form   `heading` (markdown heading block) | `bold` (bold-led block)
#     3 role   `canonical` | `mirror` | `lockstep-subject`
#   scripts/gates/lib/anchor_block_scan.py — the shared extractor (by reference).
#   CM_ANCHOR_BLOCK_SCAN  optional override of the extractor path. It affects
#   ONLY where the extractor is loaded from, never what the gate asserts: the
#   §1.1 mutation harness sets it so a one-place MUTANT COPY of this gate (which
#   lives in a scratch dir) still loads the real, unmutated extractor and is
#   therefore caught for the right reason instead of dying BLIND.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, a per-carrier block census, then a
#   summary line. Diagnostics on stderr.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. The needle fixtures live in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, awk. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.227(B) (the anchor), §11.4.157 (carrier lockstep), §11.4.201(1)(6)(7)
#   (no false refusal / false-null / control needle), §11.4.6, §11.4.251 (one
#   mechanism), §1.1 (paired mutation:
#   cm_anchor_block_integrity_mutation_test.sh, which was RUN).
#   Sibling: cm_gemini_md_lockstep.sh. Guide:
#   docs/scripts/cm_anchor_block_integrity.md.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (instrument/registry unusable) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-ANCHOR-BLOCK-INTEGRITY"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path)
# or when they resolve to the sanctioned production extractor (--trusted); anything else is IGNORED, the real default used.
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
ROOT="$(cd "$HERE/../.." && pwd)"
CARRIERS=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --carriers) [ $# -ge 2 ] || { echo "${GATE}: --carriers needs a value" >&2; exit 64; }; CARRIERS="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
# carrier_body (WP5a): a carrier is read at the file that holds its FULL text.
# shellcheck source=lib/carrier_body.sh
if [ -f "$HERE/lib/carrier_body.sh" ]; then . "$HERE/lib/carrier_body.sh"
elif [ -f "$ROOT/scripts/gates/lib/carrier_body.sh" ]; then . "$ROOT/scripts/gates/lib/carrier_body.sh"   # a mutation harness runs a copy of this gate
elif [ -e "$ROOT/config/carrier_forms.tsv" ] || [ -d "$ROOT/carriers/full" ]; then
  echo "${GATE}: BLIND -- $ROOT declares carrier forms (config/carrier_forms.tsv or carriers/full) but carrier_body.sh is missing: a carrier cannot be read at its full text (never a fall-back to the root file)" >&2; exit 2
else cbp() { printf '%s\n' "$1/$2"; }; carrier_forms_check() { return 0; }; fi
carrier_forms_check "$ROOT" || { echo "${GATE}: BLIND -- the carrier declaration at $ROOT does not resolve (reason above); refusing to read a carrier at a guessed path" >&2; exit 2; }
cm_gate_env_set SCAN CM_ANCHOR_BLOCK_SCAN "$HERE/lib/anchor_block_scan.py" path --trusted "$HERE/lib/anchor_block_scan.py"
[ -r "$SCAN" ] || { echo "${GATE}: BLIND -- shared extractor missing at $SCAN" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND -- python3 required by the shared extractor" >&2; exit 2; }
[ -n "$CARRIERS" ] || CARRIERS="$ROOT/config/anchor_block_carriers.tsv"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_anchor_block.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

# ── Control needle: certify the extractor in BOTH directions, plus the two
#    §11.4.227(B) structural facts (full dotted id, carrier exclusion) ──────
{
    printf '# sample\n'
    printf '### §11.4.10 — Credentials-handling mandate\n'
    printf 'body\n'
    printf '### §11.4.10.A — Pre-store credential leak audit\n'
    printf 'body\n'
    printf 'See **§11.4.10 — Credentials-handling mandate** for the carrier case.\n'
    printf '### §11.4.10 — Credentials-handling mandate\n'
} > "${TMP:?}/needle_heading.md"
{
    printf 'intro\n'
    printf '**§11.4.10 — Credentials-handling mandate** compact\n'
    printf 'body\n'
    printf 'See **§11.4.10 — Credentials-handling mandate** for the carrier case.\n'
} > "${TMP:?}/needle_bold.md"

needle_heading="$(python3 "$SCAN" --file "${TMP:?}/needle_heading.md" --form heading 2>/dev/null)" \
    || blind "the extractor failed on the heading-form needle sample"
needle_bold="$(python3 "$SCAN" --file "${TMP:?}/needle_bold.md" --form bold 2>/dev/null)" \
    || blind "the extractor failed on the bold-form needle sample"

h_parent="$(printf '%s\n' "$needle_heading" | awk -F'\t' '$1=="§11.4.10"' | wc -l | tr -d ' ')"
h_sub="$(printf '%s\n' "$needle_heading" | awk -F'\t' '$1=="§11.4.10.A"' | wc -l | tr -d ' ')"
b_parent="$(printf '%s\n' "$needle_bold" | awk -F'\t' '$1=="§11.4.10"' | wc -l | tr -d ' ')"
[ "${h_parent:-0}" -eq 2 ] \
    || blind "needle: the heading extractor saw ${h_parent:-0} '§11.4.10' blocks, expected 2 (one planted duplicate missed or miscounted)"
[ "${h_sub:-0}" -eq 1 ] \
    || blind "needle: the heading extractor saw ${h_sub:-0} '§11.4.10.A' blocks, expected 1 — a sub-anchor must never be lost or prefix-merged"
[ "${b_parent:-0}" -eq 1 ] \
    || blind "needle: the bold extractor saw ${b_parent:-0} blocks with exactly one planted positive — it cannot tell a block from a mid-body citation, or sees neither"
pass "C0 control needle: the shared extractor counts blocks, keeps sub-anchors distinct, and ignores mid-body citations"

# ── C1: carrier registry ────────────────────────────────────────────────────
[ -e "$CARRIERS" ] || blind "carrier registry not found: $CARRIERS (a missing registry cannot be read as 'no carriers')"
[ -r "$CARRIERS" ] || blind "carrier registry unreadable: $CARRIERS"
registry_rows="${TMP:?}/carriers.parsed"
: > "$registry_rows"
lineno=0
bad_rows=0
while IFS=$'\t' read -r c_path c_form c_role c_extra || [ -n "${c_path:-}" ]; do
    lineno=$((lineno + 1))
    case "${c_path:-}" in ''|'#'*) continue ;; esac
    if [ -n "${c_extra:-}" ]; then
        echo "❌ FAIL  C1 $CARRIERS:$lineno — more than 3 TAB fields (path, form, role)" >&2
        bad_rows=$((bad_rows + 1)); continue
    fi
    case "${c_form:-}" in
        heading|bold) ;;
        *) echo "❌ FAIL  C1 $CARRIERS:$lineno — form '${c_form:-}' is not heading|bold" >&2; bad_rows=$((bad_rows + 1)); continue ;;
    esac
    case "${c_role:-}" in
        canonical|mirror|lockstep-subject) ;;
        *) echo "❌ FAIL  C1 $CARRIERS:$lineno — role '${c_role:-}' is not canonical|mirror|lockstep-subject" >&2; bad_rows=$((bad_rows + 1)); continue ;;
    esac
    printf '%s\t%s\t%s\n' "$c_path" "$c_form" "$c_role" >> "$registry_rows"
done < "$CARRIERS"
if [ "$bad_rows" -ne 0 ]; then
    fail "C1 carrier registry is malformed ($bad_rows row(s))"
else
    n_carriers="$(grep -c . "$registry_rows" || true)"
    [ "${n_carriers:-0}" -gt 0 ] || blind "carrier registry $CARRIERS declares zero carriers (an empty registry would pass vacuously)"
    pass "C1 carrier registry parses ($n_carriers carrier(s), forms and roles in the closed vocabulary)"
fi

# ── C2/C3/C4: per-carrier existence, non-empty extraction, duplication ──────
while IFS=$'\t' read -r c_path c_form c_role; do
    [ -n "${c_path:-}" ] || continue
    abs="$(cbp "$ROOT" "$c_path")"
    if [ ! -f "$abs" ]; then
        fail "C2 declared carrier '$c_path' (role $c_role) is absent — a vanished carrier is §11.4.157 drift, not an empty result"
        continue
    fi
    if ! scan_out="$(python3 "$SCAN" --file "$abs" --form "$c_form" 2>/dev/null)"; then
        blind "the extractor could not read $c_path"
    fi
    n_blocks="$(printf '%s' "$scan_out" | grep -c . || true)"
    if [ "${n_blocks:-0}" -eq 0 ]; then
        blind "C3 $c_path yields ZERO '${c_form}'-form block-starts — that is blindness (or an empty carrier), never a clean file (§11.4.201(6))"
    fi
    pass "C2/C3 $c_path present with ${n_blocks} block-start(s) (${c_form} form, role $c_role)"

    dups="$(printf '%s\n' "$scan_out" | awk -F'\t' 'NF>=2 { c[$1]=c[$1]" "$2; n[$1]++ } END { for (k in n) if (n[k]>1) printf "%s\t%d\t%s\n", k, n[k], c[k] }' | sort)"
    if [ -z "$dups" ]; then
        pass "C4 $c_path: every anchor id is a block-start at most once (no DUPLICATION / number collision)"
    else
        while IFS=$'\t' read -r d_id d_n d_lines; do
            [ -n "${d_id:-}" ] || continue
            fail "C4 $c_path: anchor ${d_id} heads ${d_n} block-starts (lines${d_lines}) — §11.4.227(B) DUPLICATION or number COLLISION"
        done <<< "$dups"
    fi
done < "$registry_rows"

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — every declared governance carrier defines each anchor at most once, needle-certified"
exit 0
