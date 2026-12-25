#!/usr/bin/env bash
# scripts/context/consumer_mode.sh
#
# Purpose : consumer tooling for the constitution import (context-efficiency WP12). A consumer project imports
#           `<constitution>/CLAUDE.md`. After the carriers are flipped to thin files, a plain submodule update
#           would give that consumer the thin text without the hooks that carry the rest. This script keeps a
#           consumer in one of two safe forms and refuses the unsafe one:
#             pinned   - the heading `## INHERITED FROM <rel>/CLAUDE.md` and the import
#                        `@<rel>/carriers/full/CLAUDE.full.md` (the full text; works before and after the flip)
#             thin     - the import `@<rel>/CLAUDE.md` (safe only while the hooks are registered, or while the
#                        constitution's carriers are still full)
# Usage   : consumer_mode.sh check    --root <project>
#           consumer_mode.sh pin-full --root <project>
#           consumer_mode.sh opt-in   --root <project> --live-evidence <file>
#           consumer_mode.sh undo     --root <project>
#           <rel> is `submodules/constitution` or the legacy `constitution`, whichever holds the checkout.
# Inputs  : <root>/CLAUDE.md (a regular file, never a symlink); <root>/<rel>/carriers/full/CLAUDE.full.md;
#           <root>/<rel>/config/carrier_forms.tsv (the form of CLAUDE.md: full | core | cards);
#           <root>/.claude/settings.json and settings.local.json (registered hooks, read with jq);
#           env HELIX_CTX_HOOK_MARKER (default `scripts/context/hooks/`): the text that marks a hook command as
#           this system's. Provisional until the hook registration of WP10 fixes its final name.
# Outputs : one line per decision on stdout; on a refusal the reason and the command that fixes it, on stderr.
# Exit    : 0 ok / done / unchanged | 1 the consumer is unsafe (check) or the operation was refused because a
#           precondition does not hold (opt-in, undo) | 2 usage or an error that changed nothing (also: nothing to
#           pin, ambiguous import, symlinked CLAUDE.md, full text missing) | 3 not applicable (no constitution under root)
# Side-effects: pin-full, opt-in and undo rewrite <root>/CLAUDE.md through a temporary file and a rename, keep its
#           mode, and keep every byte outside the swapped import line (CRLF, BOM, a missing final newline). Before
#           a write the original goes to <git-dir>/helix-consumer-mode/ with a manifest of hashes (mode 0700/0600);
#           `undo` restores exactly those bytes and refuses when the file changed after the operation. Nothing else
#           is written. No network. Never reads or writes the home directory.
# Deps    : bash, jq (for hook registration), sha256sum, stat, mktemp, git (optional: the backup lives under
#           the git directory, else under <root>/.helix-consumer-mode).
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12, R3-1), §11.4.35 (the heading the
#           gate cm_canonical_root_clarity requires), §11.4.157, §11.4.201, §11.4.224, §11.4.287,
#           docs/scripts/consumer_mode.md.
# Honest boundary (§11.4.6): the hook check looks for the marker text in registered SessionStart and PreToolUse
#           commands; it does not run a session. `opt-in` requires an evidence file that holds a line starting
#           `HELIX-CTX ACTIVE`; producing that line in a real session is the operator's step and is not done here.
# Classification: universal (§11.4.17).
set -uo pipefail

MARKER_DEFAULT='scripts/context/hooks/'
PROG="consumer_mode.sh"
die()  { printf '%s: %s\n' "$PROG" "$*" >&2; exit 2; }
note() { printf '%s\n' "$*"; }
err()  { printf '%s: %s\n' "$PROG" "$*" >&2; }

OP="${1:-}"; [ $# -gt 0 ] && shift
ROOT=""; EVID=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || die "--root needs a value"; ROOT="$2"; shift 2 ;;
    --root=*) ROOT="${1#--root=}"; shift ;;
    --live-evidence) [ $# -ge 2 ] || die "--live-evidence needs a value"; EVID="$2"; shift 2 ;;
    --live-evidence=*) EVID="${1#--live-evidence=}"; shift ;;
    -h|--help) sed -n '2,/^set -uo pipefail$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
