#!/usr/bin/env bash
# scan_username.sh <tree> — F6 evidence scan: how many files under <tree> contain the local username (the name is never printed: <U>).
# Control needles on the SAME instrument (grep -rIl over a directory): positive = a scratch copy with a file that carries the name
# must be found (1), plus an UPPER-CASE copy and a NUL-binary file (both must be found: the scan is case-insensitive and reads binary files, grep -ria), negative = a fabricated token must be found nowhere (0). The real count is only believed when both hold (§11.4.273).
set -uo pipefail
TREE="${1:?tree}"; U="$(id -un)"
S="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${S:?}"' EXIT
mkdir -p "$S/ctl"; printf 'path /home/%s/x\n' "$U" > "$S/ctl/needle.txt"
mkdir -p "$S/ctlu" "$S/ctlb"; printf 'path /HOME/%s/x\n' "$(printf '%s' "$U" | tr '[:lower:]' '[:upper:]')" > "$S/ctlu/needle.txt"
{ printf 'a\000b'; printf '%s' "$U"; printf '\000c\n'; } > "$S/ctlb/needle.bin"
pos="$(grep -rial -- "$U" "$S/ctl" | wc -l)"
posu="$(grep -rial -- "$U" "$S/ctlu" | wc -l)"
posb="$(grep -rial -- "$U" "$S/ctlb" | wc -l)"
neg="$(grep -rial -- "zzqq-no-such-user-$$" "$TREE" | wc -l)"
real="$(grep -rial -- "$U" "$TREE" | wc -l)"
files="$(find "$TREE" -type f | wc -l)"
echo "files scanned: $files"
echo "control needle, positive (the name in a scratch file; must be 1): $pos"
echo "control needle, positive upper-case (must be 1): $posu"
echo "control needle, positive NUL-binary (must be 1): $posb"
echo "control needle, negative (a fabricated token in the tree; must be 0): $neg"
echo "files under $TREE carrying the local username <U>: $real"
{ [ "$pos" = 1 ] && [ "$posu" = 1 ] && [ "$posb" = 1 ] && [ "$neg" = 0 ]; } || { echo "INSTRUMENT BLIND: the control needles failed; the count above means nothing"; exit 2; }
[ "$real" = 0 ] || { echo "FAIL: the username is still present in $real file(s)"; exit 1; }
echo "PASS: no file carries the username"
