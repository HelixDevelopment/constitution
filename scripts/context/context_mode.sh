#!/usr/bin/env bash
# scripts/context/context_mode.sh
#
# Purpose : set and report the context mode of one checkout (context-efficiency WP5b, plan section 2.5).
#           Modes: progressive (thin carriers + active router), dual (full carriers + router in shadow),
#           monolith (full carrier, router off). `status` reports the recorded mode and the carrier forms.
# Usage   : context_mode.sh status|progressive|dual|monolith [--root DIR]
#           env HELIX_CONSTITUTION_MODE is read as an input: for `status` it is compared with the recorded
#           mode; a value outside {progressive,dual,monolith} is an error.
# Inputs  : <root>/config/carrier_forms.tsv (forms), <root>/scripts/context/router.py (the router, WP3).
# Outputs : one line per decision on stdout; a refusal's reason on stderr.
# Exit    : 0 done / reported | 1 refused: a precondition of the mode does not hold (progressive needs thin
#           carriers; progressive and dual need the router) | 2 usage or an unreadable input, nothing changed
#           3 the router (WP3) is not in this tree, so progressive and dual cannot be recorded honestly.
# Side-effects: records the mode in <git-dir>/helix-context-mode (one line, 0600; not tracked). `monolith` also
#           writes .claude/rules/helix-monolith.md (the line `HELIX-CTX MONOLITH`; with thin carriers also an
#           import of carriers/full/CLAUDE.full.md, which Claude Code loads at the next session start).
#           A running session cannot change mode (a hook cannot inject the full carrier).
# Deps    : bash, awk, git (optional: without it the record goes to <root>/.helix-context-mode).
# Honest boundary (§11.4.6): this tool RECORDS the mode and prepares the monolith rules file. Nothing reads
#           the record yet: the router (WP3) and the hooks (WP4, WP10) are later packages, so `progressive` and
#           `dual` are refused (exit 3) until router.py exists. Whether Claude Code follows an @import inside
#           .claude/rules is UNCONFIRMED here (a live test belongs to WP8).
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md, docs/scripts/context_mode.md, §11.4.201.
# Classification: universal (§11.4.17).
set -uo pipefail
PROG="context_mode.sh"
die() { printf '%s: %s\n' "$PROG" "$*" >&2; exit 2; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cmd="${1:-}"; [ $# -gt 0 ] && shift
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || die "--root needs a value"; ROOT="$(cd "$2" 2>/dev/null && pwd)" || die "root '$2' is not a directory"; shift 2 ;;
    *) die "unknown argument '$1'" ;;
  esac
done
case "$cmd" in status|progressive|dual|monolith) ;; *) die "usage: $PROG status|progressive|dual|monolith [--root DIR]" ;; esac
case "${HELIX_CONSTITUTION_MODE:-}" in ""|progressive|dual|monolith) ;; *) die "HELIX_CONSTITUTION_MODE='${HELIX_CONSTITUTION_MODE}' is not progressive, dual or monolith" ;; esac

CFG="$ROOT/config/carrier_forms.tsv"
[ -r "$CFG" ] || die "$CFG unreadable"
forms="$(awk -F'\t' '$0!~/^#/ && NF==3 {print $1"="$2}' "$CFG")" || die "cannot read $CFG"
nrows="$(printf '%s\n' "$forms" | grep -c .)"
[ "$nrows" -eq 4 ] || die "expected 4 carrier rows in $CFG, found $nrows"
nfull="$(printf '%s\n' "$forms" | grep -c '=full$')"
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  REC="$(cd "$ROOT" && cd "$(git rev-parse --git-dir)" && pwd)/helix-context-mode"
else
  REC="$ROOT/.helix-context-mode"
fi
recorded="$(head -n 1 "$REC" 2>/dev/null || true)"

if [ "$cmd" = status ]; then
  printf 'mode=%s\n' "${recorded:-none}"
  printf 'carriers_full=%s of 4\n' "$nfull"
  printf '%s\n' "$forms"
  [ -f "$ROOT/scripts/context/router.py" ] && echo "router=present" || echo "router=absent"
  if [ -n "${HELIX_CONSTITUTION_MODE:-}" ] && [ "${HELIX_CONSTITUTION_MODE}" != "${recorded:-}" ]; then
    echo "note: HELIX_CONSTITUTION_MODE=${HELIX_CONSTITUTION_MODE} differs from the recorded mode '${recorded:-none}'"
  fi
  exit 0
fi

if [ "$nfull" -ne 0 ] && [ "$nfull" -ne 4 ]; then die "carriers are partly full: refusing (§11.4.157 lockstep)"; fi
case "$cmd" in
  progressive|dual)
    [ -f "$ROOT/scripts/context/router.py" ] || { printf '%s: router.py is not in this tree (WP3 not landed): mode %s cannot be recorded honestly\n' "$PROG" "$cmd" >&2; exit 3; }
    if [ "$cmd" = progressive ] && [ "$nfull" -ne 0 ]; then
      printf '%s: progressive needs thin carriers; the carriers are full (flip with carrier_generate.py, WP9)\n' "$PROG" >&2; exit 1
    fi ;;
esac
if [ "$cmd" = monolith ]; then
  RULES="$ROOT/.claude/rules/helix-monolith.md"
  mkdir -p "$ROOT/.claude/rules" || die "cannot create .claude/rules"
  tmp="$(mktemp "$RULES.XXXXXX")" || die "mktemp failed"
  { printf 'HELIX-CTX MONOLITH\n'; if [ "$nfull" -eq 0 ]; then printf '\n@../../carriers/full/CLAUDE.full.md\n'; fi; } > "$tmp" || { rm -f -- "$tmp"; die "write failed"; }
  mv -f -- "$tmp" "$RULES" || { rm -f -- "$tmp"; die "rename failed"; }
else
  rm -f -- "$ROOT/.claude/rules/helix-monolith.md"
fi
umask 077
printf '%s\n' "$cmd" > "$REC.tmp" && mv -f -- "$REC.tmp" "$REC" || die "cannot record the mode in $REC"
printf 'mode=%s recorded in %s\n' "$cmd" "$REC"