case "$OP" in check|pin-full|opt-in|undo) ;; '') die "usage: $PROG check|pin-full|opt-in|undo --root <project>" ;; *) die "unknown operation: $OP (check | pin-full | opt-in | undo)" ;; esac
[ -n "$ROOT" ] || die "--root is required"
[ -d "$ROOT" ] || die "root is not a directory: $ROOT"
ROOT="$(cd "$ROOT" && pwd -P)" || die "cannot enter $ROOT"

# ── resolve the constitution checkout ────────────────────────────────────────────────────────
REL=""
for c in submodules/constitution constitution; do
  if [ -f "$ROOT/$c/Constitution.md" ]; then REL="$c"; break; fi
done
if [ -z "$REL" ]; then note "not applicable: no constitution checkout under $ROOT (submodules/constitution or constitution)"; exit 3; fi
CONST="$ROOT/$REL"
FULLREL="$REL/carriers/full/CLAUDE.full.md"
THIN_IMPORT="@$REL/CLAUDE.md"
PIN_IMPORT="@$FULLREL"
HEADING="## INHERITED FROM $REL/CLAUDE.md"
CF="$ROOT/CLAUDE.md"
FIXCMD="bash $CONST/scripts/context/consumer_mode.sh"
MARK="${HELIX_CTX_HOOK_MARKER:-$MARKER_DEFAULT}"

# ── helpers ──────────────────────────────────────────────────────────────────────────────────
sha() { sha256sum -- "$1" | cut -d' ' -f1; }
# line_exact FILE TEXT — line numbers of lines equal to TEXT (a trailing CR is ignored)
line_exact() { awk -v t="$2" '{ s=$0; sub(/\r$/, "", s); if (NR==1) sub(/^\357\273\277/, "", s); if (s == t) print NR }' "$1"; }
# heading_present FILE — a line that is the heading, alone or followed by white space and more text (what the gate accepts)
heading_present() { awk -v h="$HEADING" '{ s=$0; sub(/\r$/, "", s); if (NR==1) sub(/^\357\273\277/, "", s); if (s == h || index(s, h " ") == 1 || index(s, h "\t") == 1) f=1 } END { exit f ? 0 : 1 }' "$1"; }
full_text_ok() { [ -f "$ROOT/$FULLREL" ] && [ -r "$ROOT/$FULLREL" ]; }
carrier_form() { # prints full | core | cards | unknown
  local f="$CONST/config/carrier_forms.tsv"
  if [ -r "$f" ]; then awk -F'\t' '$0 !~ /^#/ && $1 == "CLAUDE.md" { print $2; found=1; exit } END { if (!found) print "full" }' "$f"
  else echo full; fi
}
hooks_registered() { # 0 when SessionStart AND PreToolUse each carry a command containing the marker, in the project settings
  command -v jq >/dev/null 2>&1 || { err "jq is required to read the registered hooks"; return 2; }
  local ev s ok
  for ev in SessionStart PreToolUse; do
    ok=1
    for s in "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do
      [ -f "$s" ] || continue
      if jq -e --arg e "$ev" --arg m "$MARK" '[ (.hooks[$e] // [])[]? | (.hooks // [])[]? | (.command // empty) ] | any(contains($m))' "$s" >/dev/null 2>&1; then ok=0; break; fi
    done
    [ "$ok" = 0 ] || return 1
  done
  return 0
}
# import_state — sets IMP to: pinned | pinned-noheading | pinned-dangling | thin | none | ambiguous
import_state() {
  IMP=none
  [ -f "$CF" ] && [ ! -L "$CF" ] || return 0
  local np nt; np="$(line_exact "$CF" "$PIN_IMPORT" | wc -l)"; nt="$(line_exact "$CF" "$THIN_IMPORT" | wc -l)"
  if [ "$np" -gt 1 ] || [ "$nt" -gt 1 ] || { [ "$np" -ge 1 ] && [ "$nt" -ge 1 ]; }; then IMP=ambiguous; return 0; fi
  if [ "$np" -eq 1 ]; then
    if ! full_text_ok; then IMP=pinned-dangling
    elif ! heading_present "$CF"; then IMP=pinned-noheading
    else IMP=pinned; fi
  elif [ "$nt" -eq 1 ]; then IMP=thin; fi
}

