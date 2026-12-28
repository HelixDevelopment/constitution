#!/usr/bin/env bash
# scripts/context/thin_tree_matrix.sh
#
# Purpose : context-efficiency WP5b proof: run a list of test scripts on a FULL tree and on a THINNED tree
#           of one committed revision, each in a throwaway `git clone --no-local` with the origin remote
#           removed, and print one TSV line per script and state, so a script that passes full and fails thin
#           is a thin-carrier regression. The thin clone gets all four carriers generated as the thin form AND
#           that change COMMITTED in the clone, so a script that reads carriers through HEAD, `git archive`,
#           `git show` or a further clone sees the thin text too (an uncommitted flip proves nothing for them).
# Usage   : bash scripts/context/thin_tree_matrix.sh --list FILE [--rev REF] [--cap SECONDS] [--form core|cards]
#                                                    [--out FILE] [--known FILE]
#           --list : one repository-relative script path per line (# comments allowed). Empty = error.
#           --rev  : revision to clone (default HEAD of this tree). --cap: seconds per run (default 900).
#           --known: TSV `script<TAB>rc<TAB>reason` of diagnosed failures that are the same on both trees; a row
#                    whose rc matches the observed common rc is reported BOTH-FAIL-DIAGNOSED.
# Inputs  : this repository (read-only; the clone is made from its object store), the list.
# Outputs : TSV on stdout (and --out): a header line with the full-tree revision AND the thin commit; one line
#           per script and state (script, state, rc, seconds, last output line); then one VERDICT line per
#           script: SAME-PASS, THIN-ONLY-FAIL (regression), FULL-ONLY-FAIL, BOTH-FAIL-SAME-RC (unexplained),
#           BOTH-FAIL-DIAGNOSED (listed in --known with that rc), BOTH-FAIL-DIFFERENT-RC, SKIPPED (rc 77 on
#           either side), CAPPED (cap hit on either side), MISSING (the script is not in the revision).
# Exit    : 0 every verdict is SAME-PASS or BOTH-FAIL-DIAGNOSED | 1 at least one THIN-ONLY-FAIL | 3 any other
#           verdict (CAPPED, SKIPPED, MISSING, FULL-ONLY-FAIL, BOTH-FAIL-SAME-RC, BOTH-FAIL-DIFFERENT-RC): the
#           matrix has no clean answer for it | 2 environment or usage (no clone, generator failed, empty or
#           unreadable list, bad option).
# Side-effects: two clones of the repository under TMPDIR (removed on exit with safe deletion); the real
#           carriers of the source tree are never changed. Runs use a fake HOME and a scrubbed PATH.
# Deps    : bash, git, python3, timeout, nice, scripts/context/carrier_generate.py. Env MATRIX_EXTRA_PATH=DIR[:DIR]
#           appends directories to the scrubbed PATH of every run (for a tool outside /usr/bin:/bin); default none.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5b), §11.4.201, §11.4.287,
#             docs/scripts/thin_tree_matrix.md.
# Classification: universal (§11.4.17).
set -uo pipefail
ARGS=("$@")
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$SELF/../.." && pwd)"; LIST=""; REV="HEAD"; CAP=900; FORM=cards; OUT=""; KNOWN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --list) LIST="$2"; shift 2 ;; --rev) REV="$2"; shift 2 ;; --cap) CAP="$2"; shift 2 ;;
    --form) FORM="$2"; shift 2 ;; --out) OUT="$2"; shift 2 ;; --known) KNOWN="$2"; shift 2 ;;
    *) echo "unknown argument $1" >&2; exit 2 ;;
  esac
done
if [ -n "$OUT" ] && [ -z "${TTM_TEE:-}" ]; then TTM_TEE=1 bash "${BASH_SOURCE[0]}" "${ARGS[@]}" | tee "$OUT"; exit "${PIPESTATUS[0]}"; fi
[ -n "$LIST" ] && [ -r "$LIST" ] || { echo "need --list FILE" >&2; exit 2; }
case "$FORM" in core|cards) ;; *) echo "bad --form" >&2; exit 2 ;; esac
case "$CAP" in ''|*[!0-9]*) echo "bad --cap" >&2; exit 2 ;; esac
[ -z "$KNOWN" ] || [ -r "$KNOWN" ] || { echo "--known file unreadable" >&2; exit 2; }
grep -qvE '^[[:space:]]*(#|$)' "$LIST" || { echo "the list $LIST has no script: refusing an empty matrix" >&2; exit 2; }

W="$(mktemp -d "${TMPDIR:-/tmp}/thintree.XXXXXX")" || exit 2
. "$SRC/scripts/lib/safe_rm.sh" 2>/dev/null || true
cleanup() { chmod -R u+w "${W:?}" 2>/dev/null; if type safe_rm_rf >/dev/null 2>&1; then safe_rm_rf "${W:?}"; else rm -rf -- "${W:?}"; fi; }   # tests may leave read-only Go module caches under TMPDIR=$W
trap cleanup EXIT
sha="$(git -C "$SRC" rev-parse "$REV")" || exit 2
for st in full thin; do
  git clone -q --no-local "$SRC" "$W/$st" 2>&1 | tail -2
  git -C "$W/$st" checkout -q "$sha" 2>&1 | tail -1
  git -C "$W/$st" remote remove origin 2>/dev/null
  [ -f "$W/$st/Constitution.md" ] || { echo "clone $st failed" >&2; exit 2; }
