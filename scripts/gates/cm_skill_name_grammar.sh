#!/usr/bin/env bash
# cm_skill_name_grammar.sh — CM-SKILL-NAME-GRAMMAR
#
# Purpose
#     Every SKILL.md in every skill tree this project ships must declare a `name:`
#     frontmatter field that Pi will accept: lowercase a-z, 0-9 and hyphens ONLY.
#
# Why this gate exists
#     Pi silently WARNS and then degrades on a name with capitals or spaces:
#         [Skill warnings] auto (project) .../SKILL.md
#             name contains invalid characters (must be lowercase a-z, 0-9, hyphens only)
#     The warning is printed once, at load time, and is easy to miss in a long
#     session — so four of this project's own skills carried invalid names for an
#     unknown period. A defect that only appears as a startup warning needs a gate,
#     not discipline (§11.4.201: assert the real condition).
#
#     The rule is also the directory-naming rule (§11.4.29), so a skill whose
#     `name:` matches its directory is the healthy shape. That is NOT enforced here
#     twice — §11.4.29 covers paths; this covers the frontmatter Pi actually parses.
#
# Usage
#     cm_skill_name_grammar.sh [--root DIR]
#
# Inputs
#     --root DIR   project root (default: the repo this script lives in)
#
# Outputs
#     one line per violation on stdout; a summary line
#
# Exit codes
#     0  every skill name is valid
#     1  at least one invalid name (the violation lines say which)
#     2  BLIND — no skill tree found, or a SKILL.md exists with no `name:` field.
#        Never a pass: a scanner that sees nothing must not report clean
#        (§11.4.201(6) false-null).
#     64 usage error
#
# Side effects
#     none (read-only)
#
# Dependencies
#     bash, grep, sed, awk
#
# Cross-references
#     §11.4.29 (lowercase snake/kebab naming) §11.4.201 (assert the real condition)
#     §11.4.227 (gate ledger) §1.1 (paired mutation test)
#     tests/gates/cm_skill_name_grammar_mutation_test.sh
set -uo pipefail

ROOT=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
        *) echo "usage: $(basename "$0") [--root DIR]" >&2; exit 64 ;;
    esac
done

if [ -z "$ROOT" ]; then
    ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fi
[ -d "$ROOT" ] || { echo "BLIND: root not a directory: $ROOT" >&2; exit 2; }

# Skill trees this project ships. .pi/skills is what Pi auto-loads for the project
# (where the warnings came from); skills/ is the canonical tree symlinked into
# ~/.pi/agent/skills on this host. Both are scanned because either can drift.
TREES=""
for t in ".pi/skills" "skills"; do
    [ -d "$ROOT/$t" ] && TREES="$TREES $t"
done
if [ -z "$TREES" ]; then
    echo "BLIND: no skill tree found under $ROOT (looked for .pi/skills, skills)" >&2
    exit 2
fi

RE_VALID='^[a-z0-9-]+$'
violations=0
scanned=0
missing_name=0

for t in $TREES; do
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        scanned=$((scanned + 1))
        name="$(grep -m1 '^name:' "$f" 2>/dev/null | sed 's/^name: *//; s/[[:space:]]*$//')"
        if [ -z "$name" ]; then
            echo "NO-NAME  $f  (a SKILL.md with no name: field cannot be loaded by name)"
            missing_name=$((missing_name + 1))
            continue
        fi
        # Strip surrounding quotes: some trees quote the value, which Pi accepts.
        name="${name%\"}"; name="${name#\"}"
        name="${name%\'}"; name="${name#\'}"
        if ! printf '%s' "$name" | grep -qE "$RE_VALID"; then
            echo "BAD-NAME  $f  name='$name'  (must match $RE_VALID: lowercase a-z, 0-9, hyphens only)"
            violations=$((violations + 1))
        fi
    done < <(find "$ROOT/$t" -mindepth 2 -maxdepth 2 -name SKILL.md 2>/dev/null | sort)
done

echo "CM-SKILL-NAME-GRAMMAR: scanned=$scanned invalid=$violations missing_name=$missing_name trees='${TREES# }'"

if [ "$scanned" -eq 0 ]; then
    echo "BLIND: found no SKILL.md files at all — a zero scan is not a clean scan" >&2
    exit 2
fi
[ "$missing_name" -gt 0 ] && exit 2
[ "$violations" -gt 0 ] && exit 1
exit 0
