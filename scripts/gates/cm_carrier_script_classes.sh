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
#           body can be a pointer (--list-adapt prints them).
# Usage   : bash scripts/gates/cm_carrier_script_classes.sh [--root DIR] [--tsv FILE] [--list-adapt]
# Inputs  : <root>/config/context/carrier_script_classes.tsv, the tracked files under the six census
#           directories of <root>.
# Outputs : one FAIL line per defect, then a verdict line. --list-adapt: the adapt rows, TAB-separated.
# Exit    : 0 PASS | 1 FAIL | 2 BLIND (a control needle failed, no git work tree, or the data file is
#           absent or unreadable) | 64 usage.
# Rules   : the census is a literal-name grep (control-needled, §11.4.273: a known carrier-naming file must
#           be found and a fabricated path must not). wp5b is derived: class in reads-carrier-text,
#           writes-carrier or generator with target canonical-root gives adapted-wp5a when the file
#           mentions carrier_body and adapt otherwise; every other row gives none. A file classified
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
ROOT="$(cd "$HERE/../.." && pwd)"; TSV=""; LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "usage: --root DIR" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
    --tsv) [ $# -ge 2 ] || { echo "usage: --tsv FILE" >&2; exit 64; }; TSV="$2"; shift 2 ;;
    --list-adapt) LIST=1; shift ;;
    -h|--help) sed -n 2,30p "$0"; exit 0 ;;
    *) echo "usage: $0 [--root DIR] [--tsv FILE] [--list-adapt]" >&2; exit 64 ;;
  esac
done
[ -n "$TSV" ] || TSV="$ROOT/config/context/carrier_script_classes.tsv"
blind() { echo "$GATE: BLIND -- $*" >&2; exit 2; }
[ -d "$ROOT" ] || blind "root $ROOT is not a directory"
[ -r "$TSV" ] || blind "data file $TSV is absent or unreadable (an absent classification is not 'nothing to check')"
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || blind "$ROOT is not a git work tree (the census is git ls-files)"

NAMES='(CLAUDE|AGENTS|GEMINI|QWEN)\.md'
READERS='carrier_forms|anchor_block_carriers|canonical_mirror_lockstep|carriers/full|carrier_body|agent_carriers'
EVID="$NAMES|$READERS"
DIRS="scripts tests skills plugins .pi templates"
TMP="$(mktemp -d)" || blind "mktemp failed"
trap 'rm -rf "${TMP:?}"' EXIT

# Census: tracked files under the census directories that name a carrier or a carrier list. A
# deleted-but-tracked path is skipped.
# shellcheck disable=SC2086
git -C "$ROOT" ls-files -z -- $DIRS | while IFS= read -r -d '' f; do
  [ -f "$ROOT/$f" ] && grep -qE -- "$EVID" "$ROOT/$f" 2>/dev/null && printf '%s\n' "$f"
done | LC_ALL=C sort > "$TMP/census"
# Control needles (§11.4.273): the census must find a file known to name a carrier, and not a fabricated path.
if [ -f "$ROOT/scripts/gates/lib/carrier_body.sh" ]; then
  grep -qx 'scripts/gates/lib/carrier_body.sh' "$TMP/census" || blind "control needle: the census missed scripts/gates/lib/carrier_body.sh"
fi
grep -qx 'scripts/gates/cm_anchor_block_integrity.sh' "$TMP/census" || [ ! -f "$ROOT/scripts/gates/cm_anchor_block_integrity.sh" ] || blind "control needle: the census missed scripts/gates/cm_anchor_block_integrity.sh (a reader that names no carrier)"
grep -qx 'scripts/no_such_file_for_the_needle.sh' "$TMP/census" && blind "control needle: the census found a fabricated path"
[ -s "$TMP/census" ] || blind "the census is empty: a tree whose scripts name no carrier cannot be told from a blind census"

# Rows: skip comments and blanks.
awk -F'\t' '/^[[:space:]]*#/ || /^[[:space:]]*$/ {next} {print}' "$TSV" > "$TMP/rows"
FAILS=0
fail() { echo "FAIL $GATE: $*"; FAILS=$((FAILS+1)); }

awk -F'\t' '{print $1}' "$TMP/rows" | LC_ALL=C sort > "$TMP/rowpaths"
uniq "$TMP/rowpaths" > "$TMP/rowuniq"
dups="$(uniq -d "$TMP/rowpaths")"
[ -z "$dups" ] || { printf '%s\n' "$dups" > "$TMP/l"; while IFS= read -r p; do fail "duplicate row for $p"; done < "$TMP/l"; }
missing="$(LC_ALL=C comm -23 "$TMP/census" "$TMP/rowuniq")"
[ -z "$missing" ] || { printf '%s\n' "$missing" > "$TMP/l"; while IFS= read -r p; do fail "no row for $p (it names a carrier or a carrier list and is unclassified)"; done < "$TMP/l"; }
stale="$(LC_ALL=C comm -13 "$TMP/census" "$TMP/rowuniq")"
[ -z "$stale" ] || { printf '%s\n' "$stale" > "$TMP/l"; while IFS= read -r p; do fail "stale row for $p (it no longer names a carrier or a carrier list, or is not tracked)"; done < "$TMP/l"; }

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
  printf '%s' "$txt" | grep -qE -- "$EVID" || fail "$path: line $line does not name a carrier or a carrier list"
  # derived wp5b
  want=none
  case "$cls" in reads-carrier-text|writes-carrier|generator)
    if [ "$tgt" = canonical-root ]; then
      if grep -q 'carrier_body' "$ROOT/$path"; then want=adapted-wp5a; else want=adapt; fi
    fi ;; esac
  [ "$wp" = "$want" ] || fail "$path: wp5b is '$wp' but class $cls + target $tgt give '$want'"
  # floor (scripts only, not data files): an only-names-path file must not copy, cat, sed, hash, compare or open a carrier in code
  if [ "$cls" = only-names-path ] && case "$path" in *.sh|*.py) true ;; *) false ;; esac; then
    bad="$(grep -nE -- "$NAMES" "$ROOT/$path" | grep -vE '^[0-9]+:[[:space:]]*(#|//)' | grep -E '(^|[^[:alnum:]_])(cp|cat|sed|sha256sum|cmp|diff)[[:space:]]|read_text|open\(' | head -n1)"
    [ -z "$bad" ] || fail "$path: classified only-names-path but a code line reads a carrier: $(printf '%s' "$bad" | cut -c1-100)"
  fi
done < "$TMP/rows"

if [ "$LIST" = 1 ]; then
  awk -F'\t' '$4=="adapt"' "$TMP/rows" | LC_ALL=C sort
  exit 0
fi
total="$(wc -l < "$TMP/census" | tr -d ' ')"
if [ "$FAILS" -eq 0 ]; then echo "PASS $GATE: $total files classified"; exit 0; fi
echo "FAIL $GATE: $FAILS defect(s) over $total census files"; exit 1
