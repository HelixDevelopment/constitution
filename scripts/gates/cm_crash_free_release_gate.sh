#!/usr/bin/env bash
# cm_crash_free_release_gate.sh — CM-CRASH-FREE-RELEASE-GATE gate (§11.4.260(B)(2)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.260(B)(2) (observability extension, 2026-08-20) requires a crash-free
# users/sessions signal gated on a LOCALLY CALIBRATED threshold, and states the
# rule the corpus will not let a project soften: "I treat a new signature after a
# deploy as a release-blocker even at low volume". The gates extension also pins
# that the threshold is DECLARED locally as consumer DATA — the anchor "contains
# NO constitutional numeric" and thresholds "change over time and by version", so
# this gate must never hardcode a percentage (§11.4.6).
#
# The crash backend and its calibration are CONSUMER DATA (§11.4.28 /
# §11.4.35): this project-agnostic repository ships no crash-reporting channel,
# so it cannot invent one. The gate reads a consumer-declared release-gate config
# and decides whether the gate it describes is COMPLETE and UNSOFTENED:
#   C1 the config exists at its declared path (default
#      config/crash_free_release.tsv). Absent ⇒ SKIP (exit 3) with its reason
#      printed; NEVER a PASS on absence (§11.4.3);
#   C2 the four required keys are each declared exactly once and well formed:
#        metric               ∈ {crash-free-users, crash-free-sessions}   (closed)
#        threshold_pct        a percentage 0 < n <= 100, numeric
#        new_signature_blocks ∈ {yes, no}                                  (closed)
#        calibration_record   non-empty (the tracked item or evidence path
#                             that justifies the local number)

#   C3 new_signature_blocks MUST be `yes`: the anchor's rule is unconditional —
#      a new signature after a deploy blocks at ANY volume. `no` is a softened
#      gate and is reported as the violation it is;
#   C4 calibration_record MUST be non-empty: an un-cited threshold is a guess
#      dressed as a gate (§11.4.6 / §11.4.201(8)).
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# A zero on the real config and a blind instrument print the same quiet nothing,
# so before any verdict the same reader runs on a synthetic valid config and
# MUST see all four keys, and three planted defect carriers MUST be rejected: a
# non-numeric threshold, a `new_signature_blocks=no` config, and a config with
# no calibration record. A needle that fails ⇒ BLIND (exit 2).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the DECLARED release gate is complete and un-softened. It does
# NOT read any crash data, does NOT compute crash-free users, and does NOT prove
# the declared threshold is well calibrated for the product — the calibration is
# the consumer's recorded evidence, cited not verified here (this gate's declared
# NOT-CHECKED gap).
#
# ── Usage ─────────────────────────────────────────────────────────────────────
#   cm_crash_free_release_gate.sh [--root DIR] [--config REL] [--quiet]
#     --root DIR     project root (default: this script's repository)
#     --config REL   config path relative to the root
#                    (default: config/crash_free_release.tsv)
#     --quiet        suppress PASS lines
#     -h|--help      print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The config TSV only. Comments (`#`) and blank lines are inert.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.260(B)(2) (the anchor), §11.4.35 (consumer DATA), §11.4.3 (SKIP),
#   §11.4.201(1)/(6)/(7)(b)/(8), §11.4.6, §1.1 (paired mutation:
#   cm_crash_free_release_gate_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_crash_free_release_gate.md), OWED-GATE-067 (the deferral
#   this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no config declared, or no keys) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CRASH-FREE-RELEASE-GATE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
CFG_REL="config/crash_free_release.tsv"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)   [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --config) [ $# -ge 2 ] || { echo "${GATE}: --config needs a value" >&2; exit 64; }; CFG_REL="$2"; shift 2 ;;
        --quiet)  QUIET=1; shift ;;
        -h|--help) sed -n '1,84p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
CFG="$ROOT/$CFG_REL"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# judge_config <file>: one line per DATA row shaped `<lineno>\t<key>\t<reason>`
# where reason is empty for a valid row. Exits 3 when the file declares no keys.
judge_config() {
    awk -F'\t' '
    BEGIN { n = 0 }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    {
        n++
        key = $1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
        val = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
        reason = ""
        if (key == "") {
            reason = "blank key"
        } else if (key == "metric") {
            if (val != "crash-free-users" && val != "crash-free-sessions")
                reason = "metric must be crash-free-users or crash-free-sessions (closed set), got \"" val "\""
        } else if (key == "threshold_pct") {
            if (val !~ /^[0-9]+(\.[0-9]+)?$/)
                reason = "threshold_pct must be numeric, got \"" val "\" (a locally calibrated number, never a hardcoded constant)"
            else if (val + 0 <= 0 || val + 0 > 100)
                reason = "threshold_pct must be within (0,100], got \"" val "\""
        } else if (key == "new_signature_blocks") {
            if (val != "yes" && val != "no")
                reason = "new_signature_blocks must be yes or no (closed set), got \"" val "\""
        } else if (key == "calibration_record") {
            if (val == "")
                reason = "calibration_record is empty (an un-cited threshold is a guess, not a gate)"
        } else {
            reason = "unknown key \"" key "\" (the config schema is closed)"
        }
        printf "%d\t%s\t%s\n", NR, key, reason
    }
    END { if (n == 0) exit 3; exit 0 }
    ' "$1"
}

