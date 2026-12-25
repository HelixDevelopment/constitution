#!/usr/bin/env bash
# tests/context/test_consumer_mode_mutation.sh
#
# Purpose : paired §1.1 mutation runner for context-efficiency WP12. Each mutant is a one-edit copy of
#           a shipped script; the matching suite MUST fail on it (KILLED) and pass on the unmutated
#           script (baseline). A mutant that survives is a defect of the suite and fails this runner.
# Usage   : bash tests/context/test_consumer_mode_mutation.sh [mutant-name ...]   (default: all, one at a time)
# Inputs  : scripts/context/consumer_mode.sh, scripts/setup.sh, scripts/install_constitution.sh, scripts/update.sh
#           (read-only); tests/context/test_consumer_mode.sh, test_consumer_setup_bytes.sh, test_consumer_update_wiring.sh.
# Outputs : "KILLED name" / "SURVIVED name" / "BAD-MUTANT name" per mutant and "RESULT: K killed, S survived".
# Exit    : 0 all killed | 1 a mutant survived or an edit did not apply | 2 environment.
# Side-effects: temporary mutant copies next to the originals (scripts/.mut_*), removed by a guarded trap;
#           the suites create their own throwaway sandboxes (env -i, temporary HOME).
# Deps    : bash, python3, nice.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12 mutations), §1.1, §11.4.224.
# Classification: universal (§11.4.17).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO" || exit 2
T=tests/context
MUT_FILES=()
cleanup() { local f; for f in "${MUT_FILES[@]}"; do [ -n "$f" ] && rm -f -- "${f:?}"; done; }
trap cleanup EXIT

# name | source | suite-kind | old | new      (python replace; exactly one occurrence required)
mutants=(
 "m1_thin_no_hooks_passes|scripts/context/consumer_mode.sh|cm|      return 1 ;;\n  esac\n}\nop_pin_full|      return 0 ;;\n  esac\n}\nop_pin_full"
 "m2_optin_without_live_hook_check|scripts/context/consumer_mode.sh|cm|  hooks_registered; hk=\$?\n  [ \"\$hk\" = 2 ] && return 2\n  [ \"\$hk\" = 0 ]|  hk=0\n  [ \"\$hk\" = 0 ]"
 "m2b_optin_evidence_not_checked|scripts/context/consumer_mode.sh|cm|grep -q '^HELIX-CTX ACTIVE' -- \"\$EVID\"|true"
 "m3_pin_to_missing_path|scripts/context/consumer_mode.sh|cm|full_text_ok() { [ -f \"\$ROOT/\$FULLREL\" ] && [ -r \"\$ROOT/\$FULLREL\" ]; }|full_text_ok() { true; }"
 "m4_pin_without_heading|scripts/context/consumer_mode.sh|cm|    elif ! heading_present \"\$CF\"; then IMP=pinned-noheading|    elif false; then IMP=pinned-noheading"
 "m5_old_hs_has_inherit|scripts/setup.sh|setup|(\${esc}|carriers/full/\${stemesc}\\\\.full\\\\.md)|(\${esc})"
"m6_setup_replaces_pin|scripts/setup.sh|setup|[ -f \"\$subp/carriers/full/\$stem.full.md\" ]|false"
 "m7_installer_thin_only|scripts/install_constitution.sh|inst|&& [ -f \"\$O_ROOT/\$HI_SUB/carriers/full/CLAUDE.full.md\" ]; }|&& false; }"
 "m8_update_wiring_removed|scripts/update.sh|wire|[ -f \"\$cdir/scripts/context/consumer_mode.sh\" ] && [ \"\$DRY\" = 0 ]; then|false; then"
)
k=0; s=0; b=0
want=("$@")
for row in "${mutants[@]}"; do
  IFS='|' read -r name src kind old new <<<"$row"
  if [ "${#want[@]}" -gt 0 ]; then m=0; for w in "${want[@]}"; do [ "$w" = "$name" ] && m=1; done; [ "$m" = 1 ] || continue; fi
  mut="$(dirname "$src")/.mut_${name}.sh"; MUT_FILES+=("$mut")
  if ! OLD="$old" NEW="$new" SRC="$src" MUT="$mut" python3 - <<'PY'
import os,sys
o=os.environ['OLD'].replace('\\n','\n'); n=os.environ['NEW'].replace('\\n','\n')
t=open(os.environ['SRC']).read()
if t.count(o)!=1: sys.exit(1)
open(os.environ['MUT'],'w').write(t.replace(o,n))
PY
  then echo "BAD-MUTANT $name (edit did not apply exactly once)"; b=$((b+1)); continue; fi
  chmod +x "$mut"
  if ! bash -n "$mut" 2>/dev/null; then echo "BAD-MUTANT $name (does not parse)"; b=$((b+1)); rm -f -- "${mut:?}"; continue; fi
  case "$kind" in
    cm)    nice -n 15 bash "$T/test_consumer_mode.sh" "$mut" >/dev/null 2>&1; rc=$? ;;
    setup) SETUP_UNDER_TEST="$REPO/$mut" nice -n 15 bash "$T/test_consumer_setup_bytes.sh" A >/dev/null 2>&1; rc=$? ;;
    inst)  INSTALLER_UNDER_TEST="$REPO/$mut" nice -n 15 bash "$T/test_consumer_setup_bytes.sh" B >/dev/null 2>&1; rc=$? ;;
    wire)  nice -n 15 bash "$T/test_consumer_update_wiring.sh" "$REPO/$mut" >/dev/null 2>&1; rc=$? ;;
  esac
  if [ "$rc" -ne 0 ]; then echo "KILLED $name"; k=$((k+1)); else echo "SURVIVED $name"; s=$((s+1)); fi
  rm -f -- "${mut:?}"
done
echo "RESULT: $k killed, $s survived, $b bad"
[ "$s" -eq 0 ] && [ "$b" -eq 0 ]
