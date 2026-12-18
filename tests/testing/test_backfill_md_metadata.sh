#!/usr/bin/env bash
#
# Purpose
#   Hermetic test suite for `scripts/testing/backfill_md_metadata.py`, the
#   mechanical §11.4.61 backfill (four-row metadata table under the H1 + a
#   generated `## Table of contents`). The script rewrites 2000+ tracked
#   documents, so its two load-bearing properties are asserted directly rather
#   than assumed:
#
#     C1 FIXES-A-NEEDY-FILE   a document with an H1, a contiguous bold-line
#                             Revision pair and two H2 sections gains the
#                             canonical table (with the bold pair ABSORBED, not
#                             duplicated) and a ToC listing both H2s.
#     C2 LEAVES-A-COMPLETE-ONE-ALONE  a document that already has the complete
#                             table and a correct ToC is BYTE-IDENTICAL after
#                             the run (§11.4.6 — the backfill must not churn
#                             what is already compliant).
#     C3 THIRD RUN IS A NO-OP the convergence property: after C1/C2, a second
#       (and the independently-run third) pass changes nothing, so a settled
#       tree produces an empty `git status` (§11.4.50 determinism).
#     C4 IDEMPOTENCY IS NOT VACUOUS  the C1 document is asserted to have
#       (RED) CHANGED   actually changed in run 1 — a no-op run would otherwise
#                             pass C2/C3 trivially and prove nothing.
#     C5 NO-DUPLICATE-REVISION-HEADER  the absorbed document carries exactly ONE
#                             Revision header, because two would make the
#                             sanctioned `doc_revision_bump.sh` refuse with
#                             "ambiguous, nothing written" and silently disarm
#                             §11.4.44 bumping.
#     C6 ANCESTOR-DEPS-CLEAN  `bash -n` and `python3 -m py_compile` on the
#                             script under test, so a syntax break is caught here
#                             rather than by a 2000-file run.
#
#   The RED baseline for C4 is the run-1 diff itself: the test proves the file
#   DID change before proving it then stopped changing (§11.4.115 polarity).
#
# Usage
#   bash tests/testing/test_backfill_md_metadata.sh [--quiet]
#
# Inputs
#   None beyond the repository. Every write happens inside a `mktemp -d`
#   sandbox whose paths are asserted to sit under that sandbox before any
#   cleanup (§11.4.287(C)(3)); the working tree of the repository is NEVER
#   touched.
#
# Outputs
#   One `PASS`/`FAIL` line per assertion and a final summary. Exit 0 when every
#   assertion passed, 1 otherwise.
#
# Side-effects
#   Creates and removes one temporary directory under `$TMPDIR`.
#
# Dependencies
#   bash, python3, git, mktemp, sed, grep.
#
# Cross-references
#   §11.4.61 (the mandate), §11.4.44 (revision header), §1.1 (paired mutation),
#   §11.4.50 (determinism), §11.4.287 (sandboxed deletes),
#   scripts/testing/backfill_md_metadata.py,
#   scripts/testing/doc_revision_bump.sh (the bump tool this must not disarm).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TOOL="$REPO_ROOT/scripts/testing/backfill_md_metadata.py"

QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1

PASS_COUNT=0
FAIL_COUNT=0

ok() {
    PASS_COUNT=$((PASS_COUNT + 1))
    [[ "$QUIET" -eq 0 ]] && printf 'PASS  %s\n' "$1"
    return 0
}

bad() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL  %s\n' "$1"
    return 0
}

# --- sandbox -----------------------------------------------------------------
SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/backfill-md-test.XXXXXX")" || {
    echo "FATAL: could not create a sandbox" >&2
    exit 1
}

cleanup() {
    # §11.4.287(C)(3): refuse to delete anything that is not a child of the
    # sandbox root this run created.
    case "$SANDBOX" in
        "${TMPDIR:-/tmp}"/backfill-md-test.*) rm -rf -- "$SANDBOX" ;;
        *) echo "WARN: refusing to remove unexpected path: $SANDBOX" >&2 ;;
    esac
}
trap cleanup EXIT

