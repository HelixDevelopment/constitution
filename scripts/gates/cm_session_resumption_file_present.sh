#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_session_resumption_file_present.sh — CM-SESSION-RESUMPTION-FILE-PRESENT gate (§11.4.131).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.131 mandates a STANDING session-resumption file: a fresh agent session
# must be able to resume the work from one committed artefact instead of
# re-deriving state. §12.10 names `docs/CONTINUATION.md` as that artefact for
# this project, and the consumer may declare a different path.
#
# A resumption file is only load-bearing if it is a REAL document: present,
# non-trivial, version-controlled (an untracked file does not survive a fresh
# clone — §11.4.215), carried by the §11.4.44 revision header so its freshness
# is readable from its own head rather than inferred from mtime (§11.4.44), and
# not stale beyond the consumer's declared age budget.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_session_resumption_file_present.sh [--root DIR]
#
# ── Inputs (the three names are TEST SEAMS — §11.4.201(6)-(8)) ───────────────
#   A different file, a raised age budget or a lowered size floor each turns a real
#   FAIL into a PASS/SKIP, so all three are honoured ONLY under HELIX_TEST_MODE=1
#   via scripts/lib/gate_env_override.sh; with the switch off the defaults below
#   are used and an ambient value is ignored with a stderr note.
#   CM_RESUMPTION_FILE           repo-relative path of the resumption file
#                                (default: docs/CONTINUATION.md)
#   CM_RESUMPTION_MAX_AGE_DAYS   maximum age of the file's `**Last modified:**`
#                                stamp in days (default: 30; 0 disables the age
#                                check — the presence/shape checks still run)
#   CM_RESUMPTION_MIN_BYTES      minimum size that counts as a real document
#                                (default: 200)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` followed by one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (input unreadable) · 3 SKIP (file
#            declared absent by config — never a fabricated PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only (git ls-files / stat / grep).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, git (only consulted when the root is a git work tree)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.131 (mandate) · §12.10 (CONTINUATION.md) · §11.4.44 (revision header)
#   §11.4.215 (binding artefact must be tracked) · §11.4.201 (honest verdicts)
#   paired test: cm_session_resumption_file_present_mutation_test.sh
#   guide: docs/scripts/cm_session_resumption_file_present.md
set -uo pipefail

GATE="CM-SESSION-RESUMPTION-FILE-PRESENT"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set REL CM_RESUMPTION_FILE docs/CONTINUATION.md value
cm_gate_env_set MAX_AGE_DAYS CM_RESUMPTION_MAX_AGE_DAYS 30 value
cm_gate_env_set MIN_BYTES CM_RESUMPTION_MIN_BYTES 200 value

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }

[ -d "$ROOT" ] || blind "root not found: $ROOT"
case "$MAX_AGE_DAYS" in ''|*[!0-9]*) blind "CM_RESUMPTION_MAX_AGE_DAYS is not a non-negative integer: $MAX_AGE_DAYS" ;; esac
case "$MIN_BYTES"    in ''|*[!0-9]*) blind "CM_RESUMPTION_MIN_BYTES is not a non-negative integer: $MIN_BYTES" ;; esac

# An explicitly disabled declaration is an honest SKIP, never a PASS.
if [ "$REL" = "-" ]; then
    echo "VERDICT: SKIP"; echo "${GATE}: SKIP -- CM_RESUMPTION_FILE=- (no resumption file declared)"
    exit 3
fi

FILE="$ROOT/$REL"
findings=0

if [ ! -e "$FILE" ]; then
    echo "VERDICT: FAIL"; echo "${GATE}: FAIL -- resumption file missing: $REL"; exit 1
fi
[ -f "$FILE" ] || { echo "VERDICT: FAIL"; echo "${GATE}: FAIL -- not a regular file: $REL"; exit 1; }

size=$(wc -c < "$FILE" | tr -d '[:space:]')
if [ "$size" -lt "$MIN_BYTES" ]; then
    echo "${GATE}: FAIL -- ${REL} is ${size} bytes, below the declared ${MIN_BYTES}-byte real-document floor"
    findings=$((findings+1))
fi

# §11.4.44 header: freshness must be readable from the document's own head.
# Both lands of the header form count: the bold line form documented by §11.4.44
# and the two-column metadata-table form this project's CONTINUATION.md has used
# since revision 8. Accepting only one of them would refuse a compliant document.
head_block=$(sed -n '1,20p' "$FILE")
rev=$(printf '%s\n' "$head_block" | grep -m1 -E '^(\*\*Revision:\*\* *|\| *Revision *\| *)[0-9]+' || true)
[ -n "$rev" ] || { echo "${GATE}: FAIL -- ${REL} carries no Revision header ('**Revision:** N' or '| Revision | N |') in its first 20 lines"; findings=$((findings+1)); }

lastmod=$(printf '%s\n' "$head_block" | grep -m1 -E '^\*\*Last modified:\*\* *[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z' || true)
if [ -z "$lastmod" ]; then
    lastmod=$(printf '%s\n' "$head_block" | grep -m1 -E '^\| *Last modified *\| *[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z' || true)
    if [ -n "$lastmod" ]; then
        # normalise the table form to the bold form used by the stamp parse below
        lastmod="**Last modified:** $(printf '%s\n' "$lastmod" | sed -E 's/^\| *Last modified *\| *//; s/ *\|.*$//')"
    fi
fi
if [ -z "$lastmod" ]; then
    echo "${GATE}: FAIL -- ${REL} carries no Last-modified header ('**Last modified:**' or '| Last modified |' with YYYY-MM-DDTHH:MM:SSZ) in its first 20 lines"
    findings=$((findings+1))
fi

# §11.4.215: a binding artefact that no clone carries is a rumour.
if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if ! git -C "$ROOT" ls-files --error-unmatch -- "$REL" >/dev/null 2>&1; then
        echo "${GATE}: FAIL -- ${REL} is not tracked by git: an untracked resumption file does not survive a fresh clone"
        findings=$((findings+1))
    fi
fi

# Freshness budget, read from the header stamp the document itself publishes.
if [ "$MAX_AGE_DAYS" -gt 0 ] && [ -n "$lastmod" ]; then
    stamp=$(printf '%s\n' "$lastmod" | sed -E 's/^\*\*Last modified:\*\* *//' | tr -d '[:space:]')
    if stamp_epoch=$(date -u -d "$stamp" +%s 2>/dev/null); then
        age_days=$(( ( $(date -u +%s) - stamp_epoch ) / 86400 ))
        if [ "$age_days" -gt "$MAX_AGE_DAYS" ]; then
            echo "${GATE}: FAIL -- ${REL} is ${age_days} days old, over the declared ${MAX_AGE_DAYS}-day freshness budget"
            findings=$((findings+1))
        fi
    else
        echo "${GATE}: FAIL -- ${REL} '**Last modified:**' stamp is not a parseable ISO-8601 UTC time: $stamp"
        findings=$((findings+1))
    fi
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- ${REL} present (${size} bytes), header-complete, tracked, within the ${MAX_AGE_DAYS}-day budget"
exit 0
