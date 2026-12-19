#!/usr/bin/env bash
# Purpose: content guard for the docs-lane items of 2026-12-06 (CON-111, CON-272, CON-428).
# Usage:   bash docs/qa/docs_lane_2026_12_06/check.sh [--root <dir>]
# Inputs:  the three documents named below, read under <dir> (default: the repository root).
# Outputs: one "PASS <check>" / "FAIL <check>: <reason>" line per assertion; exit 0 all pass, 1 any fail.
# Side-effects: none (read-only).
# Dependencies: bash 4.4+, grep.
# Cross-references: docs/faq/extensions_faq.md, README.md, docs/qa/secscan_deadlock_2026_11_16/README.md.
#   The mutation proof is docs/qa/docs_lane_2026_12_06/mutate.sh.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --help) sed -n '2,10p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "usage: check.sh [--root <dir>]" >&2; exit 2 ;;
  esac
done

FAQ="$ROOT/docs/faq/extensions_faq.md"
README="$ROOT/README.md"
SCAN="$ROOT/docs/qa/secscan_deadlock_2026_11_16/README.md"

fails=0
pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2"; fails=$((fails + 1)); }

need_file() { [ -r "$2" ] || { fail "$1" "$2 is missing or unreadable"; return 1; }; return 0; }

# ── CON-111: FAQ item 10 states what is shipped, with pointers, and no longer calls it planned ──
if need_file con111-item10 "$FAQ"; then
  item10="$(grep -E '^\*\*10\. ' "$FAQ" || true)"
  [ -n "$item10" ] || fail con111-item10 "no '**10. ' line in $FAQ"
  case "$item10" in
    *"Planned (design plan), not landed"*) fail con111-item10 "item 10 still says the command is planned and not landed" ;;
  esac
  case "$item10" in
    *"not landed"*) fail con111-item10 "item 10 still calls the command not landed" ;;
    *) pass con111-item10 ;;
  esac
  printf '%s\n' "$item10" | grep -q 'scripts/constitution_cmd/constitution_cmd.sh' \
    && pass con111-dispatcher-pointer || fail con111-dispatcher-pointer "item 10 does not name the dispatcher scripts/constitution_cmd/constitution_cmd.sh"
  printf '%s\n' "$item10" | grep -q 'tests/constitution_cmd/' \
    && pass con111-tests-pointer || fail con111-tests-pointer "item 10 does not name tests/constitution_cmd/"
  # the pointers must resolve to real paths — checked only on a root that carries the code (a
  # documents-only copy is reported SKIP, never FAIL: refusing it would be a false positive, §11.4.201(1))
  if [ -d "$ROOT/scripts" ]; then
    [ -f "$ROOT/scripts/constitution_cmd/constitution_cmd.sh" ] \
      && pass con111-dispatcher-exists || fail con111-dispatcher-exists "scripts/constitution_cmd/constitution_cmd.sh is absent"
    [ -d "$ROOT/tests/constitution_cmd" ] \
      && pass con111-tests-exist || fail con111-tests-exist "tests/constitution_cmd/ is absent"
  else
    printf 'SKIP con111-dispatcher-exists, con111-tests-exist: %s carries no scripts/ tree (documents-only root)\n' "$ROOT"
  fi
fi

# ── CON-272: the README Fixed cell records R15 through R25, not only R1 to R14 ──
if need_file con272-fixed-cell "$README"; then
  fixed="$(grep -E '^\| Fixed \|' "$README" || true)"
  [ -n "$fixed" ] || fail con272-fixed-cell "no '| Fixed |' row in $README"
  missing=""
  for n in 15 16 17 18 19 20 21 22 23 24 25; do
    printf '%s\n' "$fixed" | grep -qE "\(R$n," || missing="$missing R$n"
  done
  [ -z "$missing" ] && pass con272-fixed-cell || fail con272-fixed-cell "the Fixed cell does not record:$missing"
fi

# ── CON-428: the RED/GREEN note names each run's case count, the added case and the proving case ──
if need_file con428-note "$SCAN"; then
  red_row="$(grep -E '^\| `red_deadlock_test_on_prefix\.txt`' "$SCAN" || true)"
  [ -n "$red_row" ] || fail con428-red-count "no red_deadlock_test_on_prefix.txt row"
  printf '%s\n' "$red_row" | grep -qE '16 cases' \
    && pass con428-red-count || fail con428-red-count "the RED row does not name the 16-case set the RED ran"
  printf '%s\n' "$red_row" | grep -qE '4 of 16' \
    && pass con428-red-passes || fail con428-red-passes "the RED row does not give 4 of 16 passes"
  grep -qE '17 of 17' "$SCAN" \
    && pass con428-green-count || fail con428-green-count "the note does not give the GREEN run's 17-of-17 count"
  grep -qiE 'case 17 was \*\*added after the RED' "$SCAN" \
    && pass con428-case17-added || fail con428-case17-added "the note does not say case 17 was added after the RED run"
  grep -qiE 'case 1 is the case that proves the deadlock|the case that' "$SCAN" \
    && pass con428-case1-proves || fail con428-case1-proves "the note does not say case 1 is the case that proves the deadlock"
  grep -qiE 'RED/GREEN pair' "$SCAN" \
    && pass con428-pair-section || fail con428-pair-section "the note has no RED/GREEN pair section (§11.4.292(E))"
