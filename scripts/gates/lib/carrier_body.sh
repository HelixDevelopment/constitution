#!/usr/bin/env bash
# scripts/gates/lib/carrier_body.sh
#
# Purpose : the ONE function that tells a gate which file holds a governance carrier's FULL
#           text (context-efficiency WP5a, plan section 2.6). A carrier (CLAUDE.md, AGENTS.md,
#           GEMINI.md, QWEN.md) may be a generated thin file (form core or cards) whose full
#           text lives at a declared path; gates must read the full text, never the thin file.
#           While a carrier is declared `full`, its root file IS the full text and is returned.
# Usage   : source it and call `carrier_body <root> <name>`, or run it:
#           bash scripts/gates/lib/carrier_body.sh <root> <name>
# Inputs  : <root>/config/carrier_forms.tsv — TAB rows: carrier name, form (full|core|cards),
#           repository-relative path of the full text. <name> is one of the four carrier names.
# Outputs : stdout: the path of the file holding the carrier's full text.
# Exit    : 0 path printed | 2 error, nothing printed on stdout, reason on stderr: no row, a
#           duplicate row, an unknown form, a declared path that is absolute or leaves the root,
#           a missing target, or a declared form that disagrees with the file (full: the carrier
#           file differs from the full text; core/cards: it equals the full text).
# Rules   : no carrier_forms.tsv at all = a tree that has not adopted WP5a: the root file is
#           returned. A name that is not one of the four carriers is returned unchanged
#           (Constitution.md is not a carrier). Never guesses a path (§11.4.6).
# Side-effects: none (read-only).
# Deps    : bash, cmp, awk.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md, §11.4.35, §11.4.157,
#             §11.4.201, docs/scripts/carrier_body.md.
# Classification: universal (§11.4.17).

carrier_body() {
  local root="$1" name="$2" cfg tgt form rel n
  case "$name" in
    CLAUDE.md|AGENTS.md|GEMINI.md|QWEN.md) ;;
    *) printf '%s\n' "$root/$name"; return 0 ;;
  esac
  cfg="$root/config/carrier_forms.tsv"
  if [ ! -e "$cfg" ]; then printf '%s\n' "$root/$name"; return 0; fi
  [ -r "$cfg" ] || { echo "carrier_body: $cfg unreadable" >&2; return 2; }
  n="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {c++} END{print c+0}' "$cfg")"
  [ "$n" -ge 1 ] || { echo "carrier_body: no row for $name in $cfg" >&2; return 2; }
  [ "$n" -le 1 ] || { echo "carrier_body: duplicate row for $name in $cfg" >&2; return 2; }
  form="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {print $2}' "$cfg")"
  rel="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {print $3}' "$cfg")"
  case "$form" in full|core|cards) ;; *) echo "carrier_body: unknown form '$form' for $name" >&2; return 2 ;; esac
  case "$rel" in
    ''|/*|..|../*|*/..|*/../*) echo "carrier_body: full-text path '$rel' for $name is empty, absolute or outside the root" >&2; return 2 ;;
  esac
  tgt="$root/$rel"
  [ -f "$tgt" ] || { echo "carrier_body: target $tgt for $name is missing (or a dangling link)" >&2; return 2; }
  [ -f "$root/$name" ] || { echo "carrier_body: carrier file $root/$name is missing" >&2; return 2; }
  if [ "$form" = full ]; then
    cmp -s "$root/$name" "$tgt" || { echo "carrier_body: $name is declared full but differs from its full text $rel (form and file disagree)" >&2; return 2; }
    printf '%s\n' "$root/$name"
  else
    if cmp -s "$root/$name" "$tgt"; then echo "carrier_body: $name is declared $form but equals its full text (form and file disagree)" >&2; return 2; fi
    printf '%s\n' "$tgt"
  fi
}

# Gate helper: print the path to READ for a carrier. On error print a path that does not
# exist (so the gate's own missing-file check fails loudly) and say why on stderr.
cbp() {
  local out
  if out="$(carrier_body "$1" "$2")"; then printf '%s\n' "$out"; else printf '%s\n' "$1/__CARRIER_BODY_ERROR__/$2"; fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  [ $# -eq 2 ] || { echo "usage: carrier_body.sh <root> <name>" >&2; exit 2; }
  carrier_body "$1" "$2"; exit $?
fi
