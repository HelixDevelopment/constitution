#!/usr/bin/env bash
# cm_host_limits_derived_mutation_test.sh — paired §1.1 test for CM-HOST-LIMITS-DERIVED.
# Builds fixture git repositories in a mktemp sandbox and runs the gate (a COPY of gate + scanner) against them:
#   G1 golden-FALSE  derived / override / annotated / comment-carrier lines, empty baseline        -> PASS (0)
#   G2 golden-TRUE   a new `timeout 30 ...` literal                                                -> FAIL (1), named
#   G3 baselined     the same literal listed in the baseline                                       -> PASS (0)
#   G4 no reason     `sleep 5 # host-limit: constant` (annotation without a reason)                 -> FAIL (1)
#   G5 BLIND         empty corpus -> 2; missing baseline -> 2
# Then each mutation of the scanner copy MUST turn at least one case wrong (killed).
# Usage: bash scripts/gates/cm_host_limits_derived_mutation_test.sh     Exit: 0 all pass and all killed, 1 otherwise.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'rm -rf "${sb:?}"' EXIT
mkfix() { # mkfix <dir> <file-content>
  mkdir -p "$1/scripts"; printf '%s\n' "$2" > "$1/scripts/a.sh"
  git -C "$1" init -q && git -C "$1" add -A && git -C "$1" -c user.email=t@t -c user.name=t commit -qm f
}
clean='#!/bin/sh
J=$(( $(nproc) / 2 ))
T="${X_TIMEOUT:-30}"
# a comment that mentions timeout 30 is a carrier, not a literal
sleep 5  # host-limit: constant poll interval of the external protocol'
mkfix "$sb/f1" "$clean"
tl="time""out 30 curl -s http://example.invalid"   # assembled so this SOURCE line is not itself a literal
mkfix "$sb/f2" "$clean
$tl"
mkfix "$sb/f4" "$clean
sleep 5  # host-limit: constant"
mkdir -p "$sb/f5"; git -C "$sb/f5" init -q
: > "$sb/empty.tsv"
printf 'scripts/a.sh\ttimeout\t%s\n' "$tl" > "$sb/base3.tsv"
mkgate() { # mkgate <dir>
  mkdir -p "$1/scripts/gates" "$1/scripts/host_limits"
  cp "$src/scripts/gates/cm_host_limits_derived.sh" "$1/scripts/gates/"
  cp "$src/scripts/host_limits/scan_host_literals.py" "$1/scripts/host_limits/"
}
run_cases() { # run_cases <gate-dir> -> prints "G1 G2 G3 G4 G5a G5b" exit codes
  local g="$1/scripts/gates/cm_host_limits_derived.sh" o=""
  bash "$g" --root "$sb/f1" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"
  bash "$g" --root "$sb/f2" --baseline "$sb/empty.tsv" > "$sb/g2.out" 2>&1; o="$o $?"
  bash "$g" --root "$sb/f2" --baseline "$sb/base3.tsv" >/dev/null 2>&1; o="$o $?"
  bash "$g" --root "$sb/f4" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"
  bash "$g" --root "$sb/f5" --baseline "$sb/empty.tsv" >/dev/null 2>&1; o="$o $?"
  bash "$g" --root "$sb/f1" --baseline "$sb/nonexistent.tsv" >/dev/null 2>&1; o="$o $?"
  printf '%s' "${o# }"
}
want="0 1 0 1 2 2"
mkgate "$sb/gold"; got="$(run_cases "$sb/gold")"
fail=0
if [ "$got" = "$want" ] && grep -q 'NEW-LITERAL.*scripts/a.sh:6.*timeout' "$sb/g2.out"; then echo "GOLD  cases=$got (want $want), G2 names the line"
else echo "GOLD FAILED: cases=$got want=$want"; cat "$sb/g2.out"; fail=1; fi
muts=(
  "gate ignores new literals|s#        if new:#        if False:#"
  "comments counted as code|s#is_comment = s.startswith#is_comment = False and s.startswith#"
  "annotation reason not required|s#if ann and (ann.group(2) or \"\").strip():#if ann:#"
  "override detection dropped|s#            elif OVERRIDE.search(line):#            elif False:#"
  "empty corpus reads as clean|s#    if not files:#    if False:#"
  "trailing annotation masks next line|s#if prev.startswith((\"\#\", \"//\")) else None#if True else None#"
)
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"; d="$sb/m$RANDOM"
  mkgate "$d"; sed -i "$expr" "$d/scripts/host_limits/scan_host_literals.py"
  if cmp -s "$src/scripts/host_limits/scan_host_literals.py" "$d/scripts/host_limits/scan_host_literals.py"; then echo "BROKEN   $name"; fail=1; continue; fi
  g="$(run_cases "$d")"
  if [ "$g" = "$want" ]; then echo "SURVIVED $name ($g)"; fail=1; else echo "KILLED   $name ($g)"; fi
done
[ "$fail" -eq 0 ] && echo "CM-HOST-LIMITS-DERIVED mutation test: PASS" || echo "CM-HOST-LIMITS-DERIVED mutation test: FAIL"
exit "$fail"
