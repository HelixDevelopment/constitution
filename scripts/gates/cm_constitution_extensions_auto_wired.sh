#!/usr/bin/env bash
# cm_constitution_extensions_auto_wired.sh — §11.4.228(D) CM-CONSTITUTION-EXTENSIONS-AUTO-WIRED
#
# Purpose:  FAIL when a detected agent platform's skill surface exposes a constitution
#           skill as a COPY (drifted, blind provenance) or does not expose it at all.
#           §11.4.228(D) requires the post-pull hook to symlink constitution skills into
#           every detected platform; §11.4.177 requires inheritance BY REFERENCE.
# Usage:    cm_constitution_extensions_auto_wired.sh [--root DIR]
# Inputs:   --root  repo root (default: this script's repository root)
# Outputs:  one line per offending (platform, skill), then "VERDICT: PASS|FAIL|SKIP".
#           Exit 0 PASS, 1 FAIL, 3 SKIP (no platform skills dir, or no skills to wire).
# Side-effects: none (read-only).
# Dependencies: bash, find, readlink.
# Cross-refs:  Constitution.md §11.4.228(D), §11.4.177; scripts/post_update_hook.sh STEP 2;
#              docs/scripts/cm_constitution_extensions_auto_wired.md; paired §1.1
#              scripts/gates/cm_constitution_extensions_auto_wired_mutation_test.sh.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SKILLS_SRC_NAME="skills"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT="${2:?}"; shift 2 ;;
        -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) printf 'usage: %s [--root DIR]\n' "$(basename "$0")" >&2; exit 2 ;;
    esac
done
SRC="$ROOT/$SKILLS_SRC_NAME"
[ -d "$SRC" ] || { printf 'VERDICT: SKIP no_constitution_skills_dir (%s)\n' "$SRC"; exit 3; }

skills="$(find "$SRC" -mindepth 1 -maxdepth 1 -type d -exec test -f '{}/SKILL.md' \; -print 2>/dev/null | sort)"
[ -n "$skills" ] || { printf 'VERDICT: SKIP no_skills_with_SKILL_md under %s\n' "$SRC"; exit 3; }

platforms=""
for p in .claude .opencode .codex .gemini .qwen .cursor .amp; do
    [ -d "$ROOT/$p/skills" ] && platforms="$platforms $p"
done
if [ -z "${platforms// /}" ]; then
    printf 'VERDICT: SKIP no_platform_skills_dir_detected\n'; exit 3
fi

bad=0; wired=0
for p in $platforms; do
    while IFS= read -r s; do
        [ -n "$s" ] || continue
        name="$(basename "$s")"
        link="$ROOT/$p/skills/$name"
        if [ ! -e "$link" ] && [ ! -L "$link" ]; then
            printf 'UNWIRED %s/skills/%s: constitution skill not exposed to this platform\n' "$p" "$name"
            bad=$((bad+1)); continue
        fi
        if [ -L "$link" ] && [ ! -e "$link" ]; then
            printf 'DANGLING %s/skills/%s -> %s\n' "$p" "$name" "$(readlink "$link")"
            bad=$((bad+1)); continue
        fi
        if [ ! -L "$link" ]; then
            printf 'COPY-NOT-REFERENCE %s/skills/%s: a real directory, not a symlink to the constitution source (%s)\n' \
                "$p" "$name" "skills/$name"
            bad=$((bad+1)); continue
        fi
        want="$(readlink -f "$s" 2>/dev/null)"; got="$(readlink -f "$link" 2>/dev/null)"
        if [ "$want" != "$got" ]; then
            printf 'WRONG-TARGET %s/skills/%s -> %s (expected %s)\n' "$p" "$name" "$got" "$want"
            bad=$((bad+1)); continue
        fi
        wired=$((wired+1))
    done <<< "$skills"
done
if [ "$bad" -gt 0 ]; then
    printf 'VERDICT: FAIL %d unwired/copied constitution skill(s); %d correctly wired by reference\n' "$bad" "$wired"
    exit 1
fi
printf 'VERDICT: PASS %d constitution skill(s) wired by reference across platforms:%s\n' "$wired" "$platforms"
exit 0
