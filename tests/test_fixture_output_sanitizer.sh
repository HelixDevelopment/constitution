#!/usr/bin/env bash
# test_fixture_output_sanitizer.sh - the output filter of scripts/lib/fixture_contain.sh (`sanitize`) is byte-exact for EVERY byte value
#
# Purpose
#   The sandbox's output reaches the caller's terminal only through `sanitize` (tr -c '\t\n\040-\176' '?'). A byte that survives can be a
#   terminal control (ESC, BEL, CR line overwrite, the C1 controls 0x80-0x9F including the UTF-8 form of U+009B CSI). Review ds_s5 F5-3: the
#   earlier test checked ESC and BEL only and two reviewer mutants survived. This test feeds all 256 byte values (plus a UTF-8 U+009B, a
#   long run, and empty input) and compares the result with an expectation written here, byte by byte, and runs MUTANTS of the filter:
#   for each non-printable byte class one mutant lets exactly that byte through; plus the reviewer's MR5-3a (\r) and MR5-3b (\200-\377),
#   delete instead of replace, an off-by-one range at each end, a pass-through. Every mutant must change the output.
# What is proven, and what is not (section 11.4.6): the filter, run as `fixture_contain.sh sanitize`, on this host's tr(1) and C locale. That
#   the real `run` path pipes the sandbox output through it is observed by the live all-bytes leg of tests/test_fixture_containment_channels.sh.
# Usage: bash tests/test_fixture_output_sanitizer.sh   Exit codes: 0 pass, 1 fail, 2 setup failure.
# Dependencies: bash, python3, tr.
set -u -o pipefail
export LC_ALL=C
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
H="$(cd "${HERE:?}/.." && pwd)/scripts/lib/fixture_contain.sh"
[ -f "$H" ] || { echo "setup: $H missing"; exit 2; }
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
ko() { fail=$((fail + 1)); echo "FAIL $1"; }
D="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${D:?}"' EXIT
/usr/bin/python3 -I - "$D" <<'PY' || exit 2
import sys
d = sys.argv[1]
allb = bytes(range(256))
open(d + "/all.in", "wb").write(allb + b"tail\r\n")
open(d + "/all.exp", "wb").write(bytes((b if b in (9, 10) or 0x20 <= b <= 0x7E else 0x3F) for b in allb) + b"tail?\n")
open(d + "/csi.in", "wb").write(b"a\xc2\x9bb\x9bc\x1b[2Jd\rEND\n")
open(d + "/csi.exp", "wb").write(b"a??b?c?[2Jd?END\n")
open(d + "/empty.in", "wb").write(b""); open(d + "/empty.exp", "wb").write(b"")
open(d + "/long.in", "wb").write((b"\x1b" * 70000) + b"x"); open(d + "/long.exp", "wb").write((b"?" * 70000) + b"x")
PY
check() { # check <script> <label>: 0 when every case equals its expectation
    local s="$1" c bad=""
    for c in all csi empty long; do
        bash "$s" sanitize <"$D/$c.in" >"$D/$c.out" 2>/dev/null; cmp -s "$D/$c.out" "$D/$c.exp" || bad="$bad $c"
    done
    [ -z "$bad" ] || { echo "$bad"; return 1; }
}
if r="$(check "$H")"; then ok "sanitize: all 256 byte values, a UTF-8 U+009B, empty input and a 70001-byte run equal the expectation byte for byte"; else ko "sanitize differs from the expectation in:$r"; fi
mutant() { # mutant <name> <old> <new>
    cp "$H" "$D/m.sh" && /usr/bin/python3 -I -c '
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: print("anchor not exactly once: " + old[:70]); sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))' "$D/m.sh" "$2" "$3" >"$D/m.err" 2>&1 || { ko "mutant $1: anchor ($(cat "$D/m.err"))"; return; }
    if r="$(check "$D/m.sh")"; then ko "mutant $1 SURVIVED: the output is still the expectation"; else ok "mutant $1 is caught (differs in:$r)"; fi
}
T="tr -c '\\t\\n\\040-\\176' '?'"
mutant MR5-3a_cr "$T" "tr -c '\\t\\n\\r\\040-\\176' '?'"
mutant MR5-3b_high "$T" "tr -c '\\t\\n\\040-\\377' '?'"
for b in 000:NUL 007:BEL 010:BS 013:VT 014:FF 015:CR 033:ESC 177:DEL 200:0x80 233:C1_CSI_0x9b 302:UTF8_lead_0xc2 377:0xff; do
    mutant "allow_${b#*:}" "$T" "tr -c '\\t\\n\\040-\\176\\${b%%:*}' '?'"
done
mutant delete_instead_of_replace "$T" "tr -cd '\\t\\n\\040-\\176'"
mutant range_end_off_by_one "$T" "tr -c '\\t\\n\\040-\\177' '?'"
mutant range_start_off_by_one "$T" "tr -c '\\t\\n\\037-\\176' '?'"
mutant tab_dropped "$T" "tr -c '\\n\\040-\\176' '?'"
mutant newline_dropped "$T" "tr -c '\\t\\040-\\176' '?'"
mutant not_complemented "$T" "tr '\\t\\n\\040-\\176' '?'"
mutant passthrough "$T" "cat"
# equivalent mutant (documented, not a survivor): GNU tr is byte-oriented, so the locale (LC_ALL=C.UTF-8 instead of C) does not change this filter;
# the explicit LC_ALL=C in sanitize() is kept as defence in depth (a multibyte-aware tr would otherwise treat U+009B as one character)
cp "$H" "$D/m.sh" && sed -i 's/sanitize() { LC_ALL=C tr/sanitize() { LC_ALL=C.UTF-8 tr/' "$D/m.sh"
if check "$D/m.sh" >/dev/null; then ok "equivalent mutant (locale C.UTF-8): GNU tr is byte-oriented, the output is unchanged (defence in depth, not the barrier)"; else ko "locale mutant changes the output"; fi
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ] || exit 1
exit 0
