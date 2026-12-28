#!/usr/bin/env bash
# scripts/gates/cm_carrier_script_classes.sh
#
# Purpose : CM-CARRIER-SCRIPT-CLASSES (context-efficiency WP5a follow-up FU-WP5A-F7). Proves that every
#           tracked file under scripts/, tests/, skills/, plugins/, .pi/ or templates/ that names a
#           governance carrier by literal name, or reaches carriers through a carrier list (carrier_forms,
#           anchor_block_carriers, canonical_mirror_lockstep, carriers/full, carrier_body, agent_carriers),
#           has exactly one row in config/context/carrier_script_classes.tsv, with a class from a closed set, a target, a
#           WP5b verdict derived from them, and an evidence line that really names a carrier. UNCLASSIFIED
#           is a FAIL. The rows that say `adapt` are the scripts WP5b must change before a root carrier
#           body can be a pointer (--list-adapt prints them). The census is whole-tree for code kinds
#           (any directory except submodules/); the reviewed adapt set is pinned in
#           config/context/carrier_adapt_pinned.txt, so relabelling a pinned row fixture/none FAILs.
# Usage   : bash scripts/gates/cm_carrier_script_classes.sh [--root DIR] [--tsv FILE] [--pinned FILE] [--list-adapt]
# Inputs  : <root>/config/context/carrier_script_classes.tsv, the tracked files under the six census
#           directories of <root>.
# Outputs : one FAIL line per defect, then a verdict line. --list-adapt: the adapt rows, TAB-separated.
# Exit    : 0 PASS | 1 FAIL | 2 BLIND (a control needle failed, no git work tree, or the data file is
#           absent or unreadable) | 64 usage.
# Rules   : the census is a literal-name grep (control-needled, §11.4.273: a known carrier-naming file must
#           be found and a fabricated path must not). wp5b is derived: class in reads-carrier-text,
#           writes-carrier or generator with target canonical-root gives adapted-wp5a when the file
#           sources the carrier_body helper or calls it with an argument (a bare word or comment is not use) and adapt otherwise; every other row gives none. A file classified
#           only-names-path must have no non-comment line that copies, cats, seds, hashes, compares or
#           opens a carrier (floor check). Never guesses a class (§11.4.6).
# Side-effects: none (read-only).
# Deps    : bash, awk, git, grep.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5a, WP5b), §11.4.6, §11.4.201,
#             §11.4.273, docs/scripts/cm_carrier_script_classes.md.
# Classification: universal (§11.4.17).
set -uo pipefail
GATE="CM-CARRIER-SCRIPT-CLASSES"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"; TSV=""; PIN=""; LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "usage: --root DIR" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
    --tsv) [ $# -ge 2 ] || { echo "usage: --tsv FILE" >&2; exit 64; }; TSV="$2"; shift 2 ;;
    --pinned) [ $# -ge 2 ] || { echo "usage: --pinned FILE" >&2; exit 64; }; PIN="$2"; shift 2 ;;
    --list-adapt) LIST=1; shift ;;
    -h|--help) sed -n 2,30p "$0"; exit 0 ;;
    *) echo "usage: $0 [--root DIR] [--tsv FILE] [--pinned FILE] [--list-adapt]" >&2; exit 64 ;;
  esac
done
[ -n "$TSV" ] || TSV="$ROOT/config/context/carrier_script_classes.tsv"
[ -n "$PIN" ] || PIN="$ROOT/config/context/carrier_adapt_pinned.txt"
blind() { echo "$GATE: BLIND -- $*" >&2; exit 2; }
[ -d "$ROOT" ] || blind "root $ROOT is not a directory"
[ -r "$TSV" ] || blind "data file $TSV is absent or unreadable (an absent classification is not 'nothing to check')"
[ -r "$PIN" ] || blind "pinned adapt list $PIN is absent or unreadable"
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || blind "$ROOT is not a git work tree (the census is git ls-files)"