done
(cd "$W/thin" && env -i HOME="$W/h" PATH=/usr/bin:/bin python3 -I scripts/context/carrier_generate.py --form "$FORM" --carrier all --write) \
  || { echo "carrier_generate failed in the thin clone" >&2; exit 2; }
git -C "$W/thin" add -A >/dev/null 2>&1
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$W/thin" -c user.name=matrix -c user.email=matrix@invalid commit -q --no-verify -m "thin carriers (matrix)" >/dev/null 2>&1 \
  || { echo "committing the thin carriers in the clone failed" >&2; exit 2; }
thin_commit="$(git -C "$W/thin" rev-parse HEAD)"
[ "$(git -C "$W/thin" status --porcelain | wc -l)" -eq 0 ] || { echo "the thin clone is not clean after the commit" >&2; exit 2; }
git -C "$W/thin" show HEAD:CLAUDE.md > "$W/head_claude.txt" 2>/dev/null   # no `| grep -q`: SIGPIPE under pipefail turns a hit into a miss
grep -q '^> Generated thin carrier' "$W/head_claude.txt" || { echo "HEAD of the thin clone does not carry the thin CLAUDE.md" >&2; exit 2; }
thin_bytes="$(wc -c < "$W/thin/CLAUDE.md")"; full_bytes="$(wc -c < "$W/full/CLAUDE.md")"
printf '# rev %s thin-commit %s form %s CLAUDE.md full=%s thin=%s bytes\n' "$sha" "$thin_commit" "$FORM" "$full_bytes" "$thin_bytes"
rc_any=0
declare -A RC
while IFS= read -r s; do
  case "$s" in ''|'#'*) continue ;; esac
  if [ ! -f "$W/full/$s" ]; then printf '%s\tfull\t-\t0\tMISSING: not in the revision\n%s\tthin\t-\t0\tMISSING: not in the revision\n' "$s" "$s"; RC["$s/full"]=missing; RC["$s/thin"]=missing; continue; fi
  for st in full thin; do
    h="$(mktemp -d "$W/home.XXXXXX")"; t0=$(date +%s)
    case "$s" in *.py) runner=(python3) ;; *) runner=(bash) ;; esac
    last="$(cd "$W/$st" && timeout -k 10 "$CAP" env -i HOME="$h" TMPDIR="$W" PATH="/usr/bin:/bin${MATRIX_EXTRA_PATH:+:$MATRIX_EXTRA_PATH}" nice -n 15 "${runner[@]}" "$s" 2>&1 | tail -1 | tr '\t\n' '  ' | cut -c1-160; exit "${PIPESTATUS[0]}")"
    rc=$?
    printf '%s\t%s\t%s\t%s\t%s\n' "$s" "$st" "$rc" "$(( $(date +%s) - t0 ))" "$last"
    RC["$s/$st"]="$rc"
  done
done < "$LIST"
echo "# VERDICTS"
known_rc() { [ -n "$KNOWN" ] && awk -F'\t' -v s="$1" -v r="$2" '$1==s && $2==r {f=1} END{exit f?0:1}' "$KNOWN"; }
rc_any=0; rc_other=0
while IFS= read -r s; do
  case "$s" in ''|'#'*) continue ;; esac
  f="${RC[$s/full]:-?}"; t="${RC[$s/thin]:-?}"
  if [ "$f" = missing ]; then v=MISSING; rc_other=1
  elif [ "$f" = 124 ] || [ "$t" = 124 ] || [ "$f" = 137 ] || [ "$t" = 137 ]; then v=CAPPED; rc_other=1
  elif [ "$f" = 77 ] || [ "$t" = 77 ]; then v=SKIPPED; rc_other=1
  elif [ "$f" = "$t" ] && [ "$f" = 0 ]; then v=SAME-PASS
  elif [ "$f" = "$t" ]; then if known_rc "$s" "$f"; then v=BOTH-FAIL-DIAGNOSED; else v=BOTH-FAIL-SAME-RC; rc_other=1; fi
  elif [ "$f" = 0 ]; then v=THIN-ONLY-FAIL; rc_any=1
  elif [ "$t" = 0 ]; then v=FULL-ONLY-FAIL; rc_other=1
  else v=BOTH-FAIL-DIFFERENT-RC; rc_other=1; fi
  printf '# VERDICT %s: %s (full rc %s, thin rc %s)\n' "$s" "$v" "$f" "$t"
done < "$LIST"
[ "$rc_any" -eq 0 ] || exit 1
[ "$rc_other" -eq 0 ] || exit 3
exit 0
