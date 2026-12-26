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
#           env HELIX_CTX_EVIDENCE_WINDOW_S (default 86400): how old the opt-in evidence may be.
# Outputs : one line per decision on stdout; on a refusal the reason and the command that fixes it, on stderr.
# Exit    : 0 ok / done / unchanged | 1 the consumer is unsafe (check) or the operation was refused because a
#           precondition does not hold (opt-in, undo), or a post-check failed and the original was restored |
#           2 usage or an error that changed nothing (also: nothing to pin, ambiguous import, symlinked CLAUDE.md,
#           full text missing, a failed write or a failed verification of the new file: the original stays) |
#           3 not applicable (no constitution under root) | 4 the new file was renamed in, the post-check failed AND
#           the restore failed: CLAUDE.md may differ from the original; the message prints the backup path to copy back
# Side-effects: pin-full, opt-in and undo rewrite <root>/CLAUDE.md through a temporary file and a rename, keep its
#           mode, and keep every byte outside the swapped import line (CRLF, a BOM on the import line, a missing final
#           newline). Before a write the original goes to <git-dir>/helix-consumer-mode/ with a manifest of hashes
#           (mode 0700/0600). EVERY write status is checked; the temporary file is verified (size, the bytes before and
#           after the swapped line, the inserted bytes) BEFORE it is renamed over CLAUDE.md, so a short or failed write
#           never replaces the original. The state row is written before the rename. `undo` restores exactly the backed
#           up bytes and refuses when the file changed after the operation. Nothing else is written. No network. Never
#           reads or writes the home directory.
# Deps    : bash, jq (for hook registration), sha256sum, stat, mktemp, git (optional: the backup lives under
#           the git directory, else under <root>/.helix-consumer-mode).
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12, R3-1), §11.4.35 (the heading the
#           gate cm_canonical_root_clarity requires), §11.4.157, §11.4.201, §11.4.224, §11.4.287,
#           docs/scripts/consumer_mode.md.
# Honest boundary (§11.4.6): the hook check reads the project settings: SessionStart and PreToolUse must each carry a
#           command that RUNS an existing file under the marker (exactly the form declared in config/ctx_hook_commands.tsv, or
#           a reachable simple command that runs it, optionally behind known wrappers such as timeout, nice, env; not a syntax
#           check, not inside a shell comment), and
#           `disableAllHooks` must not be true; it does not run a session. `opt-in` does NOT register hooks (that is the
#           operator's step) and its evidence is an ATTESTATION, not proof: a line `HELIX-CTX ACTIVE ts=<epoch>
#           project=<this root>` in a file that is no older than HELIX_CTX_EVIDENCE_WINDOW_S (default 86400 s). Anyone
#           who can write a file can forge it; the residual is closed only by the live-session proof of WP9.
# Classification: universal (§11.4.17).
set -uo pipefail
export LC_ALL=C   # byte arithmetic below (lengths, offsets) must count bytes

MARKER_DEFAULT='scripts/context/hooks/'
PROG="consumer_mode.sh"
BOM=$'\357\273\277'
die()  { printf '%s: %s\n' "$PROG" "$*" >&2; exit 2; }
note() { printf '%s\n' "$*"; }
err()  { printf '%s: %s\n' "$PROG" "$*" >&2; }
TMPF=""; TMPS=""
cleanup() { [ -z "$TMPF" ] || rm -f -- "$TMPF"; [ -z "$TMPS" ] || rm -f -- "$TMPS"; }
trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

case "${1:-}" in -h|--help) sed -n '2,/^set -uo pipefail$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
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
CFR="$CF"   # the file the import state is READ from (a symlinked CLAUDE.md is read through, never written)
if [ -L "$CF" ]; then CFR="$(readlink -f -- "$CF" 2>/dev/null)" || CFR=""; fi
# fix commands are printed quoted so that they can be pasted when the project path holds a space
QROOT="$(printf '%q' "$ROOT")"
FIXCMD="bash $(printf '%q' "$CONST/scripts/context/consumer_mode.sh")"
MARK="${HELIX_CTX_HOOK_MARKER:-$MARKER_DEFAULT}"