NAMES='(CLAUDE|AGENTS|GEMINI|QWEN)\.md'
READERS='carrier_forms|anchor_block_carriers|canonical_mirror_lockstep|carriers/full|carrier_body|agent_carriers'
EVID="$NAMES|$READERS"
# A carrier named without ".md" (a bare-name list such as for n in CLAUDE AGENTS GEMINI QWEN) in code.
PAIR='\b(CLAUDE|AGENTS|GEMINI|QWEN)\b.*\b(CLAUDE|AGENTS|GEMINI|QWEN)\b'
DIRS="scripts tests skills plugins .pi templates"
CODEX="*.sh *.py *.go *.ts *.mjs *.js *.awk *.pl *.rb"
TMP="$(mktemp -d)" || blind "mktemp failed"
trap 'rm -rf "${TMP:?}"' EXIT

# Census (git grep over tracked files; a deleted-but-tracked path is skipped). Three passes, no directory
# allowlist for code: (A) every tracked file of any kind under the six directories that names a carrier or a
# carrier list; (B) every tracked code-kind file (extensions in CODEX) ANYWHERE except submodules/ that does;
# (C) every code-kind file that names two carriers by bare name. Disclosed exclusions: submodules/ (third-party
# or separately governed trees), non-code kinds outside the six directories (prose, evidence logs, data), code
# without a CODEX extension outside the six directories, and carriers named by a dynamically built string.
CODEPS=()
set -f; for e in $CODEX; do CODEPS+=(":(glob)**/$e" "$e"); done; set +f
{
  # shellcheck disable=SC2086
  git -C "$ROOT" grep -lIE -e "$EVID" -- $DIRS ':(exclude)submodules' 2>/dev/null
  git -C "$ROOT" grep -lIE -e "$EVID" -- "${CODEPS[@]}" ':(exclude)submodules' 2>/dev/null
  git -C "$ROOT" grep -lIE -e "$PAIR" -- "${CODEPS[@]}" ':(exclude)submodules' 2>/dev/null
} | LC_ALL=C sort -u > "$TMP/census0"
while IFS= read -r f; do [ -f "$ROOT/$f" ] && printf '%s\n' "$f"; done < "$TMP/census0" > "$TMP/census"
# Control needles (§11.4.273): the census must find files known to read a carrier, and not a fabricated path.
for n in scripts/gates/lib/carrier_body.sh scripts/gates/cm_anchor_block_integrity.sh progressive/validate_structure.py scripts/render/render-governance-twins.sh; do
  if [ -f "$ROOT/$n" ]; then grep -qx "$n" "$TMP/census" || blind "control needle: the census missed $n"; fi
done
grep -qx 'scripts/no_such_file_for_the_needle.sh' "$TMP/census" && blind "control needle: the census found a fabricated path"
[ -s "$TMP/census" ] || blind "the census is empty: a tree whose scripts name no carrier cannot be told from a blind census"

# Rows: skip comments and blanks.
awk -F'\t' '/^[[:space:]]*#/ || /^[[:space:]]*$/ {next} {print}' "$TSV" > "$TMP/rows"
FAILS=0
fail() { if [ "$LIST" = 1 ]; then echo "FAIL $GATE: $*" >&2; else echo "FAIL $GATE: $*"; fi; FAILS=$((FAILS+1)); }

awk -F'\t' '{print $1}' "$TMP/rows" | LC_ALL=C sort > "$TMP/rowpaths"
uniq "$TMP/rowpaths" > "$TMP/rowuniq"
dups="$(uniq -d "$TMP/rowpaths")"
[ -z "$dups" ] || { printf '%s\n' "$dups" > "$TMP/l"; while IFS= read -r p; do fail "duplicate row for $p"; done < "$TMP/l"; }
missing="$(LC_ALL=C comm -23 "$TMP/census" "$TMP/rowuniq")"
[ -z "$missing" ] || { printf '%s\n' "$missing" > "$TMP/l"; while IFS= read -r p; do fail "no row for $p (it names a carrier or a carrier list and is unclassified)"; done < "$TMP/l"; }
stale="$(LC_ALL=C comm -13 "$TMP/census" "$TMP/rowuniq")"
[ -z "$stale" ] || { printf '%s\n' "$stale" > "$TMP/l"; while IFS= read -r p; do fail "stale row for $p (it no longer names a carrier or a carrier list, or is not tracked)"; done < "$TMP/l"; }

