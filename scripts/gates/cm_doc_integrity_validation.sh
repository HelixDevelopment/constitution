#!/usr/bin/env bash
# cm_doc_integrity_validation.sh — CM-DOC-INTEGRITY-VALIDATION gate (§11.4.186).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.186 requires the corpus to be internally consistent, and §11.4.41 step 3
# requires ZERO conflict markers committed anywhere after an integration. This
# gate is the mechanical reader of that condition for the governance corpus the
# constitution itself ships:
#
#   1. NO in-scope tracked text file contains a merge-conflict marker line
#      (`<<<<<<<`, a bare `=======`, `>>>>>>>`, `|||||||`);
#   2. NO in-scope tracked EXECUTABLE source (`*.sh`, `*.py`) carries CRLF line
#      endings (a CRLF shebang does not execute: `bash: ...: /usr/bin/env: bad
#      interpreter`, the §11.4.41 corruption class).
#
# The CRLF rule is scoped to executable source ON PURPOSE (§11.4.201(1)): a
# captured QA/probe evidence log may legitimately carry CRLF because it records
# what a remote shell emitted. Refusing that would be a false-positive refusal of
# a correct artefact, not a corruption finding.
#
# Scope is DECLARED consumer DATA: `--include` globs and `--exclude` prefixes,
# defaulting to the whole repository minus `submodules/` (third-party trees,
# §11.4.28), `.pi/` (agent scratch, §11.4.11) and `docs/qa/` (CAPTURED EVIDENCE
# transcripts, §11.4.5/§11.4.11: a recording of a merge rehearsal legitimately
# contains the marker trio it captured, so refusing it would be a §11.4.201(1)
# false-positive refusal of a correct artefact). The exclusion is data, not a
# hole: lifting it re-measures the same files, which the paired mutation test
# proves.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_doc_integrity_validation.sh [--root <project-root>]
#                                  [--exclude <prefix>]... [--verbose]
#   defaults: root = enclosing git work-tree of this script
#             exclude = submodules/, .pi/, docs/qa/
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root> git index            the tracked file set
#   the tracked file contents   marker lines / CRLF
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One FAIL line per offending file, a NEEDLE line proving the scanner sees a
#   planted marker and a planted CRLF through the same code path it uses on the
#   real tree (§11.4.201(7)(b)), a SUMMARY line and a final VERDICT line.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None on the project tree. Read-only; no network; scratch only under mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, mktemp.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   every in-scope tracked file is marker-free and CRLF-free
#   1 FAIL   at least one in-scope file carries a marker or a CRLF
#   2 BLIND  root unreadable, not a git work-tree, or a control needle failed
#   3 SKIP   the declared scope matches zero tracked files (nothing measured)
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   Proves the two named corruption classes are absent from the DECLARED scope.
#   It does not prove a document is CORRECT, current or well-formed prose, and a
#   file excluded by the declared prefix list is not measured — the exclude list
#   is reviewed data, not a discovered set.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.186 · §11.4.41 · §11.4.201 · §11.4.273 · §11.4.35
#   Paired mutation test: cm_doc_integrity_validation_mutation_test.sh
#   Guide: docs/scripts/cm_doc_integrity_validation.md
#
# Classification: universal (§11.4.17). Consumer data: the exclude prefixes; the
# marker-free / CRLF-free rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-DOC-INTEGRITY-VALIDATION"
ANCHOR="11.4.186"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
verbose=0
excludes=()

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    root="${2:-}"; shift 2 ;;
        --exclude) excludes+=("${2:-}"); shift 2 ;;
        --verbose) verbose=1; shift ;;
        -h|--help) sed -n '2,58p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ "$#" -eq 0 ] && [ "${#excludes[@]}" -eq 0 ]; then
    excludes=(submodules/ .pi/ docs/qa/)
fi

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"
if ! git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1; then
    echo "${GATE}: BLIND — ${root} is not a git work-tree; the tracked set cannot be read" >&2
    exit 2
