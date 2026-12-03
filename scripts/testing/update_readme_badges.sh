#!/usr/bin/env bash
# Purpose:  §11.4.259 — the README status badges MUST be machine-derived, never hand typed. A
#           hand-typed badge is a claim nobody recomputes, so it rots into a lie: this very repo
#           advertised "anchors-311" and "gates-201/201_paired" while the gate ledger measured 267
#           anchor headings and 177 of 729 named gates implemented.
#
#           This script computes each badge from the repository itself and rewrites ONLY the line
#           between the two badge markers in README.md. Every count it prints is reproducible by
#           running the command named in the metric table below; nothing is estimated.
#
# Metric definitions (each badge states exactly one of these, and the guide repeats them):
#   version    latest `helixconstitution-v*` tag, plus how many commits `main` is ahead of it
#   anchors    DISTINCT `§11.4.NNN` ids appearing in a heading of Constitution.md
#   gates      IMPLEMENTED / total NAMED CM-* gates, measured by scripts/gates/cm_gate_ledger_ratchet.sh
#   mutations  count of scripts/gates/*_mutation_test.sh (a paired §1.1 mutation suite per gate family)
#   items      open / closed workable items, from the SQLite SSoT (§11.4.93)
#
# Usage:    scripts/testing/update_readme_badges.sh [--check] [--readme <path>] [--quiet]
#             default   rewrite the badge line; exit 0
#             --check   write nothing; exit 0 if current, 1 if it would change
#           Test hook: BADGES_LEDGER_OUT=<file> supplies a captured ledger transcript instead of
#           running the (slow) ledger, so the parse path itself stays under test.
#
# Side-effects: rewrites README.md unless --check. Reads only; runs the ledger script.
# Dependencies: bash, awk, sed, git, sqlite3, the workable-items DB, the ledger script.
# Cross-references: docs/scripts/update_readme_badges.md, §11.4.259, §11.4.227, §11.4.93
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
README="$ROOT/README.md"
CHECK=0
QUIET=0

while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK=1 ;;
        --quiet) QUIET=1 ;;
        --readme) shift; README="${1:?--readme needs a path}" ;;
        -h|--help) sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'update_readme_badges: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf 'update_readme_badges: %s\n' "$*"; }

[ -f "$README" ] || { printf 'update_readme_badges: README not found: %s\n' "$README" >&2; exit 2; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/readme-badges.XXXXXX")" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT

# --- version ---------------------------------------------------------------
TAG="$(cd "$ROOT" && git tag --sort=-v:refname 2>/dev/null | grep '^helixconstitution-v' | head -1)"
if [ -z "$TAG" ]; then
    say "no helixconstitution-v* tag found — version badge omitted (never invented)"
    VERSION_BADGE=''
else
    AHEAD="$(cd "$ROOT" && git rev-list --count "${TAG}..HEAD" 2>/dev/null || echo 0)"
    case "$AHEAD" in ''|*[!0-9]*) AHEAD=0 ;; esac
    if [ "$AHEAD" -gt 0 ]; then VERS="${TAG#helixconstitution-}+${AHEAD}"; else VERS="${TAG#helixconstitution-}"; fi
    VERSION_BADGE="![Version](https://img.shields.io/badge/version-${VERS}-amber?color=ffbf00)"
fi

# --- anchors ---------------------------------------------------------------
CONST="$ROOT/Constitution.md"
if [ -f "$CONST" ]; then
    ANCHORS="$(grep -E '^#{1,6}.*§11\.4\.[0-9]+' "$CONST" \
               | grep -oE '§11\.4\.[0-9]+' | sort -u | wc -l | tr -d ' ')"
    ANCHORS_BADGE="![Anchors](https://img.shields.io/badge/anchors-${ANCHORS}-green)"
else
    say "Constitution.md missing — anchor badge omitted"
    ANCHORS_BADGE=''; ANCHORS=0
fi

# --- gates (from the ledger, the only tool that measures the SEAM) ----------
LEDGER_OUT="${BADGES_LEDGER_OUT:-}"
if [ -z "$LEDGER_OUT" ]; then
    LEDGER_OUT="$TMPD/ledger.out"
    if ! ( cd "$ROOT" && timeout 1800 bash scripts/gates/cm_gate_ledger_ratchet.sh ) >"$LEDGER_OUT" 2>&1; then
        say "the gate ledger did not exit 0 — the gates badge is OMITTED rather than guessed"
        GATES_BADGE=''; GATES_TXT=''
    fi
