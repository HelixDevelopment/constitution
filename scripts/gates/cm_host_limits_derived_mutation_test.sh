#!/usr/bin/env bash
# cm_host_limits_derived_mutation_test.sh — paired §1.1 test for CM-HOST-LIMITS-DERIVED.
# Builds fixture git repositories in a mktemp sandbox and runs the gate (a COPY of gate + scanner) against them.
# Every fixture carries the corpus control needle line (scripts/control.sh) unless the case removes it.
#   G1  golden-FALSE  derived / override / annotated / comment-carrier lines, empty baseline        -> PASS (0)
#   G2  golden-TRUE   a new `timeout 30 ...` literal                                                -> FAIL (1), named
#   G3  baselined     the same literal listed once in the multiset baseline                         -> PASS (0)
#   G4  no reason     `sleep 5 # host-limit: constant` (annotation without a reason)                 -> FAIL (1)
#   G5  BLIND         empty corpus -> 2; missing baseline -> 2
#   G6  F6 bypass     trailing `# nproc` token                                                       -> FAIL (1)
#   G7  F6 bypass     unrelated `${_z:-}` on the line                                                -> FAIL (1)
#   G8  F6 bypass     annotation inside a string                                                     -> FAIL (1)
#   G9  F6 bypass     one-word annotation reason                                                     -> FAIL (1)
#   G10 F9 bypass     `*) timeout 30 x ;;` case arm                                                  -> FAIL (1)
#   G11 F7 copies     3 identical copies, baseline allows 1                                          -> FAIL (1)
#   G12 F7 stale      baseline row whose literal is gone                                             -> FAIL (1)
#   G13 F7 growth     baseline grew vs --base-ref (new literal + new row)                            -> FAIL (1)
#   G14 RM7           same path, a DIFFERENT literal than the baselined one                          -> FAIL (1)
#   G15 F8 control    corpus control needle absent                                                   -> BLIND (2)
#   G16 F8 unreadable a walked file cannot be read                                                   -> BLIND (2)
#   G17 F10           baseline not UTF-8                                                             -> BLIND (2)
#   G18 F10 usage     unknown option                                                                 -> 64
#   G19 r2 F-C        a literal followed by `; nproc >/dev/null` (token in ANOTHER statement)       -> FAIL (1)
#   G20 r2 F-C        `n=$(nproc); JOBS=$((n / 2))` (derived variable used by the literal's statement) -> PASS (0)
#   G21 r3 R3-C       a literal followed by `& nproc >/dev/null` (token after a background `&`)        -> FAIL (1)
#   G22 r3 R3-C       `x=$(nproc); <literal> -x` (derived name only inside an option word)            -> FAIL (1)
#   G23 r3 R3-C       `<literal> "nproc is the tool"` (token only in plain string text)               -> FAIL (1)
#   G24 r3 R3-C       `<literal> | grep nproc` (token after a pipe)                                    -> FAIL (1)
#   G25 r3 R3-C       `JOBS=$( { nproc || echo 4; } )` (the match starts in the enclosing statement)  -> PASS (0)
#   G26 r4 RV-S1      `<literal> 'nproc is not called here'` (token only in single-quoted text)        -> FAIL (1)
#   G27 r4 RV-S2      `JOBS=$((n / 2)); n=$(nproc)` (variable assigned in a LATER statement)           -> FAIL (1)
#   G28 r4 F-B        `( n=$(nproc); <literal> )` (statement list inside a ( ) group)                  -> FAIL (1)
#   G29 r4 F-B        a derived mem-fraction hit and a literal on ONE line (every match is reported)   -> FAIL (1)
#   G30 r4 F-B        the closing line of a multi-line "string" followed by a literal                  -> FAIL (1)
#   G31 r4 F-B        a heredoc body with an apostrophe, then `<literal> $(nproc)` (no quote carried)  -> PASS (0)
#   G32 r4 F-B        `n=$(nproc); ( JOBS=$((n / 2)) )` (a variable of the enclosing list derives)     -> PASS (0)
# Then each mutation of the scanner copy MUST turn at least one case wrong (killed), and a gate that trusts an exit
# code without a VERDICT line is caught with a crashing stub scanner.
# Usage: bash scripts/gates/cm_host_limits_derived_mutation_test.sh     Exit: 0 all pass and all killed, 1 otherwise.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'chmod -R u+rwX "${sb:?}" 2>/dev/null; rm -rf "${sb:?}"' EXIT
ctl='# host-limit-control-needle: timeout 7 (corpus walk control)'
gc() { local d="$1"; shift; git -C "$d" -c user.email=t@t -c user.name=t "$@"; }
mkfix() { # mkfix <dir> <file-content> [no-control]
  mkdir -p "$1/scripts"; printf '%s\n' "$2" > "$1/scripts/a.sh"
  [ "${3:-}" = no-control ] || printf '%s\n' "$ctl" > "$1/scripts/control.sh"
  git -C "$1" init -q && gc "$1" add -A && gc "$1" commit -qm f
}
clean='#!/bin/sh
J=$(( $(nproc) / 2 ))
T="${X_TIMEOUT:-30}"
# a comment that mentions timeout 30 is a carrier, not a literal
sleep 5  # host-limit: constant poll interval of the external protocol'  # host-limit: test-fixture gate fixture text (string content, r5 carry)
tl="time""out 30 curl -s http://example.invalid"   # assembled so this SOURCE line is not itself a literal
t2="time""out 45 curl -s http://example.invalid"
mkfix "$sb/f1" "$clean"
mkfix "$sb/f2" "$clean
$tl"
mkfix "$sb/f4" "$clean
sleep 5  # host-limit: constant"
mkdir -p "$sb/f5"; git -C "$sb/f5" init -q
mkfix "$sb/f6" "$clean
$tl  # nproc"
mkfix "$sb/f7" "$clean
$tl \"\${_z:-}\""
mkfix "$sb/f8" "$clean
echo \"# host-limit: constant two words\"; $tl"
mkfix "$sb/f9" "$clean
$tl  # host-limit: constant x"
mkfix "$sb/f10" "$clean
case x in
  *) $tl ;;
