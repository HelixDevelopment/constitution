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
#           duplicate row, an unknown form, a declared path that is not the carrier's own
#           carriers/full/<STEM>.full.md, a target that is not a regular file whose symlink
#           resolution stays under the root, or a declared form that disagrees with the file
#           (full: the carrier file differs from the full text; core/cards: it equals it).
#           `--check <root>` (or carrier_forms_check): 0 when every carrier resolves or the tree
#           has no declaration, 2 with the first reason on stderr otherwise.
# Rules   : no carrier_forms.tsv and no carriers/full directory = a tree that has not adopted
#           WP5a: the root file is returned. carriers/full without a declaration is an error. A name that is not one of the four carriers is returned unchanged
#           (Constitution.md is not a carrier). Never guesses a path (§11.4.6).
# Side-effects: none (read-only).
# Deps    : bash, cmp, awk, readlink.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md, §11.4.35, §11.4.157,
#             §11.4.201, docs/scripts/carrier_body.md.
# Classification: universal (§11.4.17).

carrier_body() {
  local root="$1" name="$2" cfg tgt form rel n stem rr rp
  case "$name" in
    CLAUDE.md|AGENTS.md|GEMINI.md|QWEN.md) ;;
    *) printf '%s\n' "$root/$name"; return 0 ;;
  esac
  cfg="$root/config/carrier_forms.tsv"
  if [ ! -e "$cfg" ]; then
    if [ -d "$root/carriers/full" ]; then echo "carrier_body: $root/carriers/full exists but $cfg is absent (a deleted declaration must not read as an unadopted tree)" >&2; return 2; fi
    printf '%s\n' "$root/$name"; return 0
  fi
  [ -r "$cfg" ] || { echo "carrier_body: $cfg unreadable" >&2; return 2; }
  n="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {c++} END{print c+0}' "$cfg")"
  [ "$n" -ge 1 ] || { echo "carrier_body: no row for $name in $cfg" >&2; return 2; }
  [ "$n" -le 1 ] || { echo "carrier_body: duplicate row for $name in $cfg" >&2; return 2; }
  form="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {print $2}' "$cfg")"
  rel="$(awk -F'\t' -v k="$name" '$0!~/^#/ && $1==k {print $3}' "$cfg")"
  case "$form" in full|core|cards) ;; *) echo "carrier_body: unknown form '$form' for $name" >&2; return 2 ;; esac
  stem="${name%.md}"
  [ "$rel" = "carriers/full/$stem.full.md" ] || { echo "carrier_body: full-text path '$rel' for $name is not the carrier's own full text carriers/full/$stem.full.md" >&2; return 2; }
  tgt="$root/$rel"
  [ -f "$tgt" ] || { echo "carrier_body: target $tgt for $name is missing (or a dangling link)" >&2; return 2; }
  rr="$(readlink -f -- "$root")"; rp="$(readlink -f -- "$tgt")"
  case "$rp" in "$rr"/*) ;; *) echo "carrier_body: target $tgt for $name leaves the root (resolves to $rp)" >&2; return 2 ;; esac
  [ -f "$root/$name" ] || { echo "carrier_body: carrier file $root/$name is missing" >&2; return 2; }
  if [ "$form" = full ]; then
    cmp -s "$root/$name" "$tgt" || { echo "carrier_body: $name is declared full but differs from its full text $rel (form and file disagree)" >&2; return 2; }
    printf '%s\n' "$root/$name"
  else
    if cmp -s "$root/$name" "$tgt"; then echo "carrier_body: $name is declared $form but equals its full text (form and file disagree)" >&2; return 2; fi
    printf '%s\n' "$tgt"
  fi
}

# Every carrier of a tree that has a declaration must resolve. 0 = all resolve, or the tree has
# no carrier_forms.tsv (it has not adopted WP5a); 2 = at least one does not (reason on stderr).
carrier_forms_check() {
  local root="$1" c rc=0
  if [ ! -e "$root/config/carrier_forms.tsv" ]; then
    [ ! -d "$root/carriers/full" ] || { echo "carrier_forms_check: $root/carriers/full exists but config/carrier_forms.tsv is absent" >&2; return 2; }
    return 0
  fi
  for c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do
    carrier_body "$root" "$c" >/dev/null || rc=2
  done
  return "$rc"
}

# Gate helper: print the path to READ for a carrier. On error print a path that does not
# exist (so the gate's own missing-file check fails loudly) and say why on stderr.
cbp() {
  local out
  if out="$(carrier_body "$1" "$2")"; then printf '%s\n' "$out"; else printf '%s\n' "$1/__CARRIER_BODY_ERROR__/$2"; fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  if [ "${1:-}" = --check ] && [ $# -eq 2 ]; then carrier_forms_check "$2"; exit $?; fi
  [ $# -eq 2 ] || { echo "usage: carrier_body.sh <root> <name> | carrier_body.sh --check <root>" >&2; exit 2; }
  carrier_body "$1" "$2"; exit $?
fi