# ── helpers ──────────────────────────────────────────────────────────────────────────────────
sha() { sha256sum -- "$1" | cut -d' ' -f1; }
# AWK_NORM: the one definition of "this line is that import": a trailing CR and trailing white space are ignored, `@./x` equals
# `@x`, an absolute `@<root>/x` equals `@x` (setup.sh accepts these forms); lines inside a fenced code block never count
# (Claude Code does not evaluate imports in code blocks).
AWK_NORM='
BEGIN { root = ENVIRON["CM_ROOT"]; inl = 0 }
function norm(s,   r) {
  sub(/\r$/, "", s); sub(/[ \t]+$/, "", s)
  if (substr(s, 1, 1) != "@") return s
  r = substr(s, 2)
  while (substr(r, 1, 2) == "./") r = substr(r, 3)
  if (substr(r, 1, 1) == "/" && index(r, root "/") == 1) r = substr(r, length(root) + 2)
  return "@" r
}
# indent(str): the width in columns of the leading white space (a tab goes to the next multiple of 4)
function indent(str,   i, c, w) {
  w = 0
  for (i = 1; i <= length(str); i++) { c = substr(str, i, 1); if (c == " ") w++; else if (c == "\t") w += 4 - (w % 4); else break }
  return w
}
# strip_cols(str, n): remove n columns of leading white space
function strip_cols(str, n,   i, c, w) {
  w = 0
  for (i = 1; i <= length(str) && w < n; i++) { c = substr(str, i, 1); if (c == " ") w++; else if (c == "\t") w += 4 - (w % 4); else break }
  return substr(str, i)
}
{ s = $0; if (NR == 1) sub(/^\357\273\277/, "", s)
  blank = (s ~ /^[ \t\r]*$/)
  # a list-item fence ends where the item ends: a non-blank line indented less than the item content is ordinary content
  if (fence != "" && flist && !blank && indent(s) < cind) fence = ""
  if (fence == "") {
    fl = s; lst = 0; mk = 0
    if (match(fl, /^ *([-*+]|[0-9]+[.)])/)) {
      m1 = RLENGTH; rest = substr(fl, m1 + 1); lead = indent(fl)
      if (rest ~ /^[ \t]/ && (lead <= 3 || inl)) {
        sp = indent(rest); cind = m1 + (sp >= 5 ? 1 : sp); lst = 1; mk = 1
        fl = substr(fl, m1 + 1); sub(/^[ \t]+/, "", fl); if (sp >= 5) fl = "x"
      }
    }
    if (mk) inl = 1; else if (!blank && indent(s) == 0) inl = 0
    sub(/^ ? ? ?/, "", fl)
    if (match(fl, /^(```+|~~~+)/)) {
      c = substr(fl, 1, 1); n = RLENGTH; rest = substr(fl, n + 1)
      if (!(c == "`" && index(rest, "`"))) { fence = c; flen = n; flist = lst; next }
    }
  } else {
    u = s
    if (flist) { u = strip_cols(u, cind); sub(/^ ? ? ?/, "", u) } else sub(/^ ? ? ?/, "", u)
    if (match(u, /^(```+|~~~+)/) && substr(u, 1, 1) == fence && RLENGTH >= flen && substr(u, RLENGTH + 1) ~ /^[ \t\r]*$/) { fence = ""; next }
  }
  if (fence != "") next
}'
# line_exact FILE TEXT — line numbers of the lines that are the import TEXT (see AWK_NORM)
line_exact() { CM_ROOT="$ROOT" awk -v t="$2" "$AWK_NORM"' { if (norm(s) == t) print NR }' "$1"; }
# heading_present FILE — a line that is the heading, alone or followed by white space and more text (what the gate accepts)
heading_present() { awk -v h="$HEADING" '{ s=$0; sub(/\r$/, "", s); if (NR==1) sub(/^\357\273\277/, "", s); if (s == h || index(s, h " ") == 1 || index(s, h "\t") == 1) f=1 } END { exit f ? 0 : 1 }' "$1"; }
# pointer_present FILE — setup.sh's text pointer `> Base agent rules: <rel>/CLAUDE.md` (or AGENTS.md): not an import line
pointer_present() { CM_ROOT="$ROOT" awk -v a="$REL/CLAUDE.md" -v b="$REL/AGENTS.md" 'BEGIN { root = ENVIRON["CM_ROOT"] } /^> Base agent rules: / { p=$0; sub(/^> Base agent rules: /, "", p); sub(/[ \t\r].*$/, "", p); while (substr(p,1,2)=="./") p=substr(p,3); if (substr(p,1,1)=="/" && index(p, root "/")==1) p=substr(p, length(root)+2); if (p==a || p==b) f=1 } END { exit f?0:1 }' "$1"; }
full_text_ok() { [ -f "$ROOT/$FULLREL" ] && [ -r "$ROOT/$FULLREL" ] && [ -s "$ROOT/$FULLREL" ]; }
carrier_form() { # prints full | core | cards | unknown   (a missing table = an old checkout = full; any other defect = unknown)
  local f="$CONST/config/carrier_forms.tsv" v
  [ -e "$f" ] || [ -L "$f" ] || { echo full; return; }
  { [ -f "$f" ] && [ -r "$f" ]; } || { echo unknown; return; }
  v="$(awk -F'\t' '$0 !~ /^#/ && $1 == "CLAUDE.md" { print $2; exit }' "$f" 2>/dev/null)" || v=""
  case "$v" in full|core|cards) echo "$v" ;; *) echo unknown ;; esac
}
# hook_command_ok COMMAND — the command runs a file under the marker: the marker word is not inside a shell comment, and the
# file it names exists (project-relative, constitution-relative or absolute; $CLAUDE_PROJECT_DIR is the project root)
hook_file_ok() { # hook_file_ok WORD — the word names an existing file under the marker
  local p="${1//\"/}"
  p="${p//\'/}"
  case "$p" in *"$MARK"*) ;; *) return 1 ;; esac
  p="${p//\$\{CLAUDE_PROJECT_DIR\}/$ROOT}"; p="${p//\$CLAUDE_PROJECT_DIR/$ROOT}"
  case "$p" in /*) [ -f "$p" ] ;; *) [ -f "$ROOT/$p" ] || [ -f "$CONST/$p" ] ;; esac
}
# hook_exact_ok COMMAND EVENT — the command is byte-for-byte a form the constitution declares in config/ctx_hook_commands.tsv
# (rows: EVENT TAB COMMAND TAB FILE; `{REL}` in COMMAND stands for the checkout path; FILE is constitution-relative and must exist).
# An absent table declares nothing (the tolerant parser below still applies). A declared form needs no shell parsing.
hook_exact_ok() {
  local f="$CONST/config/ctx_hook_commands.tsv" e cmd file
  [ -f "$f" ] && [ -r "$f" ] && [ -n "$2" ] || return 1
  while IFS=$'\t' read -r e cmd file; do
    case "$e" in ''|'#'*) continue ;; esac
    [ "$e" = "$2" ] && [ -n "$cmd" ] && [ -n "$file" ] || continue
    cmd="${cmd//\{REL\}/$REL}"
    if [ "$cmd" = "$1" ] && [ -f "$CONST/$file" ]; then return 0; fi
  done <"$f"
  return 1
}
# cmd_kind WORD... — prints true | false | term | other: what the simple command does to the commands after it
cmd_kind() {
  local -a a=("$@"); local i=0 n=$# b
  while [ "$i" -lt "$n" ] && [[ "${a[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do i=$((i+1)); done
  [ "$i" -lt "$n" ] || { echo other; return; }
  b="${a[i]##*/}"
  case "$b" in true|:|echo|printf) echo true ;; false) echo false ;; exit|return) echo term ;; *) echo other ;; esac
}
# hook_runs WORD... — 0 when the simple command RUNS a hook file: the file is the first word, or follows leading VAR=value
# words and any chain of known wrappers (timeout, nice, ionice, env, nohup, exec, command, sudo) and, for an interpreter
# (bash sh zsh dash python python3 node), its flags. A syntax-check or inline-code flag (bash -n / -c, python -c / -m, node -e /
# -p / -c) means the file is not run. Anything else (an argument of echo, an unknown command) is not ok: fail-safe.
hook_runs() {
  local -a a=("$@"); local i=0 n=$# x b y
  while [ "$i" -lt "$n" ] && [[ "${a[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do i=$((i+1)); done
  while [ "$i" -lt "$n" ]; do
    x="${a[i]}"; b="${x##*/}"
    hook_file_ok "$x" && return 0
    i=$((i+1))
    case "$b" in
      bash|sh|zsh|dash|python|python3|node)
        while [ "$i" -lt "$n" ]; do
          y="${a[i]}"
          case "$y" in
            --) i=$((i+1)); break ;;
            -*) case "$b" in
                  bash|sh|zsh|dash) [[ "$y" =~ ^-[a-zA-Z]*[cn] ]] && return 1 ;;
                  python|python3) [[ "$y" =~ ^-[a-zA-Z]*[cm] ]] && return 1 ;;
                  node) [[ "$y" =~ ^-[a-zA-Z]*[epc] ]] && return 1 ;;
                esac ;;
            *) break ;;
          esac
          i=$((i+1))
        done
        [ "$i" -lt "$n" ] && hook_file_ok "${a[i]}" && return 0
        return 1 ;;
      timeout)
        while [ "$i" -lt "$n" ]; do case "${a[i]}" in -k|-s|--kill-after|--signal) i=$((i+2)) ;; -*) i=$((i+1)) ;; *) break ;; esac; done
        i=$((i+1)) ;;   # the duration
      nice) while [ "$i" -lt "$n" ]; do case "${a[i]}" in -n|--adjustment) i=$((i+2)) ;; -*) i=$((i+1)) ;; *) break ;; esac; done ;;
      ionice) while [ "$i" -lt "$n" ]; do case "${a[i]}" in -c|-n|-t|-p) i=$((i+2)) ;; -*) i=$((i+1)) ;; *) break ;; esac; done ;;
      env)
        while [ "$i" -lt "$n" ]; do
          y="${a[i]}"
          case "$y" in
            -S|--split-string*) return 1 ;;
            -u|--unset|-C|--chdir) i=$((i+2)) ;;
            -*) i=$((i+1)) ;;
            *) if [[ "$y" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then i=$((i+1)); else break; fi ;;
          esac
        done ;;
      nohup|exec|command|sudo) while [ "$i" -lt "$n" ]; do case "${a[i]}" in -*) i=$((i+1)) ;; *) break ;; esac; done ;;
      *) return 1 ;;
    esac
  done
  return 1
}
# hook_command_ok COMMAND [EVENT] — either the exact declared form, or (tolerant but safe) a command whose simple commands are
# cut at the shell operators (; & | ( ) < >) and one of which RUNS a hook file (hook_runs) and is REACHABLE: it is not after
# `exit`/`return`, not after `false &&`, not after `true ||` (a `true;` or `cd d &&` before it is fine). Comments end the
# command. Not looked into: `bash -c '...'`, eval, a wrapper script, command substitution, a path with a space (not ok).
hook_command_ok() {
  local c="$1" ev="${2:-}" o x skip=0 stop=0 reach=1 lastreach=1 lastk=other lastop='' conn doubled
  local -a w cmd=()
  hook_exact_ok "$c" "$ev" && return 0
  for o in ';' '&' '|' '(' ')' '<' '>'; do c="${c//"$o"/ $o }"; done
  read -ra w <<<"$c"
  for x in "${w[@]}" ';'; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$x" in
      '<'|'>') skip=1; continue ;;
      '#'*) x=';'; stop=1 ;;
      ';'|'&'|'|'|'('|')') ;;
      *) cmd+=("$x"); continue ;;
    esac
    doubled=0
    if [ "${#cmd[@]}" -gt 0 ]; then
      [ "$reach" = 1 ] && hook_runs "${cmd[@]}" && return 0
      lastk="$(cmd_kind "${cmd[@]}")"; lastreach="$reach"; cmd=()
    elif [ "$x" = "$lastop" ] && { [ "$x" = '&' ] || [ "$x" = '|' ]; }; then
      doubled=1
    else
      lastop="$x"; [ "$stop" = 1 ] && break; continue
    fi
    conn="$x"; [ "$doubled" = 1 ] && conn="$x$x"
    if [ "$lastk" = term ]; then reach=0
    else case "$conn" in
      '&&') if [ "$lastk" = false ]; then reach=0; else reach="$lastreach"; fi ;;
      '||') if [ "$lastk" = true ]; then reach=0; else reach="$lastreach"; fi ;;
      *) reach="$lastreach" ;;
    esac; fi
    lastop="$x"; [ "$stop" = 1 ] && break
  done
  return 1
}
hooks_registered() { # 0 when SessionStart AND PreToolUse each run an existing hook file under the marker and hooks are not disabled
  command -v jq >/dev/null 2>&1 || { err "jq is required to read the registered hooks"; return 2; }
  local ev s ok c
  for s in "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do
    [ -f "$s" ] || continue
    if jq -e '.disableAllHooks == true' "$s" >/dev/null 2>&1; then return 1; fi
  done
  for ev in SessionStart PreToolUse; do
    ok=1
    for s in "$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json"; do
      [ -f "$s" ] || continue
      while IFS= read -r c; do
        if hook_command_ok "$c" "$ev"; then ok=0; break; fi
      done < <(jq -r --arg e "$ev" '(.hooks[$e] // [])[]? | (.hooks // [])[]? | (.command // empty)' "$s" 2>/dev/null)
      [ "$ok" = 0 ] && break
    done
    [ "$ok" = 0 ] || return 1
  done
  return 0
}
# import_state — sets IMP to: pinned | pinned-noheading | pinned-dangling | thin | pointer | none | ambiguous
import_state() {
  IMP=none
  [ -n "$CFR" ] && [ -f "$CFR" ] || return 0
  local np nt; np="$(line_exact "$CFR" "$PIN_IMPORT" | wc -l)"; nt="$(line_exact "$CFR" "$THIN_IMPORT" | wc -l)"
  if [ "$np" -gt 1 ] || [ "$nt" -gt 1 ] || { [ "$np" -ge 1 ] && [ "$nt" -ge 1 ]; }; then IMP=ambiguous; return 0; fi
  if [ "$np" -eq 1 ]; then
    if ! full_text_ok; then IMP=pinned-dangling
    elif ! heading_present "$CFR"; then IMP=pinned-noheading
    else IMP=pinned; fi
  elif [ "$nt" -eq 1 ]; then IMP=thin
  elif pointer_present "$CFR"; then IMP=pointer; fi
}

