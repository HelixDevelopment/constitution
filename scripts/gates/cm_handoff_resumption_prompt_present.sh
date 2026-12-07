#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_handoff_resumption_prompt_present.sh — CM-HANDOFF-RESUMPTION-PROMPT-PRESENT
# gate (§11.4.131 / §12.10 — the continuation document carries a RUNNABLE
# resumption prompt, so a fresh session can resume the live state instead of
# re-deriving it; a continuation doc that only narrates state is not resumable).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §12.10 requires docs/CONTINUATION.md to reflect live state; §11.4.131 requires
# the standing session-resumption artefact to let a new session RESUME, not
# re-discover. The mechanism that makes it resumable is the handoff/resumption
# block: a clearly-marked section carrying executable commands (fetch-first per
# §11.4.37, the head/branch/tag identity reads, the suite/release entry points).
# This gate asserts that CONDITION on the declared continuation document:
#   1. a resumption/handoff section heading exists (case-insensitive match on
#      "resumption" or "handoff");
#   2. inside that section at least one fenced code block exists;
#   3. that block carries at least --min-commands (default 3) non-comment
#      command lines — prose in a fence is not a runnable prompt;
#   4. the block drives §11.4.37 fetch-before-edit (a git fetch invocation).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_handoff_resumption_prompt_present.sh [--root <dir>] [--doc <rel path>]
#                                           [--min-commands <N>]
#     --root <dir>        project root (default: the gate's own repo root)
#     --doc <rel path>    continuation document (default: docs/CONTINUATION.md)
#     --min-commands <N>  runnable-command floor inside the block (default 3)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner naming the section, block and command count; the unmet condition
#   on FAIL.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; executes none of the piped commands).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.131 (standing session-resumption file), §12.10 (CONTINUATION.md),
#   §11.4.37 (fetch-before-edit), §11.4.201 (real condition, needle-proven),
#   §11.4.96 (latent binding), §1.1 (paired mutation test
#   cm_handoff_resumption_prompt_present_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — the document carries a resumption section with a runnable, fetch-first
#       command block meeting the floor.
#   1 — a condition above is unmet.
#   2 — BLIND: root or document unreadable, or the control needle fails.
#   3 — SKIP: the project declares no continuation document (--doc absent AND
#       no docs/CONTINUATION.md) — latent binding, never PASS.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-HANDOFF-RESUMPTION-PROMPT-PRESENT"
ANCHOR="11.4.131"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
doc_rel="docs/CONTINUATION.md"
min_commands=3
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        --doc) doc_rel="$2"; shift 2 ;;
        --min-commands) min_commands="$2"; shift 2 ;;
        -h|--help) sed -n '1,55p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

case "$doc_rel" in
    /*) doc="$doc_rel" ;;
    *) doc="${root}/${doc_rel}" ;;
esac
if [ ! -f "$doc" ]; then
    echo "${GATE}: SKIP — no continuation document at ${doc_rel}; this project declares none (§11.4.96 latent binding, never PASS)"
    exit 3
fi

# ---- control needle: the instrument must SEE a known-present token before any
# PASS or empty result is reported (§11.4.201(7)(b)).
grep -qi 'continuation\|resumption\|status' "$doc" || {
    echo "${GATE}: BLIND — control needle ('continuation|resumption|status') not found in ${doc_rel}; the instrument cannot read this document" >&2
    exit 2
}

# ---- condition 1: a resumption / handoff section heading exists
sec_line="$(grep -niE '^#{1,6}[[:space:]].*(resumption|hand-?off)' "$doc" | head -1 | cut -d: -f1)"
if [ -z "$sec_line" ]; then
    echo "${GATE}: FAIL — ${doc_rel} carries no resumption/handoff section heading: narrating live state is not a resumption prompt (§${ANCHOR})" >&2
    exit 1
fi
sec_title="$(sed -n "${sec_line}p" "$doc" | sed 's/^#*[[:space:]]*//')"

# ---- conditions 2-4: a fenced block inside that section with runnable,
# fetch-first commands. The section ends at the next heading of the same or a
# shallower level; awk keeps the scan inside it (never a document-wide search).
block_report="$(awk -v start="$sec_line" '
    NR < start { next }
    NR > start && /^#{1,6}[[:space:]]/ { exit }
    /^[[:space:]]*```/ { inblock = !inblock; next }
    inblock {
        line = $0
        sub(/^[[:space:]]+/, "", line)
        if (line == "") next
        if (line ~ /^#/) next
        cmds++
        if (line ~ /git[[:space:]]+fetch/) fetch++
    }
    END { printf "%d %d\n", cmds + 0, fetch + 0 }
' "$doc")"
cmds="${block_report% *}"
fetches="${block_report#* }"

if [ "${cmds:-0}" -lt "$min_commands" ]; then
    echo "${GATE}: FAIL — the '${sec_title}' section carries ${cmds:-0} runnable command line(s) in fenced blocks, below the floor of ${min_commands}: a prompt a new session cannot run is not a resumption prompt (§${ANCHOR})" >&2
    exit 1
fi
if [ "${fetches:-0}" -lt 1 ]; then
    echo "${GATE}: FAIL — the '${sec_title}' block does not drive §11.4.37 fetch-before-edit (no 'git fetch' line): a resumption prompt that skips the fetch re-derives state that may already be stale (§${ANCHOR}, §11.4.37)" >&2
    exit 1
fi

echo "${GATE}: PASS — ${doc_rel} carries the '${sec_title}' section with ${cmds} runnable command line(s) in fenced blocks including ${fetches} fetch-first step(s) (§${ANCHOR})"
exit 0
