#!/usr/bin/env bash
# cm_gemini_md_lockstep.sh — CM-GEMINI-MD-LOCKSTEP gate (§11.4.157).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.157 makes every per-agent context carrier a FIRST-CLASS governance
# document, equal to its siblings, and names this gate:
#
#   "recommended gate `CM-GEMINI-MD-LOCKSTEP` (GEMINI.md's highest §11.4.N is
#    not less than the other three mirrors' highest)"                    — (B)
#   "(C) Equal status, equal rules. `GEMINI.md` restates the SAME literal
#    `11.4.N` anchors the §11.4.x propagation gates require"
#
# This gate asserts BOTH halves, against the carrier set the project declares in
# `config/anchor_block_carriers.tsv` (§11.4.35 DATA — the anchor itself says the
# carrier set extends to "any other relevant per-agent context file a runtime
# introduces", so a hardcoded five-file list would silently stop covering a
# carrier a project adds):
#
#   C1 exactly one `lockstep-subject` carrier and at least one `mirror`;
#   C2 the subject's highest anchor number versus every mirror's highest —
#      clause (B). REPORTED here and DECIDED by C3: with the two id sets
#      required to be equal, a depth lag can only exist AS a set difference, so
#      a separate FAIL path here would be unreachable on its own inputs, and a
#      check that cannot fail independently is exactly what the paired §1.1
#      mutation exposes. The lag the anchor's own case study measured (GEMINI.md
#      stuck at §11.4.141 while the fleet reached §11.4.155) is caught by C3,
#      which names the missing literals rather than a single number;
#   C3 the subject's anchor-id set EQUALS every mirror's set (clause (C) — the
#      same literals, in both directions; a subject that carries an anchor the
#      mirrors lost is drift too, and is reported, not silently ignored).
#
# ── What this gate does NOT assert (§11.4.6 honest boundary) ────────────────
# It compares ANCHOR IDS (block-starts, §11.4.227(B)), never clause BODIES: a
# compact mirror legitimately restates a clause in fewer words, so a body hash
# would report drift that is not drift (§11.4.201(1)). Prose parity is a review
# obligation (§11.4.142 / §11.4.194), not a mechanical fact. Duplication WITHIN
# a carrier is the sibling gate `CM-ANCHOR-BLOCK-INTEGRITY`; this gate is the
# cross-carrier half.
#
# ── Control needle (§11.4.201(6)/(7)(b)) ────────────────────────────────────
# Before any comparison, the SAME extractor is run against a synthetic mirror
# holding one planted bold block and one mid-body citation. If the extractor
# misses the block or counts the citation, the gate reports BLIND (exit 2) and
# claims nothing about lockstep — an empty id set and a blind extractor produce
# the identical quiet zero (§11.4.201(6)).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_gemini_md_lockstep.sh [--root <root>] [--carriers <file>] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --carriers FILE  carrier registry (default <root>/config/anchor_block_carriers.tsv)
#     --quiet          suppress PASS lines (FAIL/BLIND are always printed)
#     -h|--help        print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <root>/config/anchor_block_carriers.tsv — TAB columns: path, form, role.
#   scripts/gates/lib/anchor_block_scan.py — the shared extractor (by reference).
#   CM_ANCHOR_BLOCK_SCAN — optional extractor-path override (harness only; it
#   changes WHERE the extractor loads from, never what this gate asserts).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, the per-carrier anchor census with
#   each carrier's highest anchor, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. The needle fixture lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, awk, sort. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.157 (the anchor), §11.4.227(B) (block-start counting this reuses),
#   §11.4.35 (carrier set as DATA), §11.4.201(1)(6)(7) (no false refusal /
#   false-null / control needle), §11.4.6, §11.4.251 (one mechanism), §1.1
#   (paired mutation: cm_gemini_md_lockstep_mutation_test.sh, which was RUN).
#   Sibling: cm_anchor_block_integrity.sh. Guide:
#   docs/scripts/cm_gemini_md_lockstep.md.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (instrument/registry unusable) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-GEMINI-MD-LOCKSTEP"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
CARRIERS=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --carriers) [ $# -ge 2 ] || { echo "${GATE}: --carriers needs a value" >&2; exit 64; }; CARRIERS="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,80p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
# The shared extractor decides every block it reports, so a substituted extractor forges the verdict: only the one
# shipped beside this gate is a legitimate target, anything else needs the test switch.
cm_gate_env_set SCAN CM_ANCHOR_BLOCK_SCAN "$HERE/lib/anchor_block_scan.py" path --trusted "$HERE/lib/anchor_block_scan.py"
[ -r "$SCAN" ] || { echo "${GATE}: BLIND -- shared extractor missing at $SCAN" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND -- python3 required by the shared extractor" >&2; exit 2; }
[ -n "$CARRIERS" ] || CARRIERS="$ROOT/config/anchor_block_carriers.tsv"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_gemini_lockstep.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

# ── Control needle ──────────────────────────────────────────────────────────
{
    printf '# needle mirror\n'
    printf '**§11.4.10 — Credentials-handling mandate** compact body\n'
    printf 'A mid-body mention of **§11.4.10 — Credentials-handling mandate** is a carrier.\n'
} > "${TMP:?}/needle.md"
needle="$(python3 "$SCAN" --file "${TMP:?}/needle.md" --form bold 2>/dev/null)" \
    || blind "the extractor failed on its own needle sample"
needle_n="$(printf '%s' "$needle" | grep -c . || true)"
[ "${needle_n:-0}" -eq 1 ] \
    || blind "needle: the extractor saw ${needle_n:-0} bold block-starts with exactly one planted positive — it cannot distinguish a block from a mid-body carrier, or sees neither"
pass "C0 control needle: the shared extractor separates a bold block-start from a mid-body carrier"

# ── C1: registry shape, subject, mirrors ────────────────────────────────────
[ -e "$CARRIERS" ] || blind "carrier registry not found: $CARRIERS (absent is not 'nothing to compare')"
[ -r "$CARRIERS" ] || blind "carrier registry unreadable: $CARRIERS"
rows="${TMP:?}/carriers.parsed"
: > "$rows"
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
    printf '%s\t%s\t%s\n' "$c_path" "$c_form" "$c_role" >> "$rows"
done < "$CARRIERS"
[ "$bad_rows" -eq 0 ] || { echo "❌ FAIL  C1 carrier registry is malformed ($bad_rows row(s))"; echo "❌ ${GATE}: FAIL -- 1 check(s) failed"; exit 1; }

subject_rows="$(awk -F'\t' '$3=="lockstep-subject"' "$rows")"
mirror_rows="$(awk -F'\t' '$3=="mirror"' "$rows")"
n_subject="$(printf '%s' "$subject_rows" | grep -c . || true)"
n_mirror="$(printf '%s' "$mirror_rows" | grep -c . || true)"
[ "${n_subject:-0}" -eq 1 ] \
    || blind "the registry declares ${n_subject:-0} lockstep-subject carrier(s); exactly one must be declared (an ambiguous subject makes 'in lockstep with what?' undecidable)"
[ "${n_mirror:-0}" -ge 1 ] \
    || blind "the registry declares no mirror carrier — there is nothing to lock the subject against"
subj_path="$(printf '%s' "$subject_rows" | cut -f1)"
subj_form="$(printf '%s' "$subject_rows" | cut -f2)"
pass "C1 registry: subject '$subj_path' versus ${n_mirror} mirror(s)"

# ── anchor set per carrier: id<TAB>line, plus the highest number ────────────
anchor_set() { # anchor_set <path> <form> ; prints "id<TAB>line" rows
    local p="$1" f="$2" out
    out="$(python3 "$SCAN" --file "$p" --form "$f" 2>/dev/null)" || return 2
    printf '%s' "$out" | awk -F'\t' 'NF>=2 { print $1 "\t" $2 }'
}

highest_of() { # highest_of <id-col stream on stdin>
    awk -F'\t' '{ n=$1; sub(/^§11\.4\./, "", n); split(n, p, "."); print p[1] }' | sort -n | tail -1
}

[ -f "$(cbp "$ROOT" "$subj_path")" ] || fail "C1 lockstep-subject carrier '$subj_path' is absent at $ROOT/$subj_path"
[ "$FAILN" -eq 0 ] || { echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"; exit 1; }

subj_abs="$(cbp "$ROOT" "$subj_path")"
subj_ids="$(anchor_set "$subj_abs" "$subj_form")" || blind "the extractor could not read $subj_path"
subj_n="$(printf '%s' "$subj_ids" | grep -c . || true)"
[ "${subj_n:-0}" -gt 0 ] || blind "C2 $subj_path yields ZERO block-starts — blindness, never a clean lockstep (§11.4.201(6))"
subj_high="$(printf '%s\n' "$subj_ids" | highest_of)"

# ── C2/C3: per mirror ───────────────────────────────────────────────────────
lags=0
while IFS=$'\t' read -r m_path m_form _m_role; do
    [ -n "${m_path:-}" ] || continue
    if [ ! -f "$(cbp "$ROOT" "$m_path")" ]; then
        fail "C2 mirror '$m_path' is absent at $ROOT/$m_path — a vanished carrier cannot be in lockstep"
        continue
    fi
    m_ids="$(anchor_set "$(cbp "$ROOT" "$m_path")" "$m_form")" || blind "the extractor could not read $m_path"
    m_n="$(printf '%s' "$m_ids" | grep -c . || true)"
    [ "${m_n:-0}" -gt 0 ] || blind "C2 $m_path yields ZERO block-starts — blindness, never a clean lockstep"
    m_high="$(printf '%s\n' "$m_ids" | highest_of)"

    # Clause (B) depth is REPORTED here and DECIDED by C3 below: with the two id
    # sets required to be equal, a depth lag can only exist as a set difference,
    # so a separate FAIL path here would be unreachable dead code — and a check
    # that cannot fail is exactly what the paired §1.1 mutation exposes. The
    # measured lag is still printed, and the ids that cause it are named by C3.
    if [ "$subj_high" -ge "$m_high" ]; then
        pass "C2 $subj_path depth: highest §11.4.${subj_high} >= $m_path highest §11.4.${m_high} (no lag)"
    else
        echo "ℹ️  C2 $subj_path LAGS $m_path: highest §11.4.${subj_high} < §11.4.${m_high} — decided by C3 below (§11.4.157(B) silent drift)"
        lags=$((lags + 1))
    fi

    only_subj="$(comm -23 <(printf '%s\n' "$subj_ids" | cut -f1 | sort -u) <(printf '%s\n' "$m_ids" | cut -f1 | sort -u))"
    only_mirror="$(comm -13 <(printf '%s\n' "$subj_ids" | cut -f1 | sort -u) <(printf '%s\n' "$m_ids" | cut -f1 | sort -u))"
    if [ -z "$only_subj" ] && [ -z "$only_mirror" ]; then
        pass "C3 $subj_path restates exactly the same ${m_n} anchor ids as $m_path"
    else
        [ -z "$only_subj" ] || fail "C3 $subj_path carries anchor(s) $m_path does not: $(printf '%s' "$only_subj" | tr '\n' ' ')"
        [ -z "$only_mirror" ] || fail "C3 $m_path carries anchor(s) $subj_path does not (subject is missing literals the fleet propagates): $(printf '%s' "$only_mirror" | tr '\n' ' ')"
    fi
done <<< "$mirror_rows"

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed (${lags} mirror(s) reported a depth lag; the lag is DECIDED by C3, which names every id the subject is missing)"
    exit 1
fi
echo "✅ ${GATE}: PASS — $subj_path is in lockstep with every mirror (same anchors, no depth lag)"
exit 0
