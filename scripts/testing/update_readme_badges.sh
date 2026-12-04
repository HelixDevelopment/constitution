#!/usr/bin/env bash
# Purpose:  Write README.md's quality-badge row from the COMPUTED badge values (§11.4.259). The values and
#           colours come from scripts/badges/compute_badges.sh — never typed by hand — so the row can be
#           refreshed mechanically instead of being maintained manually.
#
#           This exists because the release engine must refresh the badge row (the version badge changes
#           with every release) and NO writer existed: compute_badges.sh only prints, checks and self-tests.
#           A release that leaves a stale version badge is a §11.4.259 violation the moment it is published.
#
# Usage:    update_readme_badges.sh [--root DIR] [--check] [--quiet]
#             (no flags)  write the computed row into README.md
#             --check     exit 0 iff README already matches the computed row (delegates to compute_badges --check)
#             --quiet     print nothing on success
#
# Inputs:   README.md; scripts/badges/compute_badges.sh
# Outputs:  the README rewritten in place (default mode), or an exit status in --check mode
# Side-effects: modifies README.md in default mode; --check writes nothing
# Dependencies: bash, mktemp
# Cross-references: docs/scripts/update_readme_badges.md, docs/BADGES.md, §11.4.259, §11.4.6, §1.1
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="write"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --check) MODE="check" ;;
        --quiet) QUIET=1 ;;
        -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'update_readme_badges: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
err() { printf 'update_readme_badges: %s\n' "$*" >&2; }

COMPUTE="$ROOT/scripts/badges/compute_badges.sh"
README="$ROOT/README.md"
[ -x "$COMPUTE" ] || [ -f "$COMPUTE" ] || { err "missing $COMPUTE"; exit 2; }
[ -f "$README" ] || { err "missing $README"; exit 2; }

if [ "$MODE" = "check" ]; then
    bash "$COMPUTE" --root "$ROOT" --check && { say "badges: README matches the computed row"; exit 0; }
    err "README badge row does not match the computed row (run update_readme_badges.sh)"
    exit 1
fi

want="$(bash "$COMPUTE" --root "$ROOT" --print)" || { err "compute_badges --print failed"; exit 2; }
[ -n "$want" ] || { err "compute_badges printed nothing — refusing to blank the badge row"; exit 2; }

tmp="$(mktemp "${TMPDIR:-/tmp}/readme-badges.XXXXXX")" || exit 2
trap 'rm -f "${tmp:?}"' EXIT

python3 - "$README" "$tmp" "$want" <<'PY'
import sys

readme, out, want = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(readme, encoding='utf-8', errors='replace').read().splitlines()
idx = [i for i, ln in enumerate(lines) if 'shields.io/badge' in ln]
if not idx:
    print('no badge row found (a line containing shields.io/badge)', file=sys.stderr)
    raise SystemExit(1)
# replace the FIRST badge row (the top-of-README row §11.4.259 requires) and drop any later duplicates
first = idx[0]
lines = [ln for i, ln in enumerate(lines) if i == first or i not in idx]
lines[first] = want
open(out, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
print(f'replaced the badge row at line {first + 1}' + (f' and removed {len(idx) - 1} duplicate row(s)' if len(idx) > 1 else ''))
PY
rc=$?
[ "$rc" -eq 0 ] || { err "rewriting README failed"; exit 1; }

if cmp -s "$README" "$tmp"; then
    say "README badge row already current"
    exit 0
fi
cp "$tmp" "$README" || { err "could not write $README"; exit 2; }
say "README badge row updated"
exit 0
