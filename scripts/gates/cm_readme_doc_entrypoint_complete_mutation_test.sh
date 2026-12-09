#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_readme_doc_entrypoint_complete_mutation_test.sh — §1.1 paired mutation test
# for cm_readme_doc_entrypoint_complete.sh (§11.4.212).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate DISCRIMINATES: a clean tree PASSes and a tree carrying a real
# violation FAILs. Without this the gate is decoration (§11.4.115(F)).
#
# ── D43 compliance (the whole point of this header) ──────────────────────────
# Every case mutates the CONDITION — the DOCUMENT TREE the gate measures — and
# never the ARTEFACT the gate reads.
#
# The tempting-but-worthless mutation is to lower the baseline file: that proves
# only that the gate can compare two integers, because the gate's own input was
# changed. It does not show the gate can SEE an orphan. So NO case here touches a
# baseline to manufacture a verdict. Instead each case builds a scratch document
# tree with a real orphan (a doc no link reaches from the entry) and asserts the
# gate reports it, then removes it and asserts the gate goes quiet again.
#
# One case DOES pass a different --baseline value. It is deliberately labelled
# ARTEFACT-CONTROL and its assertion is the opposite of a proof: it must NOT be
# counted as evidence the gate works. It exists to show the baseline is honoured,
# and it is the only place a baseline is varied.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_readme_doc_entrypoint_complete_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_ENTRY_GATE_ROOT  optional; root holding the gate + instrument (default:
#                       two levels above this script). Consumer DATA (§11.4.35).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS/FAIL lines on stdout and a closing tally.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as demanded
#   1 at least one case did not
#   2 BLIND — the gate or its instrument is missing/unreadable, so nothing was
#     actually proven (never reported as success, §11.4.201(4))
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# Creates and removes one mktemp -d sandbox. Nothing outside it is written.
# The real repository tree is never modified and no baseline is edited.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git (the instrument walks tracked files), mktemp
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_readme_doc_entrypoint_complete.sh
#   docs/scripts/cm_readme_doc_entrypoint_complete.md
#   §1.1, §11.4.212, §11.4.115(F), §11.4.201(7)(b), §11.4.287

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${CM_ENTRY_GATE_ROOT:-$(cd "$HERE/../.." && pwd)}"
GATE="$HERE/cm_readme_doc_entrypoint_complete.sh"

if [ ! -f "$GATE" ]; then
    printf 'BLIND — gate not found at %s\n' "$GATE" >&2
    exit 2
fi
if ! bash -n "$GATE" 2>/dev/null; then
    printf 'BLIND — gate does not parse (%s); nothing can be proven\n' "$GATE" >&2
    exit 2
fi

pass=0
fail=0
blind=0

ok()   { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad()  { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }
bl()   { blind=$((blind + 1)); printf 'BLIND %s\n' "$1"; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/entry-mut.XXXXXX")" || { printf 'BLIND mktemp\n' >&2; exit 2; }
cleanup() {
    # §11.4.287(C)(3): only ever remove the sandbox this run created.
    case "$SB" in
        "${TMPDIR:-/tmp}"/entry-mut.*) rm -rf -- "$SB" ;;
        *) printf 'WARN: refusing to remove unexpected path: %s\n' "$SB" >&2 ;;
    esac
}
trap cleanup EXIT

# ---- helper: build a scratch document tree with or without one real orphan ----
# $1 = target dir, $2 = "orphan" to plant an unreachable doc, "clean" for none
build_tree() {
    local d="$1" mode="$2"
    mkdir -p "$d/docs" "$d/scripts/testing"
    # The gate DELEGATES the reachability walk (§11.4.251) and refuses to
    # substitute a second implementation, so the fixture must carry the real
    # instrument — otherwise every case is honestly BLIND and proves nothing.
    if [ -f "$ROOT/scripts/testing/doc_reachability_report.py" ]; then
        cp "$ROOT/scripts/testing/doc_reachability_report.py" "$d/scripts/testing/" || return 1
    else
        return 2
    fi
    cat > "$d/README.md" <<'MD'
# Scratch

| Document | Markdown |
|---|---|
| Guide | [guide.md](docs/guide.md) |
MD
    cat > "$d/docs/guide.md" <<'MD'
# Guide

## Table of contents

- [Guide](#guide)
MD
    if [ "$mode" = "orphan" ]; then
        # A document that NO link from README reaches. This is the violation the
        # gate measures: not a count, but reachability (§11.4.212).
        cat > "$d/docs/orphan.md" <<'MD'
# Orphan

## Table of contents

- [Orphan](#orphan)
MD
    fi
    git -C "$d" init -q . >/dev/null 2>&1 || return 1
    git -C "$d" add -A >/dev/null 2>&1 || return 1
    git -C "$d" -c user.email=t@t -c user.name=t commit -qm fixture >/dev/null 2>&1 || return 1
    return 0
}

# ---- T1: clean tree PASSes (the gate is not a constant FAIL) ----------------
D="$SB/clean"
if build_tree "$D" clean; then
    out="$(bash "$GATE" --root "$D" 2>&1)"; rc=$?
    case "$rc" in
        0) ok "T1 clean tree -> PASS (rc=0)";;
        2) bl "T1 clean tree -> BLIND (rc=2): $(printf '%s' "$out" | tail -1)";;
        *) bad "T1 clean tree -> rc=$rc, expected 0. $(printf '%s' "$out" | tail -1)";;
    esac