fi
if [ -z "${GATES_BADGE+x}" ] || [ -z "${GATES_BADGE:-}" ]; then
    IMPL="$(awk '$2=="IMPLEMENTED"{n++} END{print n+0}' "$LEDGER_OUT")"
    DEFR="$(awk '$2=="DEFERRED"{n++} END{print n+0}' "$LEDGER_OUT")"
    UNIM="$(awk '$2=="UNIMPLEMENTED"{n++} END{print n+0}' "$LEDGER_OUT")"
    TOTAL=$((IMPL + DEFR + UNIM))
    if [ "$TOTAL" -gt 0 ]; then
        GATES_TXT="${IMPL}/${TOTAL}"
        GATES_BADGE="![Gates](https://img.shields.io/badge/gates-${IMPL}%2F${TOTAL}_implemented-green)"
    else
        say "ledger transcript carried no gate rows — gates badge omitted"
        GATES_BADGE=''; GATES_TXT=''
    fi
fi

# --- mutation suites -------------------------------------------------------
MUTATIONS="$(ls "$ROOT"/scripts/gates/*_mutation_test.sh 2>/dev/null | wc -l | tr -d ' ')"
MUT_BADGE="![Mutation](https://img.shields.io/badge/mutation__tests-${MUTATIONS}-green)"

# --- workable items --------------------------------------------------------
DB="$ROOT/docs/workable_items.db"
if [ -f "$DB" ]; then
    read -r OPEN CLOSED <<EOF
$(sqlite3 -readonly "$DB" "select sum(status not like '%Fixed.md%'), sum(status like '%Fixed.md%') from items;" 2>/dev/null | tr '|' ' ')
EOF
    case "${OPEN:-x}" in ''|*[!0-9]*) OPEN=''; CLOSED='' ;; esac
fi
if [ -n "${OPEN:-}" ] && [ -n "${CLOSED:-}" ]; then
    ITEMS_BADGE="![Items](https://img.shields.io/badge/items-${OPEN}_open_${CLOSED}_closed-blue)"
else
    say "workable-items DB unreadable — items badge omitted"
    ITEMS_BADGE=''
fi

# --- compose ---------------------------------------------------------------
LINE="$VERSION_BADGE $ANCHORS_BADGE $GATES_BADGE $MUT_BADGE ${ITEMS_BADGE:-}"
LINE="$(printf '%s' "$LINE" | sed 's/  */ /g; s/ $//')"
[ -n "$LINE" ] || { printf 'update_readme_badges: every metric failed — refusing to blank the badge row\n' >&2; exit 2; }

BEGIN_MARK='<!-- status-badges:begin -->'
END_MARK='<!-- status-badges:end -->'
NEW="$TMPD/README.new"
if grep -qF "$BEGIN_MARK" "$README" && grep -qF "$END_MARK" "$README"; then
    awk -v b="$BEGIN_MARK" -v e="$END_MARK" -v line="$LINE" '
        $0 == b { inb = 1; print; print line; next }
        $0 == e { inb = 0 }
        inb { next }
        { print }
    ' "$README" >"$NEW"
else
    # First run: wrap the existing hand-typed badge paragraph so the row becomes owned by the
    # generator. The paragraph is the contiguous line(s) directly under the H1 that contain a
    # shields.io badge and no heading.
    awk -v b="$BEGIN_MARK" -v e="$END_MARK" -v line="$LINE" '
        BEGIN { seeded = 0 }
        { lines[NR] = $0; total = NR }
        END {
            badge_start = 0; badge_end = 0
            for (i = 1; i <= total; i++) {
                if (lines[i] ~ /^# / && badge_start == 0) { h1 = i; continue }
                if (h1 && i > h1 && lines[i] ~ /shields\.io/) {
                    if (badge_start == 0) badge_start = i
                    badge_end = i
                } else if (badge_start && lines[i] !~ /shields\.io/ && lines[i] !~ /^[[:space:]]*$/) {
                    break
                }
            }
            for (i = 1; i <= total; i++) {
                if (badge_start && i == badge_start) {
                    print b; print line; print e; seeded = 1
                    skip_to = badge_end
                }
                if (badge_start && i > badge_start && i <= skip_to) continue
                print lines[i]
            }
            if (!seeded) { print ""; print b; print line; print e }
        }
    ' "$README" >"$NEW"
fi

[ -s "$NEW" ] || { printf 'update_readme_badges: refusing to write an empty README\n' >&2; exit 2; }

if cmp -s "$README" "$NEW"; then
    say "badges up to date${ANCHORS:+ (anchors=$ANCHORS${GATES_TXT:+, gates=$GATES_TXT}, mutations=$MUTATIONS${OPEN:+, items=$OPEN/$CLOSED})}"
    exit 0
fi
if [ "$CHECK" -eq 1 ]; then
    say "DRIFT: the README badge row does not match the repository"
    exit 1
fi
cat "$NEW" >"$README"
say "wrote badge row${ANCHORS:+ (anchors=$ANCHORS${GATES_TXT:+, gates=$GATES_TXT}, mutations=$MUTATIONS${OPEN:+, items=$OPEN/$CLOSED})}"
exit 0
