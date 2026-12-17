#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_readme_doc_link_freshness.sh — CM-README-DOC-LINK-FRESHNESS gate (§11.4.57).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.57: the README's `Tracked-Items + Status Documents` section is a table
# whose every row shows the target document's revision + last-modified, read out
# of that document's OWN §11.4.44 header — "never from filename mtime or the
# commit log". A row whose cells do not equal its document's header is a stale
# pointer: the reader is told revision 12 while the file says 15, which is
# exactly the PASS-bluff at the doc-link layer the anchor forbids.
#
# The gate asserts, for every row between the declared markers:
#   1. the Markdown column names a document that EXISTS and is readable;
#   2. the row's `Revision` cell equals the document's own revision literal;
#   3. the row's `Last modified` cell equals the document's own last-modified.
#
# Both §11.4.44 header shapes are read: the bold form (`**Revision:** N`,
# `**Last modified:** <ts>`) and the field-table form (`| Revision | N |`,
# `| Last modified | <ts> |`). A gate that only understood one form would report
# every table-header document as broken — a §11.4.201(1) false refusal.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_readme_doc_link_freshness.sh [--root <project-root>] [--readme <file>] [--verbose]
#   env: CM_README_DOC_LINK_FRESHNESS_ROOT / ..._README — TEST SEAMS only, honoured
#        under HELIX_TEST_MODE=1 (§11.4.201(6)-(8)): a root pointing at an empty
#        directory answers a real FAIL as SKIP, so an ambient value is ignored and
#        the defaults below are used. A caller names them with --root / --readme.
#   default root:   the enclosing git work-tree of this script
#   default readme: <root>/README.md
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   README.md                     the doc-link section between
#                                 `<!-- doc-link-section:begin -->` and
#                                 `<!-- doc-link-section:end -->`
#   every document its rows link  that document's own §11.4.44 header
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   stdout: one `OK path=…` / `FAIL path=… reason=…` line per row, a SUMMARY
#           line, and a machine-readable `VERDICT: PASS|FAIL|SKIP` last line.
#   exit:   0 PASS · 1 FAIL · 2 BLIND (unreadable README / unproven instrument)
#           · 3 SKIP (no README, no marker section, or zero rows)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   none — read-only; one mktemp -d scratch directory for the control needle.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash 4+, git (to locate the default root), sed/awk/stat.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.57 · §11.4.44 · §11.4.212 · §11.4.201 · §11.4.273
#   Paired mutation test: cm_readme_doc_link_freshness_mutation_test.sh
#   Guide: docs/scripts/cm_readme_doc_link_freshness.md
#
# Classification: universal (§11.4.17). Consumer data: root, README path and the
# marker literals; the "cells equal the document's own header" rule is not
# configurable. The two env reads are guarded test seams (§11.4.201(6)-(8)).
set -uo pipefail

GATE="CM-README-DOC-LINK-FRESHNESS"
ANCHOR="11.4.57"
BEGIN_MARKER='<!-- doc-link-section:begin -->'
END_MARKER='<!-- doc-link-section:end -->'
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set root CM_README_DOC_LINK_FRESHNESS_ROOT '' value
cm_gate_env_set readme CM_README_DOC_LINK_FRESHNESS_README '' value
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --readme)  readme="${2:-}"; shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,60p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
[ -n "$readme" ] || readme="$root/README.md"

if [ ! -e "$readme" ]; then
    echo "${GATE}: SKIP — no README at ${readme}: this project publishes no doc-link section"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
if [ ! -r "$readme" ]; then
    echo "${GATE}: BLIND — the README exists but is unreadable: ${readme}" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# read_header <file> → prints "<revision>\t<last-modified>", empty fields when absent.
read_header() {
    awk '
        function trim(s) { gsub(/^[ \t|]+|[ \t|]+$/, "", s); return s }
        {
            line = $0
            if (rev == "" && line ~ /\*\*Revision:\*\*/) {
                sub(/.*\*\*Revision:\*\*[ \t|]*/, "", line); rev = trim(line)
            } else if (rev == "" && line ~ /^[ \t]*\|[ \t]*Revision[ \t]*\|/) {
                n = split(line, p, "|"); rev = trim(p[3])
            }
            if (lm == "" && line ~ /\*\*Last modified:\*\*/) {
                sub(/.*\*\*Last modified:\*\*[ \t|]*/, "", line); lm = trim(line)
            } else if (lm == "" && line ~ /^[ \t]*\|[ \t]*Last modified[ \t]*\|/) {
                n = split(line, p, "|"); lm = trim(p[3])
            }
        }
        END { printf "%s\t%s\n", rev, lm }
    ' "$1" 2>/dev/null
}