fi

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# ── one scanner, used for the real tree AND for the needles ────────────────
# scan_markers <file>       -> "<lineno>\t<kind>" for every conflict-marker line
# scan_crlf <file>          -> "<lineno>\tCRLF-LINE-ENDING" per CRLF line
scan_markers() {
    awk '
        /^<<<<<<<([ \t]|$)/ { printf "%d\tCONFLICT-MARKER-OURS\n", NR; next }
        /^=======([ \t]*)$/ { printf "%d\tCONFLICT-MARKER-SEPARATOR\n", NR; next }
        /^>>>>>>>([ \t]|$)/ { printf "%d\tCONFLICT-MARKER-THEIRS\n", NR; next }
        /^\|\|\|\|\|\|\|([ \t]|$)/ { printf "%d\tCONFLICT-MARKER-BASE\n", NR; next }
    ' "$1" 2>/dev/null
}
scan_crlf() {
    awk '/\r$/ { printf "%d\tCRLF-LINE-ENDING\n", NR }' "$1" 2>/dev/null
}

# ---- control needles (§11.4.273): the scanner must SEE both classes --------
printf '# ok\n<<<<<<< HEAD\nours\n=======\ntheirs\n>>>>>>> other\n' > "$D/needle_markers.md"
if [ -z "$(scan_markers "$D/needle_markers.md")" ]; then
    echo "${GATE}: NEEDLE-FAIL — the scanner cannot see a merge-conflict marker it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report 'marker-free' from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
printf 'line one\r\nline two\r\n' > "$D/needle_crlf.sh"
if [ -z "$(scan_crlf "$D/needle_crlf.sh")" ]; then
    echo "${GATE}: NEEDLE-FAIL — the scanner cannot see a CRLF line ending it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report 'CRLF-free' from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
# ... and must NOT fire on a clean file (a scanner that flags everything is
# equally blind and would produce a false FAIL).
printf '# clean\nplain line\n' > "$D/needle_clean.md"
if [ -n "$(scan_markers "$D/needle_clean.md")" ] || [ -n "$(scan_crlf "$D/needle_clean.md")" ]; then
    echo "${GATE}: NEEDLE-FAIL — the scanner flags a clean file, so it cannot discriminate" >&2
    echo "${GATE}: BLIND — the scanner cannot discriminate clean from corrupt (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — scanner sees a conflict marker, sees a CRLF, and leaves a clean file alone"

# ---- scope -----------------------------------------------------------------
mapfile -t files < <(git -C "${root:?}" ls-files)
scoped=0
fails=0
for rel in "${files[@]}"; do
    skip=0
    for pre in "${excludes[@]}"; do
        case "$rel" in "$pre"*) skip=1; break ;; esac
    done
    [ "$skip" -eq 0 ] || continue
    abs="${root}/${rel}"
    [ -f "$abs" ] || continue
    # text guard: an in-scope text scan only (§11.4.6 — do not report a binary
    # file as corrupt because its bytes happen to contain 0x0d).
    case "$rel" in
        *.md|*.sh|*.py|*.yaml|*.yml|*.tsv|*.json|*.toml|*.txt|*.go|*.js|*.ts|*.cfg|*.ini|*.list|*.mk|Makefile|*.mk.in) ;;
        *) continue ;;
    esac
    scoped=$((scoped + 1))
    while IFS=$'\t' read -r ln kind; do
        [ -n "${ln:-}" ] || continue
        fails=$((fails + 1))
        echo "${GATE}: FAIL path=${rel} line=${ln} reason=${kind}"
    done < <(scan_markers "$abs")
    # CRLF is a corruption only where a CRLF shebang breaks EXECUTION.
    case "$rel" in
        *.sh|*.py)
            while IFS=$'\t' read -r ln kind; do
                [ -n "${ln:-}" ] || continue
                fails=$((fails + 1))
                echo "${GATE}: FAIL path=${rel} line=${ln} reason=${kind}"
            done < <(scan_crlf "$abs") ;;
    esac
done

if [ "$scoped" -eq 0 ]; then
    echo "${GATE}: SKIP — the declared scope matches 0 tracked text files: nothing was measured"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — root=${root} excludes=${excludes[*]:-none}"
echo "${GATE}: SUMMARY scanned=${scoped} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails} corruption line(s) in ${scoped} in-scope tracked file(s) (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — ${scoped} in-scope tracked file(s) carry no conflict marker; no executable source carries CRLF (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