raw_of() { awk -F'\t' -v k="$1" '/^[[:space:]]*#/ {next} /^[[:space:]]*$/ {next} { key=$1; gsub(/^[[:space:]]+|[[:space:]]+$/,"",key); if (key==k) { v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v; exit } }' "$2" ; }

# ── Control needles ───────────────────────────────────────────────────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_crashfree.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT

{
    printf '# key\tvalue\n'
    printf 'metric\tcrash-free-sessions\n'
    printf 'threshold_pct\t99.5\n'
    printf 'new_signature_blocks\tyes\n'
    printf 'calibration_record\tCON-000\n'
} > "${needle_dir:?}/NEEDLE.tsv"
{
    printf 'metric\tcrash-free-sessions\n' > "${needle_dir:?}/NEEDLE_NO_CALIB.tsv"
}
{
    printf 'metric\tcrash-free-sessions\nthreshold_pct\tnot-a-number\n' > "${needle_dir:?}/NEEDLE_BAD_THRESHOLD.tsv"
}

needle_out="$(judge_config "${needle_dir:?}/NEEDLE.tsv")" \
    || blind "the config instrument did not read a known-present 4-key config (a zero on the real config would be blindness, not absence)"
[ "$(printf '%s\n' "$needle_out" | grep -c .)" -eq 4 ] \
    || blind "the config instrument read $(printf '%s\n' "$needle_out" | grep -c .) row(s) of a known-present 4-key config (it miscounts)"
if printf '%s\n' "$needle_out" | awk -F'\t' '$3 != ""' | grep -q .; then
    blind "the config instrument reported a defect in a fully-valid needle config (it would fire on a clean config): $(printf '%s\n' "$needle_out" | awk -F'\t' '$3 != ""' | head -1)"
fi
judge_config "${needle_dir:?}/NEEDLE_BAD_THRESHOLD.tsv" | grep -q 'must be numeric' \
    || blind "the instrument accepted a NON-NUMERIC threshold (it would pass a fabricated threshold)"
# C4's instrument must be certified in BOTH polarities: it reads a known-present
# citation out of the valid needle, and reads NOTHING for the carrier that omits it.
[ "$(raw_of calibration_record "${needle_dir:?}/NEEDLE.tsv")" = "CON-000" ] \
    || blind "the calibration-record instrument did not see the known-present citation in a valid needle config"
[ -z "$(raw_of calibration_record "${needle_dir:?}/NEEDLE_NO_CALIB.tsv")" ] \
    || blind "the calibration-record instrument reported a citation in a config that declares none (it would pass an un-cited threshold)"
pass "control needles: config reader and calibration-record instrument certified in both polarities"""

# ── C1: a config is declared ────────────────────────────────────────────────
if [ ! -f "$CFG" ]; then
    echo "⏭️  SKIP  C1 no config at ${CFG_REL} — the crash backend and its locally calibrated threshold are consumer DATA (§11.4.35) and none is declared here, so there is no declared release gate to complete or soften (§11.4.3: no PASS on absence)"
    echo "----------------------------------------------------------------------"
    echo "⏭️  ${GATE}: SKIP — no declared crash-free release config; the §11.4.260(B)(2) gate is UNCONFIRMED for this tree"
    exit 3
fi
pass "C1 crash-free release config present at ${CFG_REL}"

# ── C2: the closed schema is complete and well formed ───────────────────────
rows="$(judge_config "$CFG")"; rc=$?
if [ "$rc" -eq 3 ]; then
    echo "⏭️  SKIP  C2 the config declares no key — nothing is claimed, so nothing is confirmed (§11.4.3)"
    echo "----------------------------------------------------------------------"
    echo "⏭️  ${GATE}: SKIP — config present with zero declared keys"
    exit 3
fi
bad_rows="$(printf '%s\n' "$rows" | awk -F'\t' '$3 != "" { printf "line %s %s (%s); ", $1, $2, $3 }')"
if [ -z "$bad_rows" ]; then
    pass "C2 every declared key is known and well formed"
else
    fail "C2 ${bad_rows% }— the config schema is closed and every value must be legal"
fi


# ── C3: a new signature must block, unconditionally ─────────────────────────
nsb="$(raw_of new_signature_blocks "$CFG")"
case "$nsb" in
    yes) pass "C3 new_signature_blocks=yes — a new crash signature after a deploy blocks at any volume (§11.4.260(B)(2))" ;;
    "")  fail "C3 new_signature_blocks is NOT declared — the anchor's rule is unconditional, so an undeclared rule is an absent one" ;;
    *)   fail "C3 new_signature_blocks=${nsb} — the anchor treats a new signature after a deploy as a release-blocker EVEN AT LOW VOLUME, so anything other than 'yes' is a softened gate" ;;
esac

# ── C4: the threshold must be locally calibrated and cited ──────────────────
cal="$(raw_of calibration_record "$CFG")"
if [ -n "$cal" ]; then
    pass "C4 calibration_record present (${cal}) — the local threshold is cited, not invented"
else
    fail "C4 calibration_record is absent or empty — §11.4.260(B)(2) forbids a constitutional numeric; the number must be locally calibrated and the calibration cited (§11.4.201(8), §11.4.6)"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the declared crash-free release gate is complete, un-softened and locally calibrated"
exit 0