esac"
mkfix "$sb/f11" "$clean
$tl
$tl
$tl"
mkfix "$sb/f14" "$clean
$t2"
mkfix "$sb/f17" "$clean
$tl; nproc >/dev/null"
fx18='n=$(nproc); JOBS=$((n / 2))'   # host-limit: test-fixture G20 fixture text
fx23='JOBS=$( { nproc || echo 4; } )'   # host-limit: test-fixture G25 fixture text
fx26="$tl 'nproc is not called here'"
fx27='JOBS=$((n / 2)); n=$(nproc)'   # host-limit: test-fixture G27 fixture text
fx28="( n=\$(nproc); $tl )"
fx29="MEM_PCT=\$(( total_kb * 6""0 / 100 )); $tl"
fx30="x=\"first part
nproc\"; $tl"
fx31="cat <<EOF
it's text
EOF
$tl \$(nproc)"
fx32='n=$(nproc); ( JOBS=$((n / 2)) )'   # host-limit: test-fixture G32 fixture text
mkfix "$sb/f18" "$clean
$fx18"
mkfix "$sb/f19" "$clean
$tl & nproc >/dev/null"
mkfix "$sb/f20" "$clean
x=\$(nproc); $tl -x"
mkfix "$sb/f21" "$clean
$tl \"nproc is the tool\""
mkfix "$sb/f22" "$clean
$tl | grep nproc"
mkfix "$sb/f23" "$clean
$fx23"
mkfix "$sb/f26" "$clean
$fx26"
mkfix "$sb/f27" "$clean
$fx27"
mkfix "$sb/f28" "$clean
$fx28"
mkfix "$sb/f29" "$clean
$fx29"
mkfix "$sb/f30" "$clean
$fx30"
mkfix "$sb/f31" "$clean
$fx31"
mkfix "$sb/f32" "$clean
$fx32"
mkfix "$sb/f15" "$clean" no-control
mkfix "$sb/f16" "$clean"; printf 'x\n' > "$sb/f16/scripts/z.sh"; gc "$sb/f16" add -A; gc "$sb/f16" commit -qm z; chmod 000 "$sb/f16/scripts/z.sh"
# G13: the base commit has an empty baseline; HEAD adds a literal AND a matching baseline row
mkfix "$sb/f13" "$clean"; mkdir -p "$sb/f13/config/host_limits"; : > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm base; base13="$(git -C "$sb/f13" rev-parse HEAD)"
printf '%s\n' "$clean" "$tl" > "$sb/f13/scripts/a.sh"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/f13/config/host_limits/baseline.tsv"
gc "$sb/f13" add -A; gc "$sb/f13" commit -qm grow
: > "$sb/empty.tsv"
printf 'scripts/a.sh\ttimeout\t%s\t1\n' "$tl" > "$sb/base3.tsv"
printf '\377\376 not utf8\n' > "$sb/bad.tsv"
mkgate() { # mkgate <dir>
  mkdir -p "$1/scripts/gates" "$1/scripts/host_limits"
  cp "$src/scripts/gates/cm_host_limits_derived.sh" "$1/scripts/gates/"
  cp "$src/scripts/host_limits/scan_host_literals.py" "$1/scripts/host_limits/"
}
run_cases() { # run_cases <gate-dir> -> exit codes of G1..G32 (G5 has two)
  local g="$1/scripts/gates/cm_host_limits_derived.sh" o=""
  r() { bash "$g" --no-base-ref "$@" >/dev/null 2>&1; o="$o $?"; }
  r --root "$sb/f1" --baseline "$sb/empty.tsv"
  bash "$g" --no-base-ref --root "$sb/f2" --baseline "$sb/empty.tsv" > "$sb/g2.out" 2>&1; o="$o $?"
  r --root "$sb/f2" --baseline "$sb/base3.tsv"
  r --root "$sb/f4" --baseline "$sb/empty.tsv"
  # the BLIND cases also name their reason (each guard is checked on its own, not masked by a later one)
  bash "$g" --no-base-ref --root "$sb/f5" --baseline "$sb/empty.tsv" > "$sb/g5.out" 2>&1; o="$o $?"; grep -q 'empty corpus' "$sb/g5.out" && o="${o}e"
  r --root "$sb/f1" --baseline "$sb/nonexistent.tsv"
  r --root "$sb/f6" --baseline "$sb/empty.tsv"
  r --root "$sb/f7" --baseline "$sb/empty.tsv"
  r --root "$sb/f8" --baseline "$sb/empty.tsv"
  r --root "$sb/f9" --baseline "$sb/empty.tsv"
  r --root "$sb/f10" --baseline "$sb/empty.tsv"
  r --root "$sb/f11" --baseline "$sb/base3.tsv"
  r --root "$sb/f1" --baseline "$sb/base3.tsv"
  bash "$g" --root "$sb/f13" --base-ref "$base13" >/dev/null 2>&1; o="$o $?"
  r --root "$sb/f14" --baseline "$sb/base3.tsv"
  r --root "$sb/f15" --baseline "$sb/empty.tsv"
  r --root "$sb/f16" --baseline "$sb/empty.tsv"
  bash "$g" --no-base-ref --root "$sb/f1" --baseline "$sb/bad.tsv" > "$sb/g17.out" 2>&1; o="$o $?"; grep -q 'baseline unreadable' "$sb/g17.out" && o="${o}u"
  r --root "$sb/f1" --bogus-option
  r --root "$sb/f17" --baseline "$sb/empty.tsv"
  r --root "$sb/f18" --baseline "$sb/empty.tsv"
  r --root "$sb/f19" --baseline "$sb/empty.tsv"
  r --root "$sb/f20" --baseline "$sb/empty.tsv"
  r --root "$sb/f21" --baseline "$sb/empty.tsv"
  r --root "$sb/f22" --baseline "$sb/empty.tsv"
  r --root "$sb/f23" --baseline "$sb/empty.tsv"
  for c in 26 27 28 29 30 31 32; do r --root "$sb/f$c" --baseline "$sb/empty.tsv"; done
  printf '%s' "${o# }"
}
want="0 1 0 1 2e 2 1 1 1 1 1 1 1 1 1 2 2 2u 64 1 0 1 1 1 1 0 1 1 1 1 1 0 0"
mkgate "$sb/gold"; got="$(run_cases "$sb/gold")"
fail=0
if [ "$got" = "$want" ] && grep -q 'NEW-LITERAL.*scripts/a.sh:6.*timeout' "$sb/g2.out"; then echo "GOLD  cases=$got (want $want), G2 names the line"
else echo "GOLD FAILED: cases=$got"; echo "             want=$want"; cat "$sb/g2.out"; fail=1; fi
# G13 control: the same grown tree passes WITHOUT --base-ref, so the FAIL above is the growth check and nothing else
bash "$sb/gold/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f13" >/dev/null 2>&1; c13=$?
if [ "$c13" -eq 0 ]; then echo "G13 control: grown tree passes without --base-ref"; else echo "G13 control FAILED ($c13)"; fail=1; fi
muts=(
  "gate ignores new literals|s#        if n > base.get(k, 0):#        if False:#"
  "comments counted as code|s#        is_comment = pure_comment or#        is_comment = False and#"
  "annotation reason not required|s#return a if len(reason.split()) >= 2 else None#return a#"
  "override detection dropped|s#            elif literal_in_override(code, m):#            elif False:#"
  "empty corpus reads as clean|s#    if not files:#    if False:#"
  "trailing annotation masks next line|s#        prev_comment = comment if pure_comment else \"\"#        prev_comment = comment#"
  "F6 derived token read from the whole line|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif DERIVED.search(line):#"
  "r2 F-C derived token read from the whole code part|s#            elif derived_near(nostr, m, seps, ariths, frames):#            elif DERIVED.search(nostr):#"
  "r2 F-C derived variable not tracked|s#                derived_vars.update(_assigned_here(nostr, x0, x1, frames, g))#                pass#"
  "r2 F-C shell statements not split|s#^SHELL_SEPS = (.*#SHELL_SEPS = ()#"
  "r2 F-C Python statements not split|s#^STMT_SEP = re.compile(.*#STMT_SEP = re.compile(r\"(?!x)x\")#"
  "r3 SM1 a single pipe is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"\\&\")#"
  "r3 SM2 derived variable matched as a substring|s#^def uses_var(seg: str, v: str, base: int, ariths) -> bool:#&\\n    return v in seg#"
  "r3 R3-C background & is not a separator|s#^SHELL_SEPS = (.*#SHELL_SEPS = (\"\\&\\&\", \"||\", \"|\\&\", \";\", \"|\")#"
  "r3 R3-C plain double-quoted text kept|s#^                out.append(\" \"); i += 1\$#                out.append(ch); i += 1#"
  "r3 R3-C separators split inside \${ } (a non-statement frame)|s#        if not stack or top in STMT_FRAMES:.*#        if True:#"
  "r3 R3-C redirection & splits a statement|s#            redirect = sep in .*#            redirect = False#"
  "r3 R3-C bare name outside arithmetic is a use|s#        if any(a0 <= p < a1 for a0, a1 in ariths):#        if True:#"
  "r4 RV-S1 single-quoted text kept as code|s#^                out.append(\" \")\$#                out.append(ch)#"
  "r4 RV-S2 a derived variable from a LATER statement counts|s#            if x1 <= lim and DERIVED.search(nostr\[x0:x1\]):#            if DERIVED.search(nostr[x0:x1]):#"
  "r4 F-B a ( ) / \$( ) body is not its own statement list|s#        if not stack or top in STMT_FRAMES:.*#        if not stack:#"
  "r4 RV-S7 a subshell assignment escapes|s#        if k != f and k > 0 and b0 <= h0 and h1 <= b1:#        if False:#"
  "r4 F-B one hit per line|s#                dk = (\"n\", .*#                dk = (\"line\",)#"
  "r4 F-B one match per kind|s#            for m in rx.finditer(line):#            for m in list(rx.finditer(line))[:1]:#"
  "r4 F-B quote state not carried|s#            carry = carry_out if carries else None#            carry = None#"
  "r4 F-B heredoc body carries quotes|s#        body = bool(heredocs)#        body = False#"
  "r4 F-B match start in an enclosing list ignored|s#    return f_start != f_pos and _derived_at.*#    return False#"
  "F6 override anywhere on the line|s#    return any(sp.start() <= pos < sp.end() for sp in OVERRIDE_SPAN.finditer(code))#    return bool(OVERRIDE_SPAN.search(code))#"
  "F6 annotation read from the whole line|s#            ann = annotation(comment) or annotation(prev_comment)#            ann = annotation(line) or annotation(prev_comment)#"
  "F9 leading star is a comment|s#        pure_comment = not code.strip()#        pure_comment = not code.strip() or s.startswith(\"*\")#"
  "F7 baseline as a set|s#        if n > base.get(k, 0):#        if k not in base:#"
  "F7 stale rows ignored|s#        if cur.get(k, 0) < n:#        if False:#"
  "F7 base-ref growth ignored|s#                if n > old.get(k, 0):#                if False:#"
  "RM7 baseline matched by path only|s#^    return f\"{h\['path'\]}.*#    return h['path']#"
  "F8 control needle not required|s#    if not any(CONTROL in h\[\"text\"\] for h in hits):#    if False:#"
  "F8 unreadable file skipped|s#    if unreadable:#    if False:#"
  "F10 baseline decode error is a crash|s#    except (OSError, UnicodeDecodeError, ValueError) as e:#    except OSError as e:#"
)
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"; d="$sb/m$RANDOM$RANDOM"
  mkgate "$d"; sed -i "$expr" "$d/scripts/host_limits/scan_host_literals.py"
  if cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d")"
  if [ "$g" = "$want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name"; fi
done
# F10 at the gate: a scanner that crashes with exit 1 and NO VERDICT line must read as BLIND (2), never FAIL (1)
d="$sb/crash"; mkgate "$d"; printf 'import sys\nsys.exit(1)\n' > "$d/scripts/host_limits/scan_host_literals.py"
bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; cr=$?
if [ "$cr" -eq 2 ]; then echo "F10 gate: crashing scanner without VERDICT -> BLIND"; else echo "F10 gate FAILED: exit $cr"; fail=1; fi
sed -i 's#  1:FAIL) exit 1 ;;#  1:*) exit 1 ;;#' "$d/scripts/gates/cm_host_limits_derived.sh"
bash "$d/scripts/gates/cm_host_limits_derived.sh" --no-base-ref --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; cr=$?
if [ "$cr" -eq 2 ]; then echo "SURVIVED gate trusts exit code without VERDICT"; fail=1; else echo "KILLED   gate trusts exit code without VERDICT"; fi
[ "$fail" -eq 0 ] && echo "CM-HOST-LIMITS-DERIVED mutation test: PASS" || echo "CM-HOST-LIMITS-DERIVED mutation test: FAIL"
exit "$fail"