# ── backup store ─────────────────────────────────────────────────────────────────────────────
store_dir() {
  local g; g="$(git -C "$ROOT" rev-parse --git-dir 2>/dev/null)" || g=""
  if [ -n "$g" ]; then case "$g" in /*) ;; *) g="$ROOT/$g" ;; esac; printf '%s/helix-consumer-mode' "$g"
  else printf '%s/.helix-consumer-mode' "$ROOT"; fi
}
STATE_FILE() { printf '%s/state' "$(store_dir)"; }
BAK=""

# flush_file FILE — best effort fsync of a file (GNU sync accepts file arguments); a failure is a failed write
flush_file() { if sync --help 2>&1 | grep -q 'FILE'; then sync -- "$1" 2>/dev/null; else true; fi; }

# swap_import FROM_IMPORT TO_IMPORT OPNAME — replace the one FROM line by TO, adding the heading when absent
swap_import() {
  local from="$1" to="$2" op="$3" n total eol sd mode lastnl before after hadhead=0 stamp bak bom="" off len size taillen ins inslen tsha tsize
  n="$(line_exact "$CF" "$from")"; total="$(awk 'END{print NR}' "$CF")"
  [ -n "$n" ] || die "no line equal to $from in $CF; nothing changed"
  heading_present "$CF" && hadhead=1
  eol=""; sed -n "${n}p" -- "$CF" | grep -q $'\r$' && eol=$'\r'
  lastnl=1; [ -s "$CF" ] && [ -n "$(tail -c1 -- "$CF" | tr -d '\n')" ] && lastnl=0
  heol="$eol"
  if [ -z "$eol" ] && [ "$n" = "$total" ] && [ "$lastnl" = 0 ] && head -n1 -- "$CF" | grep -q $'\r$'; then heol=$'\r'; fi
  [ "$n" = 1 ] && [ "$(head -c3 -- "$CF" | od -An -tx1 | tr -d ' \n')" = efbbbf ] && bom="$BOM"
  before="$(sha "$CF")"; mode="$(stat -c %a -- "$CF")"
  sd="$(store_dir)"; mkdir -p "$sd" && chmod 700 "$sd" || die "cannot create the backup directory $sd"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"; bak="$sd/CLAUDE.md.$stamp.$op"; BAK="$bak"
  cp -p -- "$CF" "$bak" && chmod 600 "$bak" || die "cannot write the backup $bak"
  [ "$(sha "$bak")" = "$before" ] || die "the backup is not byte-identical; nothing changed"
  # byte layout: [off bytes before line n] [len bytes of line n] [taillen bytes after it]; the new bytes replace the middle part
  off=0; [ "$n" -gt 1 ] && off="$(head -n $((n - 1)) -- "$CF" | wc -c)"
  len=$(( $(head -n "$n" -- "$CF" | wc -c) - off )); size="$(stat -c %s -- "$CF")"; taillen=$(( size - off - len ))
  if [ "$hadhead" = 0 ]; then printf -v ins '%s%s%s\n' "$bom" "$HEADING" "$heol"; else ins="$bom"; fi
  if [ "$n" = "$total" ] && [ "$lastnl" = 0 ]; then ins+="$to$eol"; else ins+="$to$eol"$'\n'; fi
  inslen=${#ins}
  TMPF="$(mktemp "$ROOT/.CLAUDE.md.cmode.XXXXXX")" || die "mktemp failed"
  # every write is checked (a group `{ ...; } >f` reports only its LAST command); a short file never gets renamed over the original
  { head -c "$off" -- "$CF" >>"$TMPF" && printf '%s' "$ins" >>"$TMPF" && tail -c "$taillen" -- "$CF" >>"$TMPF" && flush_file "$TMPF"; } \
    || die "write failed (disk full?); CLAUDE.md is unchanged, backup $bak"
  tsize="$(stat -c %s -- "$TMPF")"
  [ "$tsize" = $(( off + inslen + taillen )) ] || die "the new file has $tsize bytes, expected $(( off + inslen + taillen )) (disk full?); CLAUDE.md is unchanged, backup $bak"
  cmp -s -n "$off" -- "$CF" "$TMPF" \
    && printf '%s' "$ins" | cmp -s -i "0:$off" -n "$inslen" - "$TMPF" \
    && cmp -s -i "$((off + len)):$((off + inslen))" -- "$CF" "$TMPF" \
    || die "verification of the new file failed (bytes outside the swapped line differ); CLAUDE.md is unchanged, backup $bak"
  chmod "$mode" "$TMPF" || die "chmod of the new file failed; CLAUDE.md is unchanged, backup $bak"
  tsha="$(sha "$TMPF")"
  # the state row is written BEFORE the rename: a kill between the two leaves a state that says 'nothing to undo' (file equals backup)
  TMPS="$(STATE_FILE).new"
  { printf '%s\t%s\t%s\t%s\t%s\n' "$op" "$bak" "$before" "$tsha" "$mode" >"$TMPS" && chmod 600 "$TMPS" && mv -f -- "$TMPS" "$(STATE_FILE)"; } \
    || die "cannot write the state file; CLAUDE.md is unchanged, backup $bak"
  TMPS=""
  mv -f -- "$TMPF" "$CF" || { rm -f -- "$(STATE_FILE)"; die "rename failed; CLAUDE.md is unchanged, backup $bak"; }
  TMPF=""
  after="$(sha "$CF")"
  [ "$after" = "$tsha" ] || { err "the file after the rename differs from the verified new file; restoring"; op_undo >/dev/null 2>&1 || { err "RESTORE FAILED: copy the backup back by hand: cp -p -- $bak $CF"; exit 4; }; exit 1; }
  note "$op: $CF changed (backup $bak); undo with: $FIXCMD undo --root $QROOT"
}
# post_check WANT_STATE — after a write the file must be in WANT_STATE; otherwise restore, loudly, and never claim success
post_check() {
  import_state
  [ "$IMP" = "$1" ] && return 0
  err "post-check failed (state $IMP, wanted $1); restoring the original"
  if op_undo >/dev/null 2>&1; then err "the original was restored (backup $BAK)"; exit 1; fi
  err "RESTORE FAILED: $CF may not be the original. The verified original is the backup; copy it back by hand: cp -p -- $BAK $CF"
  exit 4
}

# ── operations ───────────────────────────────────────────────────────────────────────────────
op_check() {
  local form hk kind fixhint
  import_state; form="$(carrier_form)"
  fixhint="Fix: $FIXCMD pin-full --root $QROOT"
  kind="thin import"; [ "$IMP" = pointer ] && { kind="text-pointer inheritance (setup.sh block)"; fixhint="Fix by hand: replace the '> Base agent rules' pointer by an import line, then run pin-full."; }
  case "$IMP" in
    pinned) note "ok: $ROOT is pinned to the full carrier ($PIN_IMPORT)"; return 0 ;;
    pinned-noheading) err "unsafe: the pinned import has no heading '$HEADING' (the §11.4.35 gate fails on it). Fix: $FIXCMD pin-full --root $QROOT"; return 1 ;;
    pinned-dangling) err "unsafe: the pinned import points at a missing or empty full text ($FULLREL). Update the constitution checkout or restore the file."; return 1 ;;
    ambiguous) err "unsafe: CLAUDE.md holds more than one constitution import line (ambiguous). Fix by hand, then run check again."; return 1 ;;
    none) err "unsafe: $CF does not import the constitution ($THIN_IMPORT or $PIN_IMPORT). Run the setup script (scripts/setup.sh) to add the import line first."; return 1 ;;
    thin|pointer)
      if [ "$form" = full ]; then
        if [ -s "$CONST/CLAUDE.md" ]; then
          note "ok: $kind, and this constitution's CLAUDE.md is still the full text; run '$FIXCMD pin-full --root $QROOT' before the carriers are flipped"; return 0
        fi
        err "unsafe: the constitution's CLAUDE.md is missing or empty (form full)"; return 1
      fi
      hooks_registered; hk=$?
      if [ "$hk" = 0 ]; then note "ok: $kind with the hooks registered (marker '$MARK' in SessionStart and PreToolUse)"; return 0; fi
      [ "$hk" = 2 ] && return 2
      err "unsafe: $CF uses the $kind (form $form; 'unknown' means carrier_forms.tsv is unreadable or has no CLAUDE.md row) and the hooks are not registered and runnable in $ROOT/.claude/settings*.json (a command that names a hook file but is not a recognised form, for example bash -c '...', eval or an unknown wrapper, is reported here as not recognised: register 'bash <hook file>' or the form declared in $REL/config/ctx_hook_commands.tsv): the rules stay unloaded. $fixhint"
      return 1 ;;
  esac
}
op_pin_full() {
  [ -f "$CF" ] || die "$CF does not exist; nothing to pin"
  [ -L "$CF" ] && die "$CF is a symlink; refusing to write through it"
  full_text_ok || die "the full text $ROOT/$FULLREL is missing or empty; refusing to pin to it (nothing changed)"
  import_state
  case "$IMP" in
    pinned) note "unchanged: already pinned"; return 0 ;;
    ambiguous) die "CLAUDE.md holds more than one constitution import line; refusing (nothing changed)" ;;
    none|pointer) die "no import line '$THIN_IMPORT' in $CF; nothing to pin (nothing changed)" ;;
    pinned-noheading)
      # the pinned import is present, only the heading is missing: add it above the import
      swap_import "$PIN_IMPORT" "$PIN_IMPORT" pin-full ;;
    pinned-dangling) die "unreachable: full text checked above" ;;
    thin) swap_import "$THIN_IMPORT" "$PIN_IMPORT" pin-full ;;
  esac
  post_check pinned
}
# evidence_ok FILE — an attestation line `HELIX-CTX ACTIVE ts=<epoch> project=<this root>`, file and ts no older than the window
evidence_ok() {
  local win now mt age
  win="${HELIX_CTX_EVIDENCE_WINDOW_S:-86400}"; case "$win" in ''|*[!0-9]*) err "HELIX_CTX_EVIDENCE_WINDOW_S must be a number"; return 1 ;; esac
  [ -f "$1" ] || return 1
  now="$(date +%s)"; mt="$(stat -c %Y -- "$1")"; age=$(( now - mt ))
  [ "$age" -le "$win" ] && [ "$age" -ge -300 ] || return 1
  CM_ROOT="$ROOT" awk -v now="$now" -v win="$win" '
    BEGIN { root = ENVIRON["CM_ROOT"] }
    { s=$0; sub(/\r$/, "", s) }
    s ~ /^HELIX-CTX ACTIVE ts=[0-9]+ project=/ {
      ts=s; sub(/^HELIX-CTX ACTIVE ts=/, "", ts); sub(/ project=.*$/, "", ts)
      pr=s; sub(/^HELIX-CTX ACTIVE ts=[0-9]+ project=/, "", pr)
      if (pr == root && now - ts <= win && ts - now <= 300) ok=1 }
    END { exit ok ? 0 : 1 }' "$1"
}
op_opt_in() {
  local hk rc
  [ -f "$CF" ] && [ ! -L "$CF" ] || die "$CF is missing or a symlink; refusing"
  import_state
  case "$IMP" in pinned|thin) ;; *) err "refused: import state is '$IMP'; run pin-full first"; return 1 ;; esac
  if [ "$IMP" = thin ]; then note "unchanged: already on the thin import"; op_check; rc=$?; return "$rc"; fi
  hooks_registered; hk=$?
  [ "$hk" = 2 ] && return 2
  [ "$hk" = 0 ] || { err "refused: the hooks are not registered and runnable in $ROOT/.claude/settings*.json (marker '$MARK' in SessionStart and PreToolUse, hook file present, hooks not disabled); the pin stays"; return 1; }
  [ -n "$EVID" ] || { err "refused: --live-evidence <file> is required: an attestation file holding a line 'HELIX-CTX ACTIVE ts=<epoch> project=$ROOT'; the pin stays"; return 1; }
  evidence_ok "$EVID" || { err "refused: $EVID holds no line 'HELIX-CTX ACTIVE ts=<epoch> project=$ROOT' within the window (HELIX_CTX_EVIDENCE_WINDOW_S, default 86400 s; the file's own age counts too); the pin stays"; return 1; }
  swap_import "$PIN_IMPORT" "$THIN_IMPORT" opt-in
  post_check thin
}
op_undo() {
  local sf op bak b a m cur
  sf="$(STATE_FILE)"
  [ -f "$sf" ] || { err "nothing to undo: no recorded operation under $(store_dir)"; return 1; }
  IFS=$'\t' read -r op bak b a m <"$sf" || { err "unreadable state $sf"; return 1; }
  BAK="$bak"
  [ -f "$bak" ] && [ "$(sha "$bak")" = "$b" ] || { err "the backup $bak is missing or changed; refusing"; return 1; }
  [ -f "$CF" ] && [ ! -L "$CF" ] || { err "$CF is missing or a symlink; refusing"; return 1; }
  cur="$(sha "$CF")"
  if [ "$cur" = "$b" ]; then rm -f -- "${sf:?}"; note "undo: nothing to restore, $CF already equals the backup taken before '$op'"; return 0; fi
  if [ "$cur" != "$a" ]; then
    err "refused: $CF changed after '$op' (hash $cur, expected $a); first differing line: $(diff <(cat -- "$CF") <(cat -- "$bak") 2>/dev/null | grep -m1 '^[0-9]' || echo unknown). Restore by hand from $bak if wanted."
    return 1
  fi
  TMPF="$(mktemp "$ROOT/.CLAUDE.md.cmode.XXXXXX")" || { err "mktemp failed"; return 1; }
  { cp -- "$bak" "$TMPF" && flush_file "$TMPF" && [ "$(sha "$TMPF")" = "$b" ] && chmod "$m" "$TMPF" && mv -f -- "$TMPF" "$CF"; } \
    || { rm -f -- "$TMPF"; TMPF=""; err "restore failed (disk full?); $CF was not replaced. The verified original is the backup: $bak"; return 1; }
  TMPF=""
  [ "$(sha "$CF")" = "$b" ] || { err "restored bytes differ from the backup $bak"; return 1; }
  rm -f -- "${sf:?}"
  note "undo: $CF restored to the bytes before '$op'"
}

case "$OP" in
  check) op_check ;;
  pin-full) op_pin_full ;;
  opt-in) op_opt_in ;;
  undo) op_undo ;;
esac
