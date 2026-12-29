#!/usr/bin/env bash
# print_compact_excerpts.sh — rebuild the compact carrier line of an excerpt-mode anchor from its canonical block and
# its selection rows in covenant_compact_excerpt_anchors.tsv, with the same program the propagation engine uses
# (lib/compact_excerpts.awk). Added 2026-12-08 (§11.4.305 second structural round, review finding F6), so that the
# carrier text is produced by a script and never typed by hand (§11.4.274).
#
# Usage:
#   print_compact_excerpts.sh <anchor>              print the rebuilt line to stdout
#   print_compact_excerpts.sh <anchor> --write      replace the compact line in CLAUDE.md, AGENTS.md, GEMINI.md and
#                                                   QWEN.md of this repository (each must hold exactly one line that
#                                                   starts with "**§<anchor> — ", or nothing is written)
#   print_compact_excerpts.sh --segments <anchor>   list the canonical sentences (number, paragraph, text) for review
# Exit: 0 done · 1 the selection is invalid (the reasons are printed) · 2 usage error, unreadable input, or a carrier
# without exactly one compact line.
# Side effects: --write rewrites the four carrier files in place (built in a temporary file, then copied over the
# carrier so its mode is kept; the temporary file is removed). Nothing
# else is written. The reviewed-digest lock refuses the new carrier text until a new digest is recorded.
set -euo pipefail
tmp=""; trap '[ -n "$tmp" ] && rm -f -- "${tmp:?}"' EXIT
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO="$(cd "$HERE/../.." && pwd -P)"
. "$HERE/lib/carrier_body.sh"
body_of() { carrier_body "$REPO" "$1" 2>/dev/null && return 0; echo "print_compact_excerpts: NOTE: no carrier body found for $1: using the root file $REPO/$1" >&2; printf '%s\n' "$REPO/$1"; }
AWKP="$HERE/lib/compact_excerpts.awk"
PACK="$HERE/covenant_compact_excerpt_anchors.tsv"
mode=print
if [ "${1:-}" = "--segments" ]; then mode=segments; shift; fi
anchor="${1:-}"; [ "${2:-}" = "--write" ] && mode=write
[[ "$anchor" =~ ^11\.4\.[0-9]+$ ]] || { echo "usage: $0 [--segments] <anchor 11.4.N> [--write]" >&2; exit 2; }
[ -r "$AWKP" ] && [ -r "$PACK" ] && [ -r "$REPO/Constitution.md" ] || { echo "unreadable input" >&2; exit 2; }
canon="$(awk -v a="### §${anchor} — " 'index($0,a)==1{f=1;print;next} f&&/^(### §|## )/{exit} f' "$REPO/Constitution.md")"
[ -n "$canon" ] || { echo "no canonical block for §${anchor}" >&2; exit 2; }
sel="$(awk -F'\t' -v a="$anchor" '$1==a{print $2"\t"$3"\t"$4}' "$PACK")"
if [ "$mode" = segments ]; then
    LC_ALL=C awk -v mode=segments -f "$AWKP" <(printf '%s\n' "$canon")
    exit 0
fi
[ -n "$sel" ] || { echo "no selection rows for §${anchor} in $PACK" >&2; exit 2; }
line="$(LC_ALL=C awk -v mode=print -v anchor="$anchor" -f "$AWKP" <(printf '%s\n' "$canon") <(printf '%s\n' "$sel"))"
case "$line" in
    "**§${anchor} — "*) ;;
    *) printf '%s\n' "$line" | sed -n 's/^VIOL /invalid selection: /p' >&2; exit 1 ;;
esac
if [ "$mode" = print ]; then printf '%s\n' "$line"; exit 0; fi
for c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do
    n="$(grep -c "^\*\*§${anchor//./\\.} — " "$(body_of "$c")" || true)"
    [ "$n" = 1 ] || { echo "$c: ${n} compact lines for §${anchor}, exactly one needed; nothing written" >&2; exit 2; }
done
for c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do
    tgt="$(body_of "$c")"
    tmp="$(mktemp "$REPO/.${c}.XXXXXX")"
    NEWLINE="$line" awk -v a="**§${anchor} — " 'index($0,a)==1{print ENVIRON["NEWLINE"]; next} {print}' "$tgt" > "$tmp"
    cat "$tmp" > "$tgt"   # keeps the carrier's mode and inode
    rm -f -- "${tmp:?}"; tmp=""
    echo "rewrote the §${anchor} compact line in $c"
done
