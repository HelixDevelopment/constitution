#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_release_badge_settle.sh — CM-RELEASE-BADGE-SETTLE (§11.4.259, §11.4.60, §1.1)
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The release engine must leave the README badge row AGREEING with the tree it just
# committed. Two ORDER invariants make that true, and both were violated:
#
#   FAIL-A  the release engine never refreshes the ROOT GOVERNANCE TWINS.
#           compute_badges.sh judges a twin from its git commit time, and the
#           exporter's §11.4.60 class set stops at the class instances, so
#           Constitution/CLAUDE/AGENTS/QWEN/GEMINI/CHANGELOG need the dedicated
#           sync_governance_twins.sh producer. Measured 2026-12-05 on this tree:
#           TWIN_DOCS_STALE=6 -> Twins badge RED -> Readiness `blocked`, for a
#           reason the release could have fixed and never did. A second, latent
#           half: the producer was committed mode 100644, so every `-x`-gated
#           caller silently skipped it.
#
#   FAIL-B  the badge row is written BEFORE the release commit and never settled
#           AFTER it. Because freshness is read from COMMIT TIME, the row written
#           in PREPARE cannot equal the row computed once the release commit
#           exists whenever that commit changes a twin's freshness — which is the
#           normal case, since PREPARE regenerates the twins. MEASURED 2026-12-05
#           in a scratch clone with no tag created: `compute_badges.sh --check`
#           exited 0 before the commit and 1 after it. Phase 6's tagger refuses on
#           exactly that check, so the release could not fire: a
#           RELEASE-CORRUPTOR, not a cosmetic drift.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# This gate is STRUCTURAL: it reads the engine and asserts the two ORDER
# invariants are present (the twins producer invoked in PREPARE, and a bounded
# post-commit settle that re-checks compute_badges.sh --check before the tag).
# It does NOT prove the badge values are correct — compute_badges.sh owns that,
# and its own selftest is the golden-good/golden-bad guard for it. What this gate
# proves is that the engine cannot hand the tagger a row it never reconciled.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_release_badge_settle.sh [--root DIR]
#
# ── Exit ─────────────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 3 SKIP (no release engine in this project — §11.4.96)
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <root>/scripts/release/release_all.sh, <root>/scripts/testing/sync_governance_twins.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   none (read-only)
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash. No network. No git writes.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_release_badge_settle_mutation_test.sh (§1.1 pair),
#   scripts/badges/compute_badges.sh, scripts/testing/sync_governance_twins.sh,
#   scripts/testing/update_readme_badges.sh, §11.4.259, §11.4.60, §11.4.6,
#   §11.4.201(1), §1.1
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT="${2:?--root needs a directory}"; shift 2 ;;
        -h|--help) sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_release_badge_settle: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
done

ENGINE="$ROOT/scripts/release/release_all.sh"
TWINS="$ROOT/scripts/testing/sync_governance_twins.sh"

# §11.4.96 latent binding: a project that ships no release engine is not bound by
# its ORDER, and refusing here would be the §11.4.201(1) false-positive.
if [ ! -f "$ENGINE" ]; then
    printf 'SKIP: no release engine at %s (this project does not ship one)\n' "$ENGINE"
    exit 3
fi

fails=0
fail() { printf 'FAIL: %s\n' "$*"; fails=$((fails + 1)); }

# FAIL-A — the governance-twins producer must be invoked, and must be executable
# (a mode-100644 producer is skipped by every `-x`-gated caller: measured).
if [ ! -f "$TWINS" ]; then
    printf 'note: no governance-twins producer in this project (nothing to refresh)\n'
else
    grep -q 'sync_governance_twins\.sh' "$ENGINE" \
        || fail "the release engine never invokes sync_governance_twins.sh, so the root governance twins can never be made current before the badges are computed (§11.4.60)"
    [ -x "$TWINS" ] \
        || fail "sync_governance_twins.sh is not executable, so every -x-gated caller silently skips it (measured: mode 100644 in the committed index)"
fi

# FAIL-B — the badge row must be settled AFTER the release commit and re-checked
# BEFORE the tag. Order is what is asserted, not merely presence.
if ! grep -q 'compute_badges\.sh' "$ENGINE"; then
    printf 'note: this engine does not use compute_badges.sh (nothing to settle)\n'
else
    grep -q 'post_commit_badges\|badge row settled against the release commit' "$ENGINE" \
        || fail "the release engine never settles the README badge row against the release commit, so compute_badges.sh --check can pass in PREPARE and fail in the tagger (§11.4.259): the release cannot fire"
    grep -q -- '--amend --no-edit' "$ENGINE" \
        || fail "the refreshed badge row is not folded into the release commit; without that, the tag would be cut on a tree whose README disagrees with it (§11.4.264: build once, promote that)"
    # the settle must run BEFORE the push, so nothing already published is rewritten (§11.4.113)
    settle_line="$(grep -n 'post_commit_badges\|badge row settled against the release commit' "$ENGINE" | head -1 | cut -d: -f1)"
    push_line="$(grep -n 'push_all_upstreams\.sh.*--apply\|git push --all' "$ENGINE" | head -1 | cut -d: -f1)"
    if [ -n "$settle_line" ] && [ -n "$push_line" ] && [ "$settle_line" -gt "$push_line" ]; then
        fail "the badge settle is ordered AFTER the push (line $settle_line > $push_line); a commit amended after publication rewrites published history (§11.4.113)"
    fi
fi

if [ "$fails" -ne 0 ]; then
    printf 'RESULT: FAIL (%s invariant(s) violated)\n' "$fails"
    exit 1
fi
printf 'PASS: the release engine refreshes the governance twins and settles the badge row against the release commit before tagging\n'
exit 0