else
    bl "T1 could not build the clean fixture (git unavailable?)"
fi

# ---- T2: a REAL planted orphan makes the gate FAIL (the discriminating case) --
D="$SB/orphan"
if build_tree "$D" orphan; then
    # baseline 0 so any real orphan must exceed it; this is a CONDITION change
    # (the tree carries a doc that no link reaches), not an artefact change.
    printf '0\n' > "$SB/base0.txt"
    out="$(bash "$GATE" --root "$D" --baseline "$SB/base0.txt" 2>&1)"; rc=$?
    if [ "$rc" = "1" ]; then
        ok "T2 planted orphan -> FAIL (rc=1): the gate SEES an unreachable doc"
    elif [ "$rc" = "2" ]; then
        bl "T2 planted orphan -> BLIND (rc=2): $(printf '%s' "$out" | tail -1)"
    else
        bad "T2 planted orphan -> rc=$rc, expected 1. A gate that cannot see a real orphan is decoration. $(printf '%s' "$out" | tail -1)"
    fi
else
    bl "T2 could not build the orphan fixture (git unavailable?)"
fi

# ---- T3: removing the orphan returns the gate to PASS (not stuck red) -------
D="$SB/removed"
if build_tree "$D" orphan; then
    rm -f "$D/docs/orphan.md"
    git -C "$D" add -A >/dev/null 2>&1
    git -C "$D" -c user.email=t@t -c user.name=t commit -qm "remove orphan" >/dev/null 2>&1
    out="$(bash "$GATE" --root "$D" --baseline "$SB/base0.txt" 2>&1)"; rc=$?
    case "$rc" in
        0) ok "T3 orphan removed -> PASS again (the verdict tracks the tree)";;
        2) bl "T3 orphan removed -> BLIND (rc=2)";;
        *) bad "T3 orphan removed -> rc=$rc, expected 0; the gate appears stuck red. $(printf '%s' "$out" | tail -1)";;
    esac
else
    bl "T3 could not build the removal fixture (git unavailable?)"
fi

# ---- T4: missing root is BLIND, never PASS (§11.4.201(4)) -------------------
out="$(bash "$GATE" --root "$SB/does-not-exist" 2>&1)"; rc=$?
if [ "$rc" = "2" ] || [ "$rc" = "3" ]; then
    ok "T4 absent root -> rc=$rc (BLIND/SKIP), never PASS"
else
    bad "T4 absent root -> rc=$rc; an absent subject must never read as PASS"
fi

# ---- T5: ARTEFACT-CONTROL (explicitly NOT evidence the gate works) ----------
# Varying the baseline proves only that the comparison is honoured. It is
# recorded so the distinction is visible, and it is deliberately NOT counted
# toward the "does the gate see an orphan" question, which T2 answers.
D="$SB/artefact"
if build_tree "$D" clean; then
    printf '0\n' > "$SB/strict.txt"
    out="$(bash "$GATE" --root "$D" --baseline "$SB/strict.txt" 2>&1)"; rc=$?
    if [ "$rc" = "0" ]; then
        ok "T5 ARTEFACT-CONTROL baseline honoured (clean tree, baseline 0 -> PASS; NOT proof of detection)"
    else
        bl "T5 ARTEFACT-CONTROL inconclusive (rc=$rc); not counted either way"
    fi
else
    bl "T5 could not build the artefact-control fixture"
fi

# ---- T6: --ratchet keeps the baseline file's history comments (FU-7) -------
# The ratchet lowers the value line. It must keep every existing comment line
# and append one dated line; a rewrite that drops the history is the defect.
D="$SB/ratchet"
if build_tree "$D" clean; then
    {
        printf '# header kept\n'
        printf '# 2026-12-07: 207 -> 18 history note kept\n'
        printf '5\n'
    } > "$SB/ratchet.txt"
    out="$(bash "$GATE" --root "$D" --baseline "$SB/ratchet.txt" --ratchet 2>&1)"; rc=$?
    val="$(grep -v '^[[:space:]]*#' "$SB/ratchet.txt" | grep -v '^[[:space:]]*$')"
    if [ "$rc" != "0" ]; then
        bl "T6 ratchet run rc=$rc, expected 0. $(printf '%s' "$out" | tail -1)"
    elif ! grep -qx '# header kept' "$SB/ratchet.txt"; then
        bad "T6 ratchet dropped the first history comment"
    elif ! grep -qx '# 2026-12-07: 207 -> 18 history note kept' "$SB/ratchet.txt"; then
        bad "T6 ratchet dropped the dated history comment"
    elif [ "$val" != "0" ]; then
        bad "T6 ratchet value line is '$val', expected exactly one line '0'"
    elif ! grep -Eq '^# [0-9]{4}-[0-9]{2}-[0-9]{2}: ratchet 5 -> 0' "$SB/ratchet.txt"; then
        bad "T6 ratchet appended no dated '5 -> 0' line"
    else
        ok "T6 --ratchet keeps history comments, appends a dated line, value 5 -> 0"
    fi
else
    bl "T6 could not build the ratchet fixture"
fi

# ---- tally ----------------------------------------------------------------
printf '\n%d passed, %d failed, %d blind\n' "$pass" "$fail" "$blind"

if [ "$blind" -gt 0 ]; then
    printf 'BLIND — %d case(s) could not be evaluated; this run does NOT certify the gate\n' "$blind" >&2
    exit 2
fi
[ "$fail" -eq 0 ]
