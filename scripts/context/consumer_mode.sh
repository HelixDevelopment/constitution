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
#           command that is EXACTLY a form declared in config/ctx_hook_commands.tsv (byte for byte, one line), or one of a closed
#           list of templates: [timeout <whole seconds, at least 1>] then bash|sh|python3|node then the hook path (project-root relative, or with a
#           "$CLAUDE_PROJECT_DIR/" prefix), no flag, no operator, no substitution. Everything else is REFUSED, including commands
#           that do run the hook (a redirect, `|| true`, `; exit 0`, `cd d &&`, env/nice/nohup, `bash -e`): the safe side. No shell
#           is parsed; the hook file must exist under the project root as the hook would run, and (when the table exists) be a
#           file the table declares. It does not run a session.
#           `disableAllHooks` must not be true. `opt-in` does NOT register hooks (that is the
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
ROOT_ARG="$ROOT"; ROOT_LOGICAL="$(cd "$ROOT" && pwd)" || die "cannot enter $ROOT"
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
BEGIN { root = ENVIRON["CM_ROOT"]; d = 0; para = 0; qp = 0; fence = ""; rawseen = 0; htmlblk = 0 }
function norm(s,   r) {
  sub(/\r$/, "", s); sub(/[ \t]+$/, "", s)
  if (substr(s, 1, 1) != "@") return s
  r = substr(s, 2)
  while (substr(r, 1, 2) == "./") r = substr(r, 3)
  if (substr(r, 1, 1) == "/" && index(r, root "/") == 1) r = substr(r, length(root) + 2)
  return "@" r
}
# isbreak(str): a thematic break = three or more of ONE character (- * _) with optional white space between; no interval expression (mawk has none)
function isbreak(str,   t, c, i, n) {
  t = str; gsub(/[ \t\r]/, "", t); n = length(t)
  if (n < 3) return 0
  c = substr(t, 1, 1)
  if (c != "-" && c != "*" && c != "_") return 0
  for (i = 2; i <= n; i++) if (substr(t, i, 1) != c) return 0
  return 1
}
# isheading(str): an ATX heading, 1 to 6 marks then white space or the end
function isheading(str) { return (str ~ /^(#|##|###|####|#####|######)([ \t\r]|$)/) }
# qpara(str): a block quote line (one that qrefuse did not refuse, so plain text or empty) ends in paragraph text unless it is empty: a later unindented line is then a lazy continuation of it
function qpara(str,   q) {
  q = substr(str, 2); sub(/\r$/, "", q)
  return (q !~ /^[ \t]*$/)
}
# linkdef(str): 1 when the line can start a link reference definition, `[label]:`: the label closes on the line and a colon follows, or the label does not close on the line (it continues on the next).
# A definition is not paragraph text and can carry the import as its destination, its label or a title that starts on a later line: no part of it is modelled, so every such line is refused.
# An unescaped `[` inside the label means it is text (CommonMark forbids it in a label); a backslash escapes the next character.
function linkdef(str,   i, n, c) {
  if (str !~ /^\[/) return 0
  n = length(str)
  for (i = 2; i <= n; i++) {
    c = substr(str, i, 1)
    if (c == "\\") i++
    else if (c == "[") return 0
    else if (c == "]") return (substr(str, i + 1, 1) == ":")
  }
  return 1
}
# qrefuse(str): a block quote line whose content is anything but plain text (a nested quote, a list marker, a heading, a break, an underline, a fence, HTML, a link definition,
# indented code, a tab): the container model of the quote is not modelled for those, refuse
function qrefuse(str,   q, c) {
  q = str
  if (q !~ /^>/) return 0
  q = substr(q, 2)
  if (q ~ /^[ ]*\t/ || q ~ /^[ ]*>/) return 1
  if (q ~ /^ /) q = substr(q, 2)
  if (q ~ /^    /) return 1
  c = q; sub(/^ +/, "", c); sub(/\r$/, "", c)
  if (c ~ /^([-*+]|[0-9]+[.)])([ \t]|$)/ || isbreak(c) || isheading(c) || c ~ /^(=+|-+)[ \t]*$/ || c ~ /^(```|~~~|<)/ || linkdef(c)) return 1
  return 0
}
# htmlkind(str, pr): what an HTML block start means for a line (after the container prefixes). pr = 1 when the line continues an open
# paragraph (a type-7 start cannot interrupt one). 0 no HTML block (plain text, also inline HTML such as `<span>x</span>`) |
# 1 a raw start (comment, pre, script, style, textarea, processing instruction, CDATA, declaration) that does not close on this line |
# 2 a block that ends at a blank line (type 6 block-level names, or type 7: one complete tag alone on the line) |
# 3 a raw start that closes on the same line (the block ends there) | 4 uncertain (a tag-like line with a quote: refuse from here on)
function htmlkind(str, pr,   l, h) {
  h = str
  if (h !~ /^<[A-Za-z\/!?]/) return 0
  l = tolower(h)
  if (substr(l, 1, 4) == "<!--") return index(l, "-->") ? 3 : 1
  if (substr(l, 1, 2) == "<?") return index(l, "?>") ? 3 : 1
  if (substr(l, 1, 9) == "<![cdata[") return index(l, "]]>") ? 3 : 1
  if (l ~ /^<![a-z]/) return index(l, ">") ? 3 : 1
  if (l ~ /^<(pre|script|style|textarea)([ \t\r\v\f>]|$)/) {
    if (index(l, "</pre>") || index(l, "</script>") || index(l, "</style>") || index(l, "</textarea>")) return 3
    return 1
  }
  # `search` and `source` are block names in one CommonMark release and not in another (markdown-it and pandoc disagree): not modelled, refuse
  if (l ~ /^<\/?(search|source)([ \t\r\v\f>]|\/>|$)/) return 4
  if (l ~ /^<\/?(address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h1|h2|h3|h4|h5|h6|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|option|p|param|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)([ \t\r\v\f>]|\/>|$)/) return 2
  if (pr) return 0
  # type 7: ONE complete open or closing tag alone on the line, exactly as CommonMark defines a tag (names, attributes, unquoted values). A line that looks like a tag but is not one (`<path to repo, e.g. ~/src>`, `<x a=>`, `<x 1>`) is not modelled: refuse (4)
  if (l ~ /^<[a-z][a-z0-9-]*([ \t]+[a-z_:][a-z0-9_.:-]*([ \t]*=[ \t]*([^ \t"\047=<>`]+|"[^"]*"|\047[^\047]*\047))?)*[ \t]*\/?>[ \t\r]*$/ || l ~ /^<\/[a-z][a-z0-9-]*[ \t]*>[ \t\r]*$/) return 2
  if (l ~ /^<[a-z\/]/ && index(l, ">")) return 4
  if (l ~ /"/ || index(l, "\047")) return 4
  return 0
}
# indent(str): the width in columns of the leading white space (a tab goes to the next multiple of 4)
function indent(str) { return wsw(str, 0) }
# wsw(str, col0): the width of the leading white space of str when str starts at column col0
function wsw(str, col0,   i, c, w) {
  w = 0
  for (i = 1; i <= length(str); i++) { c = substr(str, i, 1); if (c == " ") w++; else if (c == "\t") w += 4 - ((col0 + w) % 4); else break }
  return w
}
# xtab(str): the leading white space with its tabs expanded to 4-column stops (so a tab never leaves a part-used tab behind when columns are removed)
function xtab(str,   i, c, w) {
  w = 0
  for (i = 1; i <= length(str); i++) { c = substr(str, i, 1); if (c == " ") w++; else if (c == "\t") w += 4 - (w % 4); else break }
  return sprintf("%" w "s", "") substr(str, i)
}
# strip_cols(str, n): remove n columns of leading white space
function strip_cols(str, n,   i, c, w) {
  w = 0
  for (i = 1; i <= length(str) && w < n; i++) { c = substr(str, i, 1); if (c == " ") w++; else if (c == "\t") w += 4 - (w % 4); else break }
  return substr(str, i)
}
# The container model: ci[1..d] are the content columns of the open list items (a stack). A line first closes the items it is not
# indented into (unless it is a lazy continuation of a paragraph), then may open items (a marker, also `- - x`) and then a fence.
# A fence inside items ends where its innermost item ends: a non-blank line indented less than fcind.
{ s = $0; if (NR == 1) sub(/^\357\273\277/, "", s)
  s = xtab(s)
  blank = (s ~ /^[ \t\r]*$/)
  if (s ~ /\r./) rawseen = 1   # a lone CR inside a line is a line ending for CommonMark but not for awk: the line model is wrong from here on, refuse
  if (fence != "" && flist && !blank && indent(s) < fcind) fence = ""
  if (fence == "") {
    if (blank) { para = 0; qp = 0; htmlblk = 0; if (lastempty && d > 0) d--; lastempty = 0 }
    else if (htmlblk) {   # a top-level HTML block is raw text up to the next blank line: nothing in it opens a list or a fence; a raw-type start still counts
      hs = s; sub(/^[ \t]+/, "", hs)
      k = htmlkind(hs, 0); if (k == 1 || k == 4) rawseen = 1
      next
    }
    else {
      ind = indent(s); d0 = d
      while (d > 0 && ci[d] > ind) d--
      base = (d > 0) ? ci[d] : 0
      fl = (d > 0) ? strip_cols(s, base) : s
      lead = 0; while (substr(fl, lead + 1, 1) == " ") lead++
      code = (substr(fl, 1, 1) == "\t" || lead >= 4)
      ismk = 0; bs = 0; opened = 0; empty = 0; und = 0; hk = 0; x5 = 0
      if (!code) {
        fl = substr(fl, lead + 1); col = base + lead
        # a line of only = or only - under a paragraph of the same container is a setext underline (it never opens a list item)
        if (para && d == d0 && (fl ~ /^=+[ \t\r]*$/ || fl ~ /^-+[ \t\r]*$/)) und = 1
        # after a BLOCK QUOTE paragraph such a line is not an underline (it is lazy text, or `-` an empty item): parsers differ (pandoc reads `===` as an underline), so refuse; `---` is a break for all
        if (und && qp && !isbreak(fl)) rawseen = 1
        if (!isbreak(fl) && !und) {
          while (!isbreak(fl) && match(fl, /^([-*+]|[0-9]+[.)])/)) {
            mw = RLENGTH; mtxt = substr(fl, 1, mw)
            if (mtxt ~ /^[0-9]/ && mw - 1 > 9) break
            r = substr(fl, mw + 1); sub(/\r$/, "", r)
            if (r != "" && r !~ /^[ \t]/) break
            # CommonMark keeps an empty or non-1 ordered marker as paragraph text after a quote paragraph; markdown-it ends the quote there: refuse from here on
            if (qp && para && !ismk && (r ~ /^[ \t]*$/ || (mtxt ~ /^[0-9]/ && mtxt !~ /^0*1[.)]$/))) rawseen = 1
            if (para && d == d0 && !ismk && (r ~ /^[ \t]*$/ || (mtxt ~ /^[0-9]/ && mtxt !~ /^0*1[.)]$/))) break
            sp = wsw(r, col + mw)
            if (r ~ /^[ \t]*$/) { w = 1; fl = ""; empty = 1 }
            else if (sp >= 5) { w = 1; fl = "x"; x5 = 1 }
            else { w = sp; fl = r; sub(/^[ \t]+/, "", fl) }
            d++; ci[d] = col + mw + w; col = ci[d]; ismk = 1
            if (x5 || empty) break
          }
        }
        if (ismk) bs = 1
        if (match(fl, /^(```+|~~~+)/)) {
          c = substr(fl, 1, 1); n = RLENGTH; rest = substr(fl, n + 1)
          if (!(c == "`" && index(rest, "`"))) { fence = c; flen = n; flist = (d > 0); fcind = (d > 0) ? ci[d] : 0; para = 0; lastempty = 0; next }
        }
        if (linkdef(fl)) rawseen = 1   # a link reference definition (or anything that can start one) is not modelled: refuse
        hk = htmlkind(fl, (!ismk && para))
        if (hk == 1 || hk == 4 || (hk == 2 && d > 0)) rawseen = 1; else if (hk == 2) htmlblk = 1
        if (isheading(fl) || fl ~ /^>/ || isbreak(fl) || hk == 1 || hk == 2 || hk == 3) bs = 1
      }
      if (!bs && para && d < d0) d = d0
      lastempty = (ismk && empty)
      # a paragraph opens only on text: a heading, a break, a quote or an HTML block is none, so the next unindented line closes the item
      # (a plain text line without `>` after a quote paragraph is a lazy continuation: the quote paragraph stays open, so a later underline or empty / non-1 marker is refused as well)
      if (!code && !(qp && para && !ismk && !und && hk == 0 && !isheading(fl) && !isbreak(fl) && fl !~ /^>/)) qp = 0
      # a block quote inside a list item, or a fence inside any quote, ends the lazy-continuation model: refuse from here on (a quote whose last line is not paragraph text, such as code, a heading or a nested item, closes the item for a following unindented line in CommonMark)
      if (!code && fl ~ /^>/ && (d > 0 || qrefuse(fl))) rawseen = 1
      if (ismk) para = (!empty && !x5 && !(isheading(fl) || isbreak(fl) || hk == 1 || hk == 2 || hk == 3))   # a quote in an item is refused above (rawseen), its paragraph state is moot
      else if (code) { if (!para) para = 0 }
      else if (fl ~ /^>/) { para = qpara(fl); qp = para }
      else if (und || isheading(fl) || isbreak(fl) || hk == 1 || hk == 2 || hk == 3) para = 0
      else para = 1
    }
  } else {
    u = s
    if (flist) { u = strip_cols(u, fcind); sub(/^ ? ? ?/, "", u) } else sub(/^ ? ? ?/, "", u)
    if (match(u, /^(```+|~~~+)/) && substr(u, 1, 1) == fence && RLENGTH >= flen && substr(u, RLENGTH + 1) ~ /^[ \t\r]*$/) { fence = ""; para = 0; next }
  }
  if (fence != "" || rawseen || htmlblk) next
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
# ── the hook-command recogniser (a CLOSED list: refusing too much is the safe side) ──────────────────────────────────────────
# A registered command is accepted ONLY when it is (a) byte for byte a form declared in config/ctx_hook_commands.tsv, or (b) one of the
# templates below. There is no shell parsing: anything that is not exactly one of these is refused, so a command that does not run
# the hook can never be accepted by a parser gap.
#   (b) [timeout <N>[s|m|h|d] ] (N a whole number from 1, no fraction)<bash|sh|python3|node> <PATH>      one line, single spaces, no flag of any kind
#       PATH = "$CLAUDE_PROJECT_DIR/<rel>" | $CLAUDE_PROJECT_DIR/<rel> | <rel>   (also the ${CLAUDE_PROJECT_DIR} spelling)
#       The interpreter must fit the file name: bash|sh with .sh or .bash, python3 with .py, node with .js, .mjs or .cjs.
#       <rel> holds only letters, digits and _ . / -, contains the marker, no `..`, no `//`, no leading `.` or `/`; it is relative to the
#       PROJECT ROOT (as the hook runs), so a path that exists only inside the constitution checkout is refused unless <rel> names it
#       with the checkout prefix; the file must exist there. With a declared table the file must be one the table declares.
# Refused: newlines, backslashes, quotes other than the one pair around PATH, every operator and substitution (; & | < > ( ) ` ! # *
# ? [ ] { } ~ =), `command`, `exec`, `nohup`, `env`, `nice`, VAR=value, `cd`, a flag of timeout or of the interpreter (bash --version, -s, -D,
# -n, -c, -e, python3 -V, -h, -c, -m, node --check, -v, -e, -p), a non-numeric or missing duration, a single-quoted $CLAUDE_PROJECT_DIR.
HOOK_TABLE_NOTE=0
# hook_tied COMMAND PATH — PATH occurs in COMMAND as a whole token: before it nothing, a space, a quote or a slash, after it nothing, a space
# or a quote (so a row for `a.sh` is not tied by a command that names `a.sh.bak`)
hook_tied() {
  local rest="$1" needle="$2" before after
  while [[ "$rest" == *"$needle"* ]]; do
    before="${rest%%"$needle"*}"; after="${rest#*"$needle"}"
    case "${before: -1}" in ''|' '|'"'|/) case "${after:0:1}" in ''|' '|'"') return 0 ;; esac ;; esac
    rest="$after"
  done
  return 1
}
# hook_table_rows — prints "EVENT<TAB>COMMAND<TAB>FILE" for every valid row of config/ctx_hook_commands.tsv with {REL} expanded. A row is
# valid when EVENT, COMMAND and FILE are non-empty, COMMAND is one line that CONTAINS "<rel>/<FILE>" (the file is tied to the command: a row
# `true` with FILE Constitution.md is ignored), and FILE is relative without `..`. A CRLF table is tolerated (a trailing CR is cut off the FILE
# column); a last row without a newline is read. An ignored row is reported once on stderr. Exit 1 when the table is absent.
hook_table_rows() {
  local f="$CONST/config/ctx_hook_commands.tsv" e cmd file bad=0
  [ -f "$f" ] && [ -r "$f" ] || return 1
  while IFS=$'\t' read -r e cmd file || [ -n "$e$cmd$file" ]; do
    file="${file%$'\r'}"
    case "$e" in ''|'#'*) continue ;; esac
    cmd="${cmd//\{REL\}/$REL}"
    if [ -n "$cmd" ] && [ -n "$file" ] && [[ "$file" != /* ]] && [[ "$file" != *..* ]] && [[ "$cmd" != *[$'\r']* ]] && hook_tied "$cmd" "$REL/$file"; then
      printf '%s\t%s\t%s\n' "$e" "$cmd" "$file"
    else bad=1; fi
  done <"$f"
  if [ "$bad" = 1 ] && [ "$HOOK_TABLE_NOTE" = 0 ]; then HOOK_TABLE_NOTE=1; err "note: a row of $f was ignored (it needs EVENT, COMMAND and FILE separated by tabs, and COMMAND must name $REL/<FILE>)"; fi
  return 0
}
# hook_exact_ok COMMAND EVENT — byte for byte a declared form for that event; the declared file exists (constitution-relative)
hook_exact_ok() {
  local e cmd file rows
  [ -n "$2" ] && [[ "$1" != *[$'\n\r']* ]] || return 1
  rows="$(hook_table_rows)" || return 1
  while IFS=$'\t' read -r e cmd file; do
    [ -n "$e" ] || continue
    if [ "$e" = "$2" ] && [ "$cmd" = "$1" ] && [ -f "$CONST/$file" ] && [ -r "$CONST/$file" ]; then return 0; fi
  done <<<"$rows"
  return 1
}
# hook_template_ok COMMAND — the closed template (b) above
hook_template_ok() {
  local c="$1" p rel intr rows e cmd file decl=0 hit=0
  local re_cmd='^(timeout [1-9][0-9]*[smhd]? )?(bash|sh|python3|node) (.+)$'
  local re_q='^"(\$CLAUDE_PROJECT_DIR|\$\{CLAUDE_PROJECT_DIR\})/([A-Za-z0-9_][A-Za-z0-9_./-]*)"$'
  local re_u='^(\$CLAUDE_PROJECT_DIR|\$\{CLAUDE_PROJECT_DIR\})/([A-Za-z0-9_][A-Za-z0-9_./-]*)$'
  local re_r='^[A-Za-z0-9_][A-Za-z0-9_./-]*$'
  [[ "$c" != *[$'\n\r\t\\']* ]] || return 1
  [[ "$c" =~ $re_cmd ]] || return 1
  intr="${BASH_REMATCH[2]}"; p="${BASH_REMATCH[3]}"
  if   [[ "$p" =~ $re_q ]]; then rel="${BASH_REMATCH[2]}"
  elif [[ "$p" =~ $re_u ]]; then
    rel="${BASH_REMATCH[2]}"
    # an unquoted expansion of a project path with a special character would split or glob; the harness may hand the hook the path as the operator
    # typed it or through a symlink, so the path as given, the logical path and the resolved path are all tested
    [[ "$ROOT$ROOT_ARG$ROOT_LOGICAL" =~ [^A-Za-z0-9_./:@%+,=-] ]] && return 1
  elif [[ "$p" =~ $re_r ]]; then rel="$p"
  else return 1; fi
  [[ "$rel" == *"$MARK"* ]] || return 1
  case "$intr:$rel" in bash:*.sh|bash:*.bash|sh:*.sh|python3:*.py|node:*.js|node:*.mjs|node:*.cjs) ;; *) return 1 ;; esac   # the interpreter must fit the file
  case "$rel" in *..*|*//*) return 1 ;; esac
  [ -f "$ROOT/$rel" ] && [ -r "$ROOT/$rel" ] || return 1
  if [ -f "$CONST/config/ctx_hook_commands.tsv" ]; then   # a table exists: the file must be one it declares (a broken table declares nothing: refuse)
    rows="$(hook_table_rows)" || return 1
    while IFS=$'\t' read -r e cmd file; do
      [ -n "$e" ] || continue
      decl=1; [ "$REL/$file" = "$rel" ] && hit=1
    done <<<"$rows"
    [ "$decl" = 1 ] && [ "$hit" = 1 ] || return 1
  fi
  return 0
}
# hook_command_ok COMMAND [EVENT] — the declared exact form for EVENT, or a closed template
hook_command_ok() { hook_exact_ok "$1" "${2:-}" || hook_template_ok "$1"; }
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
      done < <(jq -r --arg e "$ev" '(.hooks[$e] // [])[]? | (.hooks // [])[]? | (.command // empty) | select(type == "string" and (test("[\\n\\r]") | not) and (contains("\u0000") | not))' "$s" 2>/dev/null)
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
  local from="$1" to="$2" op="$3" n total eol heol sd mode lastnl before after hadhead=0 stamp bak bom="" off len size taillen ins inslen tsha tsize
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
