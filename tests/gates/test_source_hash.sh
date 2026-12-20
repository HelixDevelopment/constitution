#!/usr/bin/env bash
# test_source_hash.sh — scripts/workable-items/source_hash.sh: every build input is hashed, every verdict branch has an rc+text case.
# Review gm_s5 N2-R (history_effects.json, the second go:embed input, was not hashed) and SH-UNREAD (an unreadable input gave STALE rc 1
# with a digest over partial input). The class: EVERY go:embed path of the tree is hashed, derived from the directives, not listed.
#   E1  every file named by a //go:embed directive of the real tree changes the digest when edited (census >= 2, control needle)
#   E2  a NEW embed (file, glob, directory) is hashed the day it is added; a go.mod/go.sum/*.go edit changes it; a file under bin/ does not
#   E3  a pattern that matches nothing -> rc 2; a quoted pattern -> rc 2
#   U1  an unreadable input (print and --check) -> rc 2, never STALE
#   C1  --check: OK rc 0 / STALE rc 1 / missing or empty bin/.source.sha256 rc 2
# Usage: tests/gates/test_source_hash.sh   (SOURCE_HASH_SCRIPT=<path> tests a mutant copy; exit 0 all pass, 1 any fail)
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
script="${SOURCE_HASH_SCRIPT:-$repo/scripts/workable-items/source_hash.sh}"
src="$repo/scripts/workable-items"
[ -r "$script" ] || { echo "SETUP: $script unreadable" >&2; exit 2; }
root="$(mktemp -d)" || exit 2
cleanup() { [ -n "${root:-}" ] && case "$root" in /tmp/*|/mnt/*|/var/tmp/*|"${HOME:?}"/.cache/*) chmod -R u+rwX -- "${root:?}" 2>/dev/null; rm -rf -- "${root:?}";; esac; }
trap cleanup EXIT
fails=0; total=0
ck() { total=$((total + 1)); if [ "$2" = ok ]; then echo "PASS $1"; else echo "FAIL $1 — $3"; fails=$((fails + 1)); fi; }
# fresh copy of the tree (sources and embeds only; bin/ is not copied except the digest file)
mk() { local d="${root:?}/$1"; mkdir -p "$d/bin" && ( cd "$src" && find . -type f \( -name '*.go' -o -name go.mod -o -name go.sum -o -name '*.sql' -o -name '*.json' \) -not -path './bin/*' -print0 | cpio -0 -pdm --quiet "$d" ) 2>/dev/null || return 1
    cp "$script" "$d/source_hash.sh"; cp "$src/bin/.source.sha256" "$d/bin/.source.sha256"; printf '%s' "$d"; }
run() { ( cd "$1" && shift && bash ./source_hash.sh "$@" ) 2>"${root:?}/err"; }

t="$(mk base)" || { echo "SETUP: copy failed"; exit 2; }
d0="$(run "$t")"; rc=$?
[ "$rc" = 0 ] && [ "${#d0}" = 64 ] && ck D0 ok || ck D0 bad "rc=$rc digest='$d0'"
d1="$(run "$t")"; [ "$d0" = "$d1" ] && ck D0b ok || ck D0b bad "the digest is not deterministic"
# E1: the embed census (independent of the script: a plain grep) and one edit per embedded file
mapfile -t embeds < <(cd "$src" && grep -rhoE '^//go:embed [^ ]+' --include='*.go' . | awk '{print $2}' | sort -u)
[ "${#embeds[@]}" -ge 2 ] && ck E1-needle ok || ck E1-needle bad "fewer than 2 go:embed inputs found (${embeds[*]:-none}): the census instrument is blind"
for e in "${embeds[@]}"; do
    f="$(cd "$src" && find . -type f -name "$e" -not -path './bin/*' | head -1)"
    [ -n "$f" ] || { ck "E1-$e" bad "embedded file not found in the tree"; continue; }
    tt="$(mk "e1_$e")"; printf '\n/* edit */\n' >> "$tt/$f"
    dn="$(run "$tt")"; [ "$dn" != "$d0" ] && [ "${#dn}" = 64 ] && ck "E1-$e" ok || ck "E1-$e" bad "editing the embedded file $f did not change the digest"
done
# E2: new embeds of the three shapes, and the other inputs
t2="$(mk e2)"; mkdir -p "$t2/cmd/workable-items/tpl" "$t2/cmd/workable-items/data/sub"
printf 'package main\n\nimport _ "embed"\n\n//go:embed one.txt *.tpl\n//go:embed data\nvar x string\n' > "$t2/cmd/workable-items/zz_embed.go"
printf 'one\n' > "$t2/cmd/workable-items/one.txt"; printf 'a\n' > "$t2/cmd/workable-items/a.tpl"; printf 'b\n' > "$t2/cmd/workable-items/data/sub/b.txt"
d2="$(run "$t2")"; [ "$?" = 0 ] && [ "$d2" != "$d0" ] && ck E2-add ok || ck E2-add bad "adding embeds left the digest unchanged"
for f in cmd/workable-items/one.txt cmd/workable-items/a.tpl cmd/workable-items/data/sub/b.txt cmd/workable-items/zz_embed.go go.mod go.sum; do
    [ -e "$t2/$f" ] || printf 'x\n' > "$t2/$f"
    cp "$t2/$f" "$root/save" 2>/dev/null; printf '\n// edit\n' >> "$t2/$f"
    dn="$(run "$t2")"; [ "$dn" != "$d2" ] && ck "E2-edit-$f" ok || ck "E2-edit-$f" bad "an edit of $f did not change the digest"
    cp "$root/save" "$t2/$f"
done
mkdir -p "$t2/bin"; printf 'x' > "$t2/bin/workable-items"; dn="$(run "$t2")"; [ "$dn" = "$d2" ] && ck E2-bin-ignored ok || ck E2-bin-ignored bad "a file under bin/ changed the digest"
# E3: unresolvable directives
t3="$(mk e3)"; printf 'package main\n\n//go:embed nosuchfile.txt\nvar y string\n' > "$t3/cmd/workable-items/zz_none.go"
run "$t3" >/dev/null; rc=$?; { [ "$rc" = 2 ] && grep -q 'matches nothing' "${root:?}/err"; } && ck E3-nomatch ok || ck E3-nomatch bad "rc=$rc $(head -c 200 "${root:?}/err")"
t3b="$(mk e3b)"; printf 'package main\n\n//go:embed "a b.txt"\nvar y string\n' > "$t3b/cmd/workable-items/zz_q.go"
run "$t3b" >/dev/null; rc=$?; { [ "$rc" = 2 ] && grep -q 'quoted' "${root:?}/err"; } && ck E3-quoted ok || ck E3-quoted bad "rc=$rc $(head -c 200 "${root:?}/err")"
# U1: unreadable input (skipped when running as root, where chmod 000 does not hide a file)
if [ "$(id -u)" != 0 ]; then
    t4="$(mk u1)"; f="$(cd "$t4" && find . -name 'mutate.go' | head -1)"; chmod 000 "$t4/$f"
    run "$t4" >/dev/null; rc=$?; [ "$rc" = 2 ] && grep -q 'could not be read' "${root:?}/err" && ck U1-print ok || ck U1-print bad "rc=$rc $(head -c 200 "${root:?}/err")"
    run "$t4" --check >/dev/null; rc=$?; [ "$rc" = 2 ] && ck U1-check ok || ck U1-check bad "rc=$rc (STALE rc 1 over partial input is the defect)"
    chmod 644 "$t4/$f"
    t4b="$(mk u1b)"; g="$(cd "$t4b" && find . -name 'history_effects.json' | head -1)"; chmod 000 "$t4b/$g"
    run "$t4b" >/dev/null; rc=$?; [ "$rc" = 2 ] && ck U1-embed ok || ck U1-embed bad "an unreadable embed input gave rc=$rc"
    chmod 644 "$t4b/$g"
else echo "SKIP U1 (running as root: chmod 000 does not hide a file)"; fi
# M1: no scratch directory can be made -> rc 2 (never a digest, never a pass)
t6="$(mk m1)"; ( cd "$t6" && TMPDIR=/nonexistent/none bash ./source_hash.sh >/dev/null 2>&1 ); rc=$?; [ "$rc" = 2 ] && ck M1-mktemp ok || ck M1-mktemp bad "rc=$rc"
# C1: --check
t5="$(mk c1)"; ( cd "$t5" && bash ./source_hash.sh > bin/.source.sha256 )
out="$(run "$t5" --check)"; rc=$?; [ "$rc" = 0 ] && printf '%s' "$out" | grep -q '^OK ' && ck C1-ok ok || ck C1-ok bad "rc=$rc $out"
printf '\n/* x */\n' >> "$t5/cmd/workable-items/history_effects.json"
out="$(run "$t5" --check)"; rc=$?; [ "$rc" = 1 ] && printf '%s' "$out" | grep -q '^STALE ' && ck C1-stale-json ok || ck C1-stale-json bad "rc=$rc $out"
rm -f "$t5/bin/.source.sha256"; run "$t5" --check >/dev/null; rc=$?; [ "$rc" = 2 ] && ck C1-missing ok || ck C1-missing bad "rc=$rc"
: > "$t5/bin/.source.sha256"; run "$t5" --check >/dev/null; rc=$?; [ "$rc" = 2 ] && ck C1-empty ok || ck C1-empty bad "rc=$rc"
if [ "$fails" -eq 0 ]; then echo "RESULT: PASS (${total}/${total})"; exit 0; fi
echo "RESULT: FAIL ($fails of ${total})"; exit 1
