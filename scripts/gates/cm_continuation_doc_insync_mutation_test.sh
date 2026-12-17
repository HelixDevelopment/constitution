#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_continuation_doc_insync_mutation_test.sh — §1.1 paired mutation test for
# CM-CONTINUATION-DOC-INSYNC.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1). Each sub-case mutates the
# CONDITION the gate asserts — the document's existence, tracked-ness, revision
# header, timestamp validity, substance or conflict-marker state — and requires
# the matching FAIL reason (or SKIP for a project that declares no document).
# A restore must PASS again. All work happens in a disposable mktemp -d scratch
# repository (§11.4.84, §11.4.287).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_continuation_doc_insync_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_continuation_doc_insync.sh"

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

git -C "${D:?}" init -q
git -C "${D:?}" config user.email t@example.invalid
git -C "${D:?}" config user.name t
mkdir -p "$D/docs"

write_doc() {                         # <revision> <last-modified> <filler-lines>
    {
        echo "# CONTINUATION — resume point"
        echo
        echo "| Field | Value |"
        echo "|---|---|"
        printf '| Revision | %s |\n' "$1"
        printf '| Last modified | %s |\n' "$2"
        echo
        local i=0
        while [ "$i" -lt "${3:-0}" ]; do echo "- state line $i"; i=$((i + 1)); done
    } > "$D/docs/CONTINUATION.md"
}

commit() { git -C "${D:?}" add -A >/dev/null 2>&1; git -C "${D:?}" commit -qm "$1" >/dev/null 2>&1; }

expect_rc() {                         # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$D" >"$OUT" 2>&1
    rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# T1 golden-good
write_doc 7 "$NOW" 25
commit good
expect_rc "T1 golden-GOOD (present, tracked, header-valid, substantial)" 0 "VERDICT: PASS"

# T2 mutation — NO_REVISION_HEADER
write_doc 7 "$NOW" 25
sed -i '/^| Revision |/d' "$D/docs/CONTINUATION.md"
commit no-rev
expect_rc "T2 mutation (revision header row removed)" 1 "NO_REVISION_HEADER"

# T3 mutation — BAD_TIMESTAMP
write_doc 7 "yesterday-ish" 25
commit bad-ts
expect_rc "T3 mutation (unparseable Last modified)" 1 "BAD_TIMESTAMP"

# T4 mutation — FUTURE_TIMESTAMP (a fabricated stamp, §11.4.6)
FUT="$(date -u -d '+3 days' +%Y-%m-%dT%H:%M:%SZ)"
write_doc 7 "$FUT" 25
commit future-ts
expect_rc "T4 mutation (Last modified in the future)" 1 "FUTURE_TIMESTAMP"

# T5 mutation — TOO_THIN (a placeholder, not a resumption document)
write_doc 7 "$NOW" 2
commit thin
expect_rc "T5 mutation (placeholder: too few non-blank lines)" 1 "TOO_THIN"

# T6 mutation — CONFLICT_MARKERS (committed conflict state)
write_doc 7 "$NOW" 25
printf '<<<<<<< HEAD\nours\n=======\ntheirs\n>>>>>>> other\n' >> "$D/docs/CONTINUATION.md"
commit conflict
expect_rc "T6 mutation (unresolved conflict markers)" 1 "CONFLICT_MARKERS"

# T7 mutation — UNTRACKED (present on disk, absent from the index)
write_doc 7 "$NOW" 25
git -C "${D:?}" rm -q --cached docs/CONTINUATION.md >/dev/null 2>&1
expect_rc "T7 mutation (document present but untracked)" 1 "UNTRACKED"

# T8 SKIP: no continuation document declared at all
rm -f "$D/docs/CONTINUATION.md"
commit removed
expect_rc "T8 no document at all correctly SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T9 restore → PASS again
write_doc 8 "$NOW" 25
commit restored
expect_rc "T9 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-CONTINUATION-DOC-INSYNC is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; missing header, bad/future timestamp, thin body, conflict markers and untracked state each FAIL citing its own reason; absence SKIPs; restore PASSes"
exit 0