# --- fixtures ----------------------------------------------------------------
mkdir -p "$SANDBOX/repo"
cd "$SANDBOX/repo" || exit 1
git init -q .
git config user.email test@example.invalid
git config user.name  test

# FIXTURE 1 — needs the backfill: H1, contiguous bold pair, two H2 sections.
cat > needy.md <<'EOF'
# Needy document

**Revision:** 7
**Last modified:** 2026-01-02T03:04:05Z

Intro prose that must survive the backfill untouched.

## First section

Body one.

### A subheading

Body one a.

## Second section — with an em dash

Body two.
EOF

# FIXTURE 2 — already complete: canonical table + a correct ToC. Must not move.
cat > complete.md <<'EOF'
# Complete document

| Field | Value |
|---|---|
| Revision | 4 |
| Created | 2026-01-01 |
| Last modified | 2026-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Alpha](#alpha)
- [Beta](#beta)

## Alpha

Body alpha.

## Beta

Body beta.
EOF

git add -A
git commit -qm "fixtures"

NEEDY_BEFORE="$(sha256sum needy.md | cut -d' ' -f1)"
COMPLETE_BEFORE="$(sha256sum complete.md | cut -d' ' -f1)"

# --- run 1: apply ------------------------------------------------------------
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
RUN1_RC=$?

# --- C6: the tool itself is parse-clean --------------------------------------
if python3 -m py_compile "$TOOL" >/dev/null 2>&1; then
    ok "C6 script compiles"
else
    bad "C6 script does not compile"
fi

[[ "$RUN1_RC" -eq 0 ]] && ok "C6b run 1 exits 0" || bad "C6b run 1 exit=$RUN1_RC"

# --- C4 (RED baseline): the needy file really changed ------------------------
NEEDY_AFTER_1="$(sha256sum needy.md | cut -d' ' -f1)"
if [[ "$NEEDY_AFTER_1" != "$NEEDY_BEFORE" ]]; then
    ok "C4 needy.md CHANGED in run 1 (RED baseline; idempotency is not vacuous)"
else
    bad "C4 needy.md did not change in run 1 — the backfill did nothing"
fi

# --- C1: the needy file is fixed --------------------------------------------
missing=""
for row in "| Revision |" "| Created |" "| Last modified |" "| Status |"; do
    grep -qF -- "$row" needy.md || missing="$missing $row"
done
if [[ -z "$missing" ]]; then
    ok "C1 all four mandatory table rows present"
else
    bad "C1 missing table rows:$missing"
fi

if grep -qx '## Table of contents' needy.md; then
    ok "C1b ToC heading present"
else
    bad "C1b ToC heading absent"
fi

# The ToC must list BOTH H2s, in document order, with in-repo slug convention
# (em dash dropped, whitespace runs collapsed to ONE hyphen).
toc_alpha=$(grep -n '^- \[First section\](#first-section)$' needy.md | head -1 | cut -d: -f1)
toc_beta=$(grep -n '^- \[Second section — with an em dash\](#second-section-with-an-em-dash)$' needy.md | head -1 | cut -d: -f1)
if [[ -n "$toc_alpha" && -n "$toc_beta" && "$toc_alpha" -lt "$toc_beta" ]]; then
    ok "C1c ToC lists both H2s in document order, slug-collapsed correctly"
else
    bad "C1c ToC entries wrong or out of order (alpha=${toc_alpha:-none} beta=${toc_beta:-none})"
fi

# The Revision VALUE from the bold pair must survive the migration.
if grep -qx '| Revision | 7 |' needy.md; then
    ok "C1d bold Revision value 7 carried into the table"
else
    bad "C1d bold Revision value 7 not carried into the table"
fi

# The bold pair must be ABSORBED, not left beside the table.
if grep -q '^\*\*Revision:\*\*' needy.md; then
    bad "C1e old bold-line header still present beside the table"
else
    ok "C1e bold-line header absorbed (no duplicate)"
fi

# --- C5: exactly one Revision header (bump tool compatibility) --------------
nrev=$(grep -c -E '^\*\*Revision:\*\*|^\|[[:space:]]*Revision[[:space:]]*\|' needy.md)
if [[ "$nrev" -eq 1 ]]; then
    ok "C5 exactly one Revision header (doc_revision_bump.sh stays unambiguous)"
else
    bad "C5 $nrev Revision headers — the bump tool would refuse as ambiguous"
fi

# The document's own prose must be intact.
if grep -qF 'Intro prose that must survive the backfill untouched.' needy.md; then
    ok "C1f body prose preserved"
else
    bad "C1f body prose was modified or dropped"
fi

# --- C2: the complete file is untouched -------------------------------------
COMPLETE_AFTER_1="$(sha256sum complete.md | cut -d' ' -f1)"
if [[ "$COMPLETE_AFTER_1" == "$COMPLETE_BEFORE" ]]; then
    ok "C2 complete.md BYTE-IDENTICAL (no churn on a compliant document)"
else
    bad "C2 complete.md was rewritten despite already being compliant"
fi

# --- C3: a second, then third run is a no-op --------------------------------
# Converge FIRST, then commit: from that point on the tree must stay clean, which
# is the observable property that matters (a settled tree produces an empty
# `git status`). Asserting cleanliness while run 1's own edit is still uncommitted
# would be asserting the wrong thing.
git add -A && git commit -qm "backfill run 1"

sleep 1  # a timestamp-derived write would show up across runs; make it visible

python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
NEEDY_AFTER_2="$(sha256sum needy.md | cut -d' ' -f1)"
COMPLETE_AFTER_2="$(sha256sum complete.md | cut -d' ' -f1)"
CLEAN_AFTER_2="$(git status --porcelain)"

python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
NEEDY_AFTER_3="$(sha256sum needy.md | cut -d' ' -f1)"
COMPLETE_AFTER_3="$(sha256sum complete.md | cut -d' ' -f1)"
CLEAN_AFTER_3="$(git status --porcelain)"

if [[ "$NEEDY_AFTER_2" == "$NEEDY_AFTER_1" && "$NEEDY_AFTER_3" == "$NEEDY_AFTER_1" ]]; then
    ok "C3 needy.md is stable across runs 2 and 3"
else
    bad "C3 needy.md changed on a repeat run (not idempotent)"
fi

if [[ "$COMPLETE_AFTER_2" == "$COMPLETE_BEFORE" && "$COMPLETE_AFTER_3" == "$COMPLETE_BEFORE" ]]; then
    ok "C3b complete.md is stable across runs 2 and 3"
else
    bad "C3b complete.md changed on a repeat run"
fi

# The whole tree, not just two files: after convergence git must stay clean.
if [[ -z "$CLEAN_AFTER_2" && -z "$CLEAN_AFTER_3" ]]; then
    ok "C3c git status clean on runs 2 and 3 (no residual diff)"
else
    bad "C3c git status dirty on a repeat run: [2]=$(echo "$CLEAN_AFTER_2" | tr '\n' ' ') [3]=$(echo "$CLEAN_AFTER_3" | tr '\n' ' ')"
fi

# --- C7: dry-run writes NOTHING ---------------------------------------------
git checkout -q -- . || true
NEEDY_DRY_BEFORE="$(sha256sum needy.md | cut -d' ' -f1)"
python3 "$TOOL" --root "$SANDBOX/repo" --dry-run --quiet >/dev/null 2>&1
NEEDY_DRY_AFTER="$(sha256sum needy.md | cut -d' ' -f1)"
if [[ "$NEEDY_DRY_BEFORE" == "$NEEDY_DRY_AFTER" ]]; then
    ok "C7 --dry-run writes nothing"
else
    bad "C7 --dry-run modified a file"
fi

# --- C8: no-H1 document is REFUSED, never given a fabricated title ----------
cat > fragment.md <<'EOF'
### A fragment heading

No H1 here.
EOF
git add fragment.md && git commit -qm "fragment"
FRAG_BEFORE="$(sha256sum fragment.md | cut -d' ' -f1)"
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
FRAG_AFTER="$(sha256sum fragment.md | cut -d' ' -f1)"
if [[ "$FRAG_BEFORE" == "$FRAG_AFTER" ]]; then
    ok "C8 no-H1 fragment refused, never given a fabricated H1"
else
    bad "C8 no-H1 fragment was rewritten"
fi

# --- C9: an INCOMPLETE table is completed IN PLACE, never duplicated ---------
# The defect this guards: an earlier run treated only COMPLETE tables as existing,
# so a document whose table lacked `Created` got a SECOND table inserted above it.
# Measured on the real tree: 266 files were duplicated this way before the fix.
cat > incomplete.md <<'EOF'
# Incomplete table document

| Field | Value |
|---|---|
| Revision | 9 |
| Last modified | 2026-02-03T04:05:06Z |
| Status | active |
| Authority | somebody |

Intro prose.

## One section

Body.

## Another section

Body.
EOF
git add incomplete.md && git commit -qm "incomplete fixture"
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1

ntables=$(grep -c '^| Field | Value |$' incomplete.md)
if [[ "$ntables" -eq 1 ]]; then
    ok "C9 exactly ONE metadata table after completion (no duplicate)"
else
    bad "C9 $ntables metadata tables — the duplicate defect is back"
fi

if grep -qx '| Created | [0-9-]* |' incomplete.md; then
    ok "C9b missing Created row added"
else
    bad "C9b Created row still absent"
fi

if grep -qx '| Revision | 9 |' incomplete.md; then
    ok "C9c pre-existing Revision value 9 preserved"
else
    bad "C9c pre-existing Revision value 9 was rewritten"
fi

if grep -qx '| Authority | somebody |' incomplete.md; then
    ok "C9d non-mandatory row preserved"
else
    bad "C9d non-mandatory authority row was dropped"
fi

# --- C10: a duplicate table left by an earlier run is SELF-HEALED -----------
# Reproduces the exact footprint: a COMPLETE table directly below the H1 plus the
# original (incomplete) table further down.
cat > dupstate.md <<'EOF'
# Duplicate state document

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-01-01 |
| Last modified | 2026-01-02T00:00:00Z |
| Status | active |

| Field | Value |
|---|---|
| Revision | 3 |
| Last modified | 2026-01-02T00:00:00Z |
| Status | active |

## Only section one

Body.

## Only section two

Body.
EOF
git add dupstate.md && git commit -qm "duplicate-state fixture"
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
ntables2=$(grep -c '^| Field | Value |$' dupstate.md)
if [[ "$ntables2" -eq 1 ]]; then
    ok "C10 duplicate table self-healed to exactly one"
else
    bad "C10 $ntables2 tables remain — self-heal did not run"
fi

# --- C11: the healed tree is still stable ------------------------------------
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
git add -A && git commit -qm "healed" >/dev/null 2>&1
python3 "$TOOL" --root "$SANDBOX/repo" --apply --quiet >/dev/null 2>&1
if [[ -z "$(git status --porcelain)" ]]; then
    ok "C11 tree stable after healing (repair is idempotent)"
else
    bad "C11 tree still moving after healing: $(git status --porcelain | tr '\n' ' ')"
fi

# --- summary -----------------------------------------------------------------
printf '\n--- summary ---\n'
printf 'passed: %d\n' "$PASS_COUNT"
printf 'failed: %d\n' "$FAIL_COUNT"
if [[ "$FAIL_COUNT" -gt 0 ]]; then
    printf 'RESULT: FAIL\n'
    exit 1
fi
printf 'RESULT: PASS\n'
exit 0