# A file really uses the carrier_body helper only when a non-comment line sources it or calls it with an argument,
# or (embedded Python) joins/executes the path carrier_body.sh. A bare word in a comment or a string is not use.
SH_USE='(^|[;&[:space:](])(\.|source)[[:space:]]+[^#]*carrier_body\.sh|(^|[;&|(`{[:space:]]|\$\()carrier_body[[:space:]]+["$]'
PY_USE='(join|subprocess|check_output|run|Popen|bash|source)[^#]*carrier_body\.sh'
uses_carrier_body() {
  # no `grep -v | grep -q` pipe: under pipefail the early exit of grep -q (SIGPIPE) turns a hit into a miss on big files
  # whole-line comments and trailing " # ..." comments are dropped before the test
  grep -vE '^[[:space:]]*(#|//)' "$1" 2>/dev/null | sed -E 's/[[:space:]]+#.*$//' > "$TMP/code_lines"
  grep -qE -e "$SH_USE" -e "$PY_USE" "$TMP/code_lines"
}
# Reads of a carrier by tools other than cp/cat: grep, head, awk, sed, wc and friends.
READ_TOOLS='(^|[^[:alnum:]_])(cp|cat|sed|sha256sum|md5sum|cmp|diff|grep|egrep|head|tail|awk|wc|cut|od|xxd|pandoc|mv|ln|tee|stat)[[:space:]]+([^|;&'"'"']*[[:space:]"/=])?(CLAUDE|AGENTS|GEMINI|QWEN)\.md|<[[:space:]]*[^|;&]*(CLAUDE|AGENTS|GEMINI|QWEN)\.md|read_text|open\(|readFileSync|os\.Open|ReadFile'
# A real root carrier named through a variable that points at the real tree (not at a fixture): $REAL/CLAUDE.md,
# $REPO_ROOT/$n.md, $LAYOUT_SRC_ROOT/$f (the loop variable may hold a carrier name).
REALPATH='\$\{?[A-Z_]*(REAL|REPO|SRC|CONST)[A-Z_]*\}?/+(\.\./)*(carriers/full/)?(\$\{?[A-Za-z_]+\}?(\.full)?(\.md)?|(CLAUDE|AGENTS|GEMINI|QWEN)\.md)'
REAL_READ='(^|[^[:alnum:]_])(cp|cat|sed|sha256sum|md5sum|cmp|diff|grep|egrep|head|tail|awk|wc|cut|od|xxd|pandoc|mv|ln|tee|stat|rsync)[[:space:]]+[^|;&]*('"$REALPATH"')|<[[:space:]]*"?('"$REALPATH"')'