# ── backup store ─────────────────────────────────────────────────────────────────────────────
store_dir() {
  local g; g="$(git -C "$ROOT" rev-parse --git-dir 2>/dev/null)" || g=""
  if [ -n "$g" ]; then case "$g" in /*) ;; *) g="$ROOT/$g" ;; esac; printf '%s/helix-consumer-mode' "$g"
  else printf '%s/.helix-consumer-mode' "$ROOT"; fi
}
STATE_FILE() { printf '%s/state' "$(store_dir)"; }

# swap_import FROM_IMPORT TO_IMPORT OPNAME — replace the one FROM line by TO, adding the heading when absent
swap_import() {
  local from="$1" to="$2" op="$3" n total eol tmp sd mode lastnl before after hadhead=0 stamp bak
  n="$(line_exact "$CF" "$from")"; total="$(awk 'END{print NR}' "$CF")"
  [ -n "$n" ] || die "no line equal to $from in $CF; nothing changed"
  heading_present "$CF" && hadhead=1
  eol=""; sed -n "${n}p" -- "$CF" | grep -q $'\r$' && eol=$'\r'
  lastnl=1; [ -s "$CF" ] && [ -n "$(tail -c1 -- "$CF" | tr -d '\n')" ] && lastnl=0
  before="$(sha "$CF")"; mode="$(stat -c %a -- "$CF")"
  sd="$(store_dir)"; mkdir -p "$sd" && chmod 700 "$sd" || die "cannot create the backup directory $sd"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"; bak="$sd/CLAUDE.md.$stamp.$op"
  cp -p -- "$CF" "$bak" && chmod 600 "$bak" || die "cannot write the backup $bak"
  [ "$(sha "$bak")" = "$before" ] || die "the backup is not byte-identical; nothing changed"
  tmp="$(mktemp "$ROOT/.CLAUDE.md.cmode.XXXXXX")" || die "mktemp failed"
  {
    [ "$n" -gt 1 ] && head -n $((n - 1)) -- "$CF"
    if [ "$hadhead" = 0 ]; then printf '%s%s\n' "$HEADING" "$eol"; fi
    if [ "$n" = "$total" ] && [ "$lastnl" = 0 ]; then printf '%s%s' "$to" "$eol"; else printf '%s%s\n' "$to" "$eol"; fi
    tail -n +$((n + 1)) -- "$CF"
  } >"$tmp" || { rm -f -- "${tmp:?}"; die "write failed; nothing changed"; }
  chmod "$mode" "$tmp" && mv -f -- "$tmp" "$CF" || { rm -f -- "${tmp:?}"; die "rename failed; nothing changed"; }
  after="$(sha "$CF")"
  # state: the newest operation only, one TAB-separated row: op, backup path, sha before, sha after, mode
  printf '%s\t%s\t%s\t%s\t%s\n' "$op" "$bak" "$before" "$after" "$mode" >"$(STATE_FILE)" && chmod 600 "$(STATE_FILE)"
  note "$op: $CF changed (backup $bak); undo with: $FIXCMD undo --root $ROOT"
}

# ── operations ───────────────────────────────────────────────────────────────────────────────
op_check() {
  local form hk
  import_state; form="$(carrier_form)"
  case "$IMP" in
    pinned) note "ok: $ROOT is pinned to the full carrier ($PIN_IMPORT)"; return 0 ;;
    pinned-noheading) err "unsafe: the pinned import has no heading '$HEADING' (the §11.4.35 gate fails on it). Fix: $FIXCMD pin-full --root $ROOT"; return 1 ;;
    pinned-dangling) err "unsafe: the pinned import points at a missing full text ($FULLREL). Update the constitution checkout or restore the file."; return 1 ;;
    ambiguous) err "unsafe: CLAUDE.md holds more than one constitution import line (ambiguous). Fix by hand, then run check again."; return 1 ;;
    none) err "unsafe: $CF does not import the constitution ($THIN_IMPORT or $PIN_IMPORT). Run the setup script, or: $FIXCMD pin-full --root $ROOT"; return 1 ;;
    thin)
      if [ "$form" = full ]; then note "ok: thin import, and this constitution's CLAUDE.md is still the full text; run '$FIXCMD pin-full --root $ROOT' before the carriers are flipped"; return 0; fi
      hooks_registered; hk=$?
      if [ "$hk" = 0 ]; then note "ok: thin import with the hooks registered (marker '$MARK' in SessionStart and PreToolUse)"; return 0; fi
      [ "$hk" = 2 ] && return 2
      err "unsafe: $CF imports the thin carrier (form $form) and the hooks are not registered in $ROOT/.claude/settings*.json: the rules stay unloaded. Fix: $FIXCMD pin-full --root $ROOT"
      return 1 ;;
  esac
}
op_pin_full() {
  [ -f "$CF" ] || die "$CF does not exist; nothing to pin"
  [ -L "$CF" ] && die "$CF is a symlink; refusing to write through it"
  full_text_ok || die "the full text $ROOT/$FULLREL is missing; refusing to pin to a path that does not exist (nothing changed)"
  import_state
  case "$IMP" in
    pinned) note "unchanged: already pinned"; return 0 ;;
    ambiguous) die "CLAUDE.md holds more than one constitution import line; refusing (nothing changed)" ;;
    none) die "no import line '$THIN_IMPORT' in $CF; nothing to pin (nothing changed)" ;;
    pinned-noheading)
      # the pinned import is present, only the heading is missing: add it above the import
      swap_import "$PIN_IMPORT" "$PIN_IMPORT" pin-full ;;
    pinned-dangling) die "unreachable: full text checked above" ;;
    thin) swap_import "$THIN_IMPORT" "$PIN_IMPORT" pin-full ;;
  esac
  import_state
  [ "$IMP" = pinned ] || { err "post-check failed (state $IMP); restoring"; op_undo >/dev/null 2>&1; exit 1; }
}
op_opt_in() {
  local hk
  [ -f "$CF" ] && [ ! -L "$CF" ] || die "$CF is missing or a symlink; refusing"
  import_state
  case "$IMP" in pinned|thin) ;; *) err "refused: import state is '$IMP'; run pin-full first"; return 1 ;; esac
  if [ "$IMP" = thin ]; then note "unchanged: already on the thin import"; return 0; fi
  hooks_registered; hk=$?
  [ "$hk" = 2 ] && return 2
  [ "$hk" = 0 ] || { err "refused: the hooks are not registered in $ROOT/.claude/settings*.json (marker '$MARK' in SessionStart and PreToolUse); the pin stays"; return 1; }
  [ -n "$EVID" ] || { err "refused: --live-evidence <file> is required: a file from a real session holding a line that starts 'HELIX-CTX ACTIVE'; the pin stays"; return 1; }
  [ -f "$EVID" ] && grep -q '^HELIX-CTX ACTIVE' -- "$EVID" || { err "refused: $EVID holds no line starting 'HELIX-CTX ACTIVE'; the pin stays"; return 1; }
  swap_import "$PIN_IMPORT" "$THIN_IMPORT" opt-in
}
op_undo() {
  local sf op bak b a m cur
  sf="$(STATE_FILE)"
  [ -f "$sf" ] || { err "nothing to undo: no recorded operation under $(store_dir)"; return 1; }
  IFS=$'\t' read -r op bak b a m <"$sf" || { err "unreadable state $sf"; return 1; }
  [ -f "$bak" ] && [ "$(sha "$bak")" = "$b" ] || { err "the backup $bak is missing or changed; refusing"; return 1; }
  [ -f "$CF" ] && [ ! -L "$CF" ] || { err "$CF is missing or a symlink; refusing"; return 1; }
  cur="$(sha "$CF")"
  if [ "$cur" != "$a" ]; then
    err "refused: $CF changed after '$op' (hash $cur, expected $a); first differing line: $(diff <(cat -- "$CF") <(cat -- "$bak") 2>/dev/null | grep -m1 '^[0-9]' || echo unknown). Restore by hand from $bak if wanted."
    return 1
  fi
  local tmp; tmp="$(mktemp "$ROOT/.CLAUDE.md.cmode.XXXXXX")" || die "mktemp failed"
  cp -- "$bak" "$tmp" && chmod "$m" "$tmp" && mv -f -- "$tmp" "$CF" || { rm -f -- "${tmp:?}"; die "restore failed; nothing changed"; }
  [ "$(sha "$CF")" = "$b" ] || { err "restored bytes differ from the backup"; return 1; }
  rm -f -- "${sf:?}"
  note "undo: $CF restored to the bytes before '$op'"
}

case "$OP" in
  check) op_check ;;
  pin-full) op_pin_full ;;
  opt-in) op_opt_in ;;
  undo) op_undo ;;
esac
