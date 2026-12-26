#!/usr/bin/env bash
# scripts/context/thin_tree_matrix.sh
#
# Purpose : context-efficiency WP5b proof: run a list of test scripts on a FULL tree and on a THINNED tree
#           (all four carriers generated as the thin `cards` form) of one committed revision, each in a
#           throwaway `git clone --no-local` with the origin remote removed, and print one TSV line per
#           script and state, so a script that passes full and fails thin is a thin-carrier regression.
# Usage   : bash scripts/context/thin_tree_matrix.sh --list FILE [--rev REF] [--cap SECONDS] [--form core|cards] [--out FILE]
#           --list: one repository-relative script path per line (# comments allowed).
#           --rev : revision to clone (default HEAD of this tree). --cap: seconds per run (default 900).
# Inputs  : this repository (read-only; the clone is made from its object store), the list.
# Outputs : TSV on stdout (and --out): script, state, rc, seconds, last output line; then one VERDICT
#           line per script: SAME (rc equal), THIN-ONLY-FAIL, FULL-ONLY-FAIL, BOTH-FAIL (not thin related,
#           the same rc and the same last line is not required), or CAPPED when either run hit the cap.
# Exit    : 0 matrix printed | 1 at least one THIN-ONLY-FAIL | 2 environment (no clone, generator failed).
# Side-effects: two clones of the repository under TMPDIR (removed on exit with safe deletion); the real
#           carriers of the source tree are never changed. Runs use a fake HOME and a scrubbed PATH.
# Deps    : bash, git, python3, timeout, nice, scripts/context/carrier_generate.py.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP5b), §11.4.201, §11.4.287,
#             docs/scripts/thin_tree_matrix.md.
# Classification: universal (§11.4.17).
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$SELF/../.." && pwd)"; LIST=""; REV="HEAD"; CAP=900; FORM=cards; OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --list) LIST="$2"; shift 2 ;; --rev) REV="$2"; shift 2 ;; --cap) CAP="$2"; shift 2 ;;
    --form) FORM="$2"; shift 2 ;; --out) OUT="$2"; shift 2 ;;
    *) echo "unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -n "$LIST" ] && [ -r "$LIST" ] || { echo "need --list FILE" >&2; exit 2; }
case "$FORM" in core|cards) ;; *) echo "bad --form" >&2; exit 2 ;; esac
W="$(mktemp -d "${TMPDIR:-/tmp}/thintree.XXXXXX")" || exit 2
. "$SRC/scripts/lib/safe_rm.sh" 2>/dev/null || true
cleanup() { if type safe_rm_rf >/dev/null 2>&1; then safe_rm_rf "${W:?}"; else rm -rf -- "${W:?}"; fi; }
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
thin_bytes="$(wc -c < "$W/thin/CLAUDE.md")"; full_bytes="$(wc -c < "$W/full/CLAUDE.md")"
printf '# rev %s form %s CLAUDE.md full=%s thin=%s bytes\n' "$sha" "$FORM" "$full_bytes" "$thin_bytes"
rc_any=0
declare -A RC
while IFS= read -r s; do
  case "$s" in ''|'#'*) continue ;; esac
  for st in full thin; do
    h="$(mktemp -d "$W/home.XXXXXX")"; t0=$(date +%s)
    case "$s" in *.py) runner=(python3) ;; *) runner=(bash) ;; esac
    last="$(cd "$W/$st" && timeout -k 10 "$CAP" env -i HOME="$h" TMPDIR="$W" PATH=/usr/bin:/bin:/home/milosvasic/.local/bin nice -n 15 "${runner[@]}" "$s" 2>&1 | tail -1 | tr '\t\n' '  ' | cut -c1-160; exit "${PIPESTATUS[0]}")"
    rc=$?
    printf '%s\t%s\t%s\t%s\t%s\n' "$s" "$st" "$rc" "$(( $(date +%s) - t0 ))" "$last"
    RC["$s/$st"]="$rc"
  done
done < "$LIST"
echo "# VERDICTS"
while IFS= read -r s; do
  case "$s" in ''|'#'*) continue ;; esac
  f="${RC[$s/full]:-?}"; t="${RC[$s/thin]:-?}"
  if [ "$f" = 124 ] || [ "$t" = 124 ] || [ "$f" = 137 ] || [ "$t" = 137 ]; then v=CAPPED
  elif [ "$f" = "$t" ] && [ "$f" = 0 ]; then v=SAME-PASS
  elif [ "$f" = "$t" ]; then v=BOTH-FAIL-SAME-RC
  elif [ "$f" = 0 ]; then v=THIN-ONLY-FAIL; rc_any=1
  elif [ "$t" = 0 ]; then v=FULL-ONLY-FAIL
  else v=BOTH-FAIL-DIFFERENT-RC; fi
  printf '# VERDICT %s: %s (full rc %s, thin rc %s)\n' "$s" "$v" "$f" "$t"
done < "$LIST"
exit "$rc_any"
