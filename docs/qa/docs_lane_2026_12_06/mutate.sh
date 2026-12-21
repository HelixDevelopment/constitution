#!/usr/bin/env bash
# Purpose: mutation proof for docs/qa/docs_lane_2026_12_06/check.sh — each mutant reverts ONE fix and
#          the corresponding assertion must FAIL (a guard that cannot fail proves nothing, §1.1).
# Usage:   bash docs/qa/docs_lane_2026_12_06/mutate.sh
# Inputs:  the three guarded documents in this working tree.
# Outputs: one KILLED / SURVIVED line per mutant; exit 0 when every mutant is killed, 1 otherwise.
# Side-effects: writes only inside a mktemp -d directory, removed on exit.
# Dependencies: bash 4.4+, grep, sed, mktemp.
# Cross-references: check.sh (the guard), docs/Issues.md CON-111 CON-272 CON-428.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/../../.." && pwd)"
W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT

seed() { # seed <dir>: a throwaway copy of the three guarded documents
  local d="$1"
  mkdir -p "$d/docs/faq" "$d/docs/qa/secscan_deadlock_2026_11_16" \
           "$d/docs/guides" "$d/docs/scripts" \
           "$d/docs/qa/engine_created_at_2026_11_13/round2" \
           "$d/docs/optimization/.mermaid_assets"
  cp "$SRC/docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md" "$d/docs/optimization/"
  cp "$SRC/docs/optimization/.mermaid_assets/"*.png "$d/docs/optimization/.mermaid_assets/"
  cp "$SRC/docs/faq/extensions_faq.md" "$d/docs/faq/"
  cp "$SRC/README.md" "$d/"
  cp "$SRC/docs/qa/secscan_deadlock_2026_11_16/README.md" "$d/docs/qa/secscan_deadlock_2026_11_16/"
  cp "$SRC/docs/guides/pr_delivery_task_guide.md" "$d/docs/guides/"
  cp "$SRC/docs/guides/security_hardening_scripts.md" "$d/docs/guides/"
  cp "$SRC/docs/scripts/cm_killpg_pgid_guard.md" "$d/docs/scripts/"
  cp "$SRC/docs/qa/engine_created_at_2026_11_13/apply_restore_plan.sh" "$d/docs/qa/engine_created_at_2026_11_13/"
  cp "$SRC/docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md" "$d/docs/qa/engine_created_at_2026_11_13/round2/"
}

killed=0; survived=0
run_mutant() { # run_mutant <name> <mutation shell snippet run with $d bound>
  local name="$1" snip="$2" d="$W/$1"
  seed "$d"
  local sub="$d"
  ( cd "$sub" && eval "$snip" ) || { printf 'SETUP-FAILED %s\n' "$name"; survived=$((survived + 1)); return; }
  if bash "$HERE/check.sh" --root "$d" >"$W/$name.out" 2>&1; then
    printf 'SURVIVED %s (the guard passed on the mutated document)\n' "$name"
    survived=$((survived + 1))
  else
    printf 'KILLED %s -> %s\n' "$name" "$(grep -m1 '^FAIL ' "$W/$name.out")"
    killed=$((killed + 1))
  fi
}

# M1 CON-111: put the pre-fix sentence back
run_mutant m1-item10-planned 'sed -i -E "s/^\*\*10\. .*/\*\*10. Is there a \`\/constitution\` slash command?\*\* Planned (design plan), not landed: UNCONFIRMED./" docs/faq/extensions_faq.md'
# M2 CON-111: drop the dispatcher pointer, keep everything else
run_mutant m2-item10-no-pointer 'sed -i -E "s#scripts/constitution_cmd/constitution_cmd\.sh#the dispatcher#" docs/faq/extensions_faq.md'
# M3 CON-272: truncate the Fixed cell back to R14
run_mutant m3-fixed-cell-truncated 'sed -i -E "/^\| Fixed \|/ s/; \(R15,.*\) \|$/ |/" README.md'
# M4 CON-428: put the ambiguous RED row back
run_mutant m4-red-row-ambiguous 'sed -i -E "s#\| \`red_deadlock_test_on_prefix\.txt\` \|.*#| \`red_deadlock_test_on_prefix.txt\` | RED: the new test against the unfixed script (sha256 e03c80988748a0cd...), \`HSS_DL_TIMEOUT=60\`: case 1 fails (rc 124 after the gitleaks stage reported \"control OK\"); 4/16 pass |#" docs/qa/secscan_deadlock_2026_11_16/README.md'
# M5 CON-428: drop the case-17-added sentence
run_mutant m5-case17-line-removed 'sed -i "/Case 17 was \*\*added after the RED run\*\*/d" docs/qa/secscan_deadlock_2026_11_16/README.md'
# M6 CON-428: drop the whole RED/GREEN pair section
run_mutant m6-pair-section-removed 'sed -i "s/The RED\/GREEN pair/Notes/; /^| | Suite case count when run/d; /^| RED | \*\*16\*\*/d; /^| GREEN | \*\*17\*\*/d; /^|---|---|---|---|$/d" docs/qa/secscan_deadlock_2026_11_16/README.md'
# M7 CON-271: drop the rule sentence from the PR delivery guide
run_mutant m7-roadmap-token-rule-removed 'sed -i "/must be a real item id\|must be a real item id/d; /documentation-only\|Documentation-only/d; /none-doc-only/d" docs/guides/pr_delivery_task_guide.md'
# M8 CON-008: drop the documented limit from the killpg guard guide
run_mutant 'm8-killpg-limit-removed' 'sed -i "/not recorded in \`.gitmodules\`/d; /Decision recorded (2026-12-06)/d" docs/scripts/cm_killpg_pgid_guard.md'
# M9 CON-399: drop the recorded decision from the register
run_mutant m9-con399-decision-removed 'sed -i "/Decision recorded (round 2, re-affirmed/d" docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md'
# M10 CON-429: put the fixed-count wording back in the guide
run_mutant m10-con429-fixed-count-restored 'sed -i -E "s#The blob count at which that happened is \\*\\*not a fixed number.*#with a few thousand blobs both pipes filled and the run hung#; s#Measured on the host.*##; s#pipe buffer size[^.]*\\.##" docs/guides/security_hardening_scripts.md'

# M11 CON-252: remove the mmd-09 image the fix rendered
run_mutant m11-con252-image-removed 'rm -f docs/optimization/.mermaid_assets/SPECKIT004_SUPERPOWERS_ANALYSIS.mmd-09.png'
# M12 CON-252: replace a rendered image with a degenerate (blank) one
run_mutant m12-con252-image-degenerate 'python3 -c "open(\"docs/optimization/.mermaid_assets/SPECKIT004_SUPERPOWERS_ANALYSIS.mmd-08.png\",\"wb\").write(b\"\\x89PNG\\r\\n\\x1a\\n\" + b\"0\"*100)"'

# Control: no mutation at all must PASS (a guard that always fails proves nothing either)
d="$W/control"; seed "$d"
if bash "$HERE/check.sh" --root "$d" >"$W/control.out" 2>&1; then
  printf 'CONTROL PASS (unmutated copy passes, so the guard is not a blanket refuser)\n'
else
  printf 'CONTROL FAILED (the guard refuses the unmutated copy)\n'; survived=$((survived + 1))
fi

printf 'RESULT: killed=%d survived=%d\n' "$killed" "$survived"
[ "$survived" -eq 0 ] || exit 1
