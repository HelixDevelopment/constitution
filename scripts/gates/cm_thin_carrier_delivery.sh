#!/usr/bin/env bash
# scripts/gates/cm_thin_carrier_delivery.sh
#
# Purpose : CM-THIN-CARRIER-DELIVERY (context-efficiency WP5a). Proves the carrier form
#           declaration is complete and honest: every governance carrier has exactly one row
#           in config/carrier_forms.tsv, its full text resolves through carrier_body, the
#           declared form agrees with the file, and the four carriers are in lockstep (§11.4.157
#           as amended: all `full`, or none `full`; core/cards may differ per carrier).
# Usage   : bash scripts/gates/cm_thin_carrier_delivery.sh [--root DIR]
# Inputs  : <root>/config/carrier_forms.tsv, the four carriers and their declared full texts.
# Outputs : one PASS/FAIL line per check, then a verdict line.
# Exit    : 0 PASS | 1 FAIL | 2 BLIND (a control needle failed, or the declaration is absent:
#           an absent declaration is not "nothing to check") | 64 usage.
# Side-effects: a mktemp dir for the control needle, removed on exit.
# Deps    : bash, awk, cmp, scripts/gates/lib/carrier_body.sh.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5a), §11.4.35,
#             §11.4.157, §11.4.201, §11.4.273, docs/scripts/cm_thin_carrier_delivery.md.
# Classification: universal (§11.4.17).
set -uo pipefail
GATE="CM-THIN-CARRIER-DELIVERY"
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF/../.." && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
    -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "$GATE: unknown argument '$1'" >&2; exit 64 ;;
  esac
done
[ -d "$ROOT" ] || { echo "⚠ $GATE: BLIND — root '$ROOT' is not a directory"; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
# shellcheck source=lib/carrier_body.sh
. "$SELF/lib/carrier_body.sh"

nfail=0
pass() { echo "✅ PASS  $*"; }
fail() { echo "❌ FAIL  $*"; nfail=$((nfail+1)); }
blind() { echo "⚠ $GATE: BLIND — $*"; exit 2; }

# C0 control needle: the instrument must tell a good tree from three bad ones (§11.4.273).
T="$(mktemp -d "${TMPDIR:-/tmp}/ctd.XXXXXX")" || blind "mktemp failed"
trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/config" "$T/carriers/full"
printf 'full\n' > "$T/CLAUDE.md"; cp "$T/CLAUDE.md" "$T/carriers/full/CLAUDE.full.md"
printf 'CLAUDE.md\tfull\tcarriers/full/CLAUDE.full.md\n' > "$T/config/carrier_forms.tsv"
carrier_body "$T" CLAUDE.md >/dev/null 2>&1 || blind "control needle: a correct full row did not resolve"
printf 'thin\n' > "$T/CLAUDE.md"
carrier_body "$T" CLAUDE.md >/dev/null 2>&1 && blind "control needle: a full row with a different file resolved (form disagreement invisible)"
sed -i 's/\tfull\t/\tcore\t/' "$T/config/carrier_forms.tsv"
[ "$(carrier_body "$T" CLAUDE.md 2>/dev/null)" = "$T/carriers/full/CLAUDE.full.md" ] || blind "control needle: a core row did not return the full text"
rm "$T/carriers/full/CLAUDE.full.md"
carrier_body "$T" CLAUDE.md >/dev/null 2>&1 && blind "control needle: a missing target resolved"
pass "C0 control needle: good tree resolves, three bad trees are refused"

CFG="$ROOT/config/carrier_forms.tsv"
[ -r "$CFG" ] || blind "$CFG is absent or unreadable (an absent declaration is not 'nothing to check')"
CARRIERS="CLAUDE.md AGENTS.md GEMINI.md QWEN.md"

# C1 exactly one row per carrier, and no other row
rows="$(awk -F'\t' '$0!~/^#/ && NF>0 && $1!=""' "$CFG")"
extra="$(printf '%s\n' "$rows" | awk -F'\t' '$1!="CLAUDE.md"&&$1!="AGENTS.md"&&$1!="GEMINI.md"&&$1!="QWEN.md"{print $1}')"
bad=0
for c in $CARRIERS; do
  n="$(printf '%s\n' "$rows" | awk -F'\t' -v k="$c" '$1==k{n++} END{print n+0}')"
  [ "$n" -eq 1 ] || { fail "C1 $c has $n rows (need exactly 1)"; bad=1; }
done
[ -z "$extra" ] || { fail "C1 rows for unknown carriers: $(printf '%s' "$extra" | tr '\n' ' ')"; bad=1; }
[ "$bad" -eq 0 ] && pass "C1 one row per carrier, no extras"

# C2 every carrier resolves and its form agrees with its file
forms=""
for c in $CARRIERS; do
  if p="$(carrier_body "$ROOT" "$c" 2>"$T/err")"; then
    f="$(awk -F'\t' -v k="$c" '$0!~/^#/ && $1==k{print $2}' "$CFG")"
    forms="$forms $f"
    pass "C2 $c form=$f full text at ${p#"$ROOT"/}"
    if [ "$f" = cards ]; then
      sz="$(wc -c < "$ROOT/$c")"
      [ "$sz" -le 210000 ] && pass "C3 $c cards carrier is $sz B (limit 210000)" || fail "C3 $c cards carrier is $sz B, over the 210000 B limit"
    fi
  else
    fail "C2 $c: $(cat "$T/err")"
  fi
done

# C4 lockstep (§11.4.157 as amended): all full or none full
nfull="$(printf '%s\n' $forms | grep -c '^full$' || true)"
ntot="$(printf '%s\n' $forms | grep -c . || true)"
if [ "$ntot" -eq 4 ]; then
  if [ "$nfull" -eq 0 ] || [ "$nfull" -eq 4 ]; then pass "C4 lockstep: $nfull of 4 carriers are full (all or none)"
  else fail "C4 lockstep broken: $nfull of 4 carriers are full; the first move away from full, and any return, covers all four"; fi
fi

if [ "$nfail" -eq 0 ]; then echo "✅ $GATE: PASS"; exit 0; fi
echo "❌ $GATE: FAIL — $nfail check(s) failed"; exit 1