fi

# ── CON-271: the PR delivery guide forbids a non-id Roadmap-Item token ──
GUIDE_PR="$ROOT/docs/guides/pr_delivery_task_guide.md"
if need_file con271-token "$GUIDE_PR"; then
  grep -q 'must be a real item id' "$GUIDE_PR" \
    && pass con271-rule-stated || fail con271-rule-stated "the guide does not state that Roadmap-Item must be a real item id"
  grep -q 'none-doc-only' "$GUIDE_PR" \
    && pass con271-token-named || fail con271-token-named "the guide does not name none-doc-only as a non-id token"
  grep -qi 'documentation-only' "$GUIDE_PR" \
    && pass con271-doc-only-rule || fail con271-doc-only-rule "the guide does not say documentation-only work is registered as its own item"
fi

# ── CON-008: the killpg guard guide records the unrecorded-gitlink limit and the decision ──
KG="$ROOT/docs/scripts/cm_killpg_pgid_guard.md"
if need_file con008-limit "$KG"; then
  grep -q 'not recorded in `.gitmodules`' "$KG" \
    && pass con008-limit || fail con008-limit "the guide does not document the unrecorded-name (N-2) limit"
  grep -qi 'Decision recorded' "$KG" \
    && pass con008-decision || fail con008-decision "the guide carries no recorded decision on the threat model"
fi

# ── CON-399: the per-row limit stays documented AND the decision is recorded ──
APPLIER="$ROOT/docs/qa/engine_created_at_2026_11_13/apply_restore_plan.sh"
REGISTER="$ROOT/docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md"
if need_file con399-header "$APPLIER"; then
  grep -q 'Rows are applied ONE BY ONE' "$APPLIER" \
    && pass con399-header || fail con399-header "the applier header no longer documents the one-by-one limit"
fi
if need_file con399-decision "$REGISTER"; then
  if grep -q 'D-06' "$REGISTER" && grep -qi 'Decision recorded' "$REGISTER"; then
    pass con399-decision
  else
    fail con399-decision "the register records no decision for D-06"
  fi
fi

# ── CON-429: the guide says the threshold is host-dependent and names the measured value ──
GUIDE_SEC="$ROOT/docs/guides/security_hardening_scripts.md"
if need_file con429-guide "$GUIDE_SEC"; then
  grep -q 'pipe buffer size' "$GUIDE_SEC" \
    && pass con429-pipe-buffer || fail con429-pipe-buffer "the guide does not say the threshold depends on the pipe buffer size"
  grep -q 'F_GETPIPE_SZ' "$GUIDE_SEC" \
    && pass con429-measured || fail con429-measured "the guide names no measured host value"
  if grep -q 'with a few thousand blobs both pipes filled' "$GUIDE_SEC"; then
    fail con429-no-fixed-count "the guide still states a few thousand blobs as the fill point"
  else
    pass con429-no-fixed-count
  fi
fi

# ── CON-252: every mermaid block in the SPECKIT004 document has a non-degenerate image ──
DOC252="$ROOT/docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md"
ASSETS252="$ROOT/docs/optimization/.mermaid_assets"
if need_file con252-doc "$DOC252"; then
  blocks="$(grep -c '^```mermaid$' "$DOC252")"
  images="$(find "$ASSETS252" -name 'SPECKIT004_SUPERPOWERS_ANALYSIS.mmd-*.png' 2>/dev/null | wc -l)"
  [ "$blocks" -gt 0 ] && pass con252-blocks-present || fail con252-blocks-present "the document has no mermaid block"
  [ "$blocks" -eq "$images" ] && pass con252-one-image-per-block \
    || fail con252-one-image-per-block "$blocks mermaid block(s) in the document, $images image(s) in .mermaid_assets"
  degenerate=""
  n=1
  while [ "$n" -le "$blocks" ]; do
    m=$(printf '%02d' "$n")
    f="$ASSETS252/SPECKIT004_SUPERPOWERS_ANALYSIS.mmd-$m.png"
    [ -f "$f" ] || { degenerate="$degenerate mmd-$m(absent)"; n=$((n + 1)); continue; }
    sz=$(wc -c <"$f")
    [ "$sz" -ge 4096 ] || degenerate="$degenerate mmd-$m(${sz}B below the 4 KiB size floor)"
    n=$((n + 1))
  done
  [ -z "$degenerate" ] && pass con252-images-non-degenerate || fail con252-images-non-degenerate "degenerate image(s):$degenerate"
fi

if [ "$fails" -ne 0 ]; then
  printf 'RESULT: FAIL (%d assertion(s) failed)\n' "$fails"
  exit 1
fi
printf 'RESULT: PASS\n'