CLASSES=" reads-carrier-text writes-carrier generator only-names-path test-fixture "
TARGETS=" canonical-root consumer fixture none "
WPS=" adapt adapted-wp5a none "
while IFS=$'\t' read -r path cls tgt wp line reason extra; do
  [ -n "$path" ] || continue
  if [ -n "${extra:-}" ] || [ -z "${reason:-}" ]; then fail "$path: a row has exactly six non-empty fields"; continue; fi
  if [ "$cls" = "UNCLASSIFIED" ]; then fail "$path: class UNCLASSIFIED"; continue; fi
  case "$CLASSES" in *" $cls "*) ;; *) fail "$path: class '$cls' is not in the closed set"; continue ;; esac
  case "$TARGETS" in *" $tgt "*) ;; *) fail "$path: target '$tgt' is not in the closed set"; continue ;; esac
  case "$WPS" in *" $wp "*) ;; *) fail "$path: wp5b '$wp' is not in the closed set"; continue ;; esac
  [ -f "$ROOT/$path" ] || continue
  case "$line" in ''|*[!0-9]*) fail "$path: line '$line' is not a number"; continue ;; esac
  txt="$(sed -n "${line}p" "$ROOT/$path")"
  printf '%s' "$txt" | grep -qE -e "$EVID" -e "$PAIR" || fail "$path: line $line does not name a carrier or a carrier list"
  # derived wp5b
  want=none
  case "$cls" in reads-carrier-text|writes-carrier|generator)
    if [ "$tgt" = canonical-root ]; then
      if uses_carrier_body "$ROOT/$path"; then want=adapted-wp5a; else want=adapt; fi
    fi ;; esac
  [ "$wp" = "$want" ] || fail "$path: wp5b is '$wp' but class $cls + target $tgt give '$want'"
  # floor (scripts only, not data files): an only-names-path file must not read a carrier in code by any tool
  if [ "$cls" = only-names-path ] && case "$path" in *.sh|*.py) true ;; *) false ;; esac; then
    bad="$(grep -nE -- "$NAMES" "$ROOT/$path" | grep -vE '^[0-9]+:[[:space:]]*(#|//)' | grep -E -- "$READ_TOOLS" | head -n1)"
    [ -z "$bad" ] || fail "$path: classified only-names-path but a code line reads a carrier: $(printf '%s' "$bad" | cut -c1-100)"
  fi
  # relabelled real reader (F3a): a test-fixture, consumer, fixture or none row must not read a real root carrier
  if [ "$tgt" != canonical-root ] && case "$path" in *.sh|*.py) true ;; *) false ;; esac; then
    bad="$(grep -nE -- "$REAL_READ" "$ROOT/$path" | grep -vE '^[0-9]+:[[:space:]]*(#|//)' | head -n1)"
    [ -z "$bad" ] || fail "$path: row says target $tgt but a code line reads a real root carrier: $(printf '%s' "$bad" | cut -c1-100)"
  fi
done < "$TMP/rows"

# Pinned reviewed adapt set (R2-2): a canonical-root reader/writer/generator is part of the reviewed set only when
# listed in the pinned file; a pinned path must keep a canonical-root row labelled adapt or adapted-wp5a, so
# relabelling it as fixture/none, or dropping its row, needs an explicit change of the pinned file.
grep -vE '^[[:space:]]*(#|$)' "$PIN" | LC_ALL=C sort -u > "$TMP/pinned"
while IFS= read -r p; do
  awk -F'\t' -v p="$p" '$1==p && $3=="canonical-root" && ($4=="adapt"||$4=="adapted-wp5a") {f=1} END{exit f?0:1}' "$TMP/rows" \
    || fail "$p: pinned as a reviewed adapt row but its row is missing or no longer canonical-root adapt/adapted-wp5a"
done < "$TMP/pinned"
awk -F'\t' '$4=="adapt"{print $1}' "$TMP/rows" | LC_ALL=C sort -u > "$TMP/adaptrows"
unpinned="$(LC_ALL=C comm -13 "$TMP/pinned" "$TMP/adaptrows")"
[ -z "$unpinned" ] || { printf '%s\n' "$unpinned" > "$TMP/l"; while IFS= read -r p; do fail "$p: an adapt row that is not in the pinned reviewed set"; done < "$TMP/l"; }

if [ "$LIST" = 1 ]; then
  if [ "$FAILS" -gt 0 ]; then echo "FAIL $GATE: $FAILS defect(s); the adapt list is not trustworthy" >&2; exit 1; fi
  awk -F'\t' '$4=="adapt"' "$TMP/rows" | LC_ALL=C sort
  exit 0
fi
total="$(wc -l < "$TMP/census" | tr -d ' ')"
if [ "$FAILS" -eq 0 ]; then echo "PASS $GATE: $total files classified"; exit 0; fi
echo "FAIL $GATE: $FAILS defect(s) over $total census files"; exit 1