# ---- control needles (§11.4.201(6), §11.4.273) ---------------------------
# (a) the header reader must see BOTH documented §11.4.44 shapes in a fixture it
#     is known to contain; a reader blind to one shape would refuse every
#     document written in it.
printf '# needle\n\n**Revision:** 7\n**Last modified:** 2026-01-02T03:04:05Z\n' > "$D/bold.md"
printf '# needle\n\n| Field | Value |\n|---|---|\n| Revision | 9 |\n| Last modified | 2026-02-03T04:05:06Z |\n' > "$D/table.md"
bold_h="$(read_header "$D/bold.md")"
table_h="$(read_header "$D/table.md")"
if [ "$bold_h" != "7	2026-01-02T03:04:05Z" ]; then
    echo "${GATE}: NEEDLE-FAIL — the header reader cannot read the bold §11.4.44 shape (got '${bold_h}')" >&2
    echo "${GATE}: BLIND — refusing a freshness verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
if [ "$table_h" != "9	2026-02-03T04:05:06Z" ]; then
    echo "${GATE}: NEEDLE-FAIL — the header reader cannot read the field-table §11.4.44 shape (got '${table_h}')" >&2
    echo "${GATE}: BLIND — refusing a freshness verdict from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# (b) the section extractor must find a marker section it is known to contain.
printf '%s\n| Doc | 2026-01-01T00:00:00Z | 1 | [md](x.md) |\n%s\n' "$BEGIN_MARKER" "$END_MARKER" > "$D/readme.md"
if ! awk -v b="$BEGIN_MARKER" -v e="$END_MARKER" '$0==b{on=1;next} $0==e{on=0} on' "$D/readme.md" | grep -q '\[md\](x.md)'; then
    echo "${GATE}: NEEDLE-FAIL — the section extractor cannot find a row inside a marker section it is known to contain" >&2
    echo "${GATE}: BLIND — refusing a verdict from an unproven instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — header reader sees both §11.4.44 shapes, section extractor sees a known row (positive controls)"

section="$D/section.txt"
awk -v b="$BEGIN_MARKER" -v e="$END_MARKER" '$0==b{on=1;next} $0==e{on=0} on' "$readme" > "$section"
if [ ! -s "$section" ]; then
    echo "${GATE}: SKIP — ${readme} has no '${BEGIN_MARKER}' … '${END_MARKER}' section: nothing is linked here"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

fails=0
checked=0
while IFS='|' read -r _ name modified revision rest; do
    name="$(printf '%s' "$name" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    case "$name" in ''|'Document'|*---*) continue ;; esac
    modified="$(printf '%s' "$modified" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    revision="$(printf '%s' "$revision" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    # the Markdown column is the first `[md](path)` link on the row
    path="$(printf '%s' "$rest" | sed -n 's/.*\[md\](\([^)]*\)).*/\1/p')"
    checked=$((checked + 1))
    if [ -z "$path" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL doc=${name} reason=NO_MD_LINK — the row names no Markdown document"; continue
    fi
    doc="$root/$path"
    if [ ! -r "$doc" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL doc=${name} path=${path} reason=DOC_UNREADABLE — the linked document is absent or unreadable"; continue
    fi
    hdr="$(read_header "$doc")"
    doc_rev="${hdr%%	*}"
    doc_lm="${hdr#*	}"
    if [ -z "$doc_rev" ] && [ -z "$doc_lm" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL doc=${name} path=${path} reason=NO_REVISION_HEADER — the document carries no §11.4.44 header, so its row cannot be fresh"; continue
    fi
    if [ "$doc_rev" != "$revision" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL doc=${name} path=${path} reason=STALE_REVISION row=${revision} document=${doc_rev}"; continue
    fi
    if [ "$doc_lm" != "$modified" ]; then
        fails=$((fails + 1)); echo "${GATE}: FAIL doc=${name} path=${path} reason=STALE_LAST_MODIFIED row=${modified} document=${doc_lm}"; continue
    fi
    echo "${GATE}: OK doc=${name} path=${path} revision=${doc_rev} last_modified=${doc_lm}"
done < <(grep -E '^\|' "$section")

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} readme=${readme} rows=${checked}"
if [ "$checked" -eq 0 ]; then
    echo "${GATE}: SKIP — the doc-link section holds no document rows"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi
echo "${GATE}: SUMMARY rows=${checked} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails}/${checked} README doc-link row(s) disagree with their document's own §11.4.44 header (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — all ${checked} README doc-link row(s) match their document's own revision + last-modified (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
