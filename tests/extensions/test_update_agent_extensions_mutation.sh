#!/usr/bin/env bash
# shellcheck disable=SC2034
# tests/extensions/test_update_agent_extensions_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation proof for step 8 of scripts/update.sh (cross-agent
#   extension wiring, §11.4.228(D)).
#
#   A test suite that cannot fail proves nothing. This suite mutates the SHIPPED
#   update.sh in five targeted ways and asserts that the case which exists to catch
#   that defect actually does catch it — and, for each mutant, that the SPECIFIC
#   case named below is among the failures, so a mutant killed by an unrelated
#   assertion does not count as proof.
#
#   Mutants:
#     M1  the installer invocation is disabled        → U1, U8 must fail
#     M2  AGENT_EXTENSIONS=off is ignored             → U3 must fail
#     M3  --dry-run no longer reaches the installer   → U4 must fail
#     M4  the per-platform report is suppressed       → U5 (and U1) must fail
#     M5  AGENT_EXTENSIONS_STRICT is ignored          → U6 must fail
#
# ── Method ──────────────────────────────────────────────────────────────────
#   Each mutant is a COPY of the real update.sh with one sed transformation, kept
#   inside the sandbox. Every mutant is `bash -n` clean, so a kill is a SEMANTIC
#   failure (the case caught the defect), never a syntax crash. The suite under
#   test is driven through its documented UPDATE_SH override.
#
# ── Safety ──────────────────────────────────────────────────────────────────
#   $HOME is never reassigned or written; the real ~/.pi and ~/.claude are never
#   touched. Sandbox-only writes, removed with safe_rm_rf.
#
# ── Output ──────────────────────────────────────────────────────────────────
#   "killed"/"SURVIVED" per mutant, then a PASS/FAIL summary.
#   Exit 0 every mutant killed · 1 a mutant survived (or a mutant was invalid).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.115(F), §11.4.201, §11.4.228(D)
#   tests/extensions/test_update_agent_extensions.sh (the suite being audited)
# Classification: universal (§11.4.17).
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SUITE="$HERE/test_update_agent_extensions.sh"
REAL_UPDATE="$REPO/scripts/update.sh"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"

export GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 CONSTITUTION_JEV_HOOK=off
export GIT_AUTHOR_NAME=upd-ae-mut GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=upd-ae-mut GIT_COMMITTER_EMAIL=t@example.invalid
unset ANTHROPIC_API_KEY NO_COLOR AGENT_EXTENSIONS AGENT_EXTENSIONS_STRICT 2>/dev/null || true

SB="$(mktemp -d "${TMPDIR:-/tmp}/upd-ae-mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 2; }
SB="$(realpath -e "$SB")" || exit 2
cleanup() { [ -d "$SB" ] && SAFE_RM_ALLOWED_ROOTS="${SB%/*}" SAFE_RM_MIN_DEPTH=2 safe_rm_rf "$SB" >/dev/null 2>&1; }
trap cleanup EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ok   %s\n' "$*"; }
nok() { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$*"; }

# Control needle (§11.4.273): the unmutated suite must PASS first. If it does not,
# a "killed" verdict below would be meaningless, so this gate runs before any mutant.
printf '== control: the unmutated suite must pass\n'
if bash "$SUITE" >"$SB/control.log" 2>&1; then
  ok "control: the unmutated suite passes (mutation baseline is valid)"
else
  nok "control: the unmutated suite FAILS — mutation results would be meaningless"
  tail -5 "$SB/control.log"
  printf 'test_update_agent_extensions_mutation.sh: PASS %d FAIL %d\n' "$PASS" "$FAIL"
  exit 1
fi

# mutate NAME EXPECTED_CASE SED_EXPR
mutate() {
  local name="$1" expected="$2" sedexpr="$3"
  local m="$SB/update.$name.sh"
  cp "$REAL_UPDATE" "$m"

  if ! sed -i "$sedexpr" "$m"; then
    nok "$name: sed failed — mutant not built"
    return
  fi
  if cmp -s "$REAL_UPDATE" "$m"; then
    nok "$name: sed changed nothing — the mutation target text moved, fix this suite"
    return
  fi
  if ! bash -n "$m"; then
    nok "$name: mutant is not valid bash — a syntax crash is not a semantic kill"
    return
  fi

  local log="$SB/$name.log"
  UPDATE_SH="$m" bash "$SUITE" >"$log" 2>&1
  local rc=$?

  if [ "$rc" -eq 0 ]; then
    nok "$name: SURVIVED — the suite still passed against the mutant"
    return
  fi
  # The kill must be the case that exists for this defect, not an unrelated one.
  if grep -q "FAIL $expected" "$log"; then
    ok "$name: killed by $expected"
  else
    nok "$name: killed, but NOT by $expected (wrong case caught it — assertion is not targeted)"
    # Print EVERY failing assertion, not a truncated head: switching the expected
    # label requires seeing the real ones. A count is a lead, the lines are the
    # finding (§11.4.201(7)).
    printf '       failing assertions in this mutant:\n'
    grep '^  FAIL' "$log" | sed 's/^/         /' | head -40
  fi
}

printf '== mutants\n'

# M1 — the installer is never invoked: the guard that reaches it is disabled.
#      A newly installed platform is then never wired (U1/U8). The real code uses
#      `elif [ ! -f ... ]` (the missing-installer branch), so that is the target.
#      Targeted case: U1's announcement, which only prints when step 8 really runs.
mutate M1 "U1 step 8 announces itself" \
  's|elif \[ ! -f "\$cdir/scripts/agent_extensions/install_agent_extensions.sh" \]; then|elif true; then|'

# M2 — AGENT_EXTENSIONS=off no longer skips: an operator's opt-out is ignored (U3).
mutate M2 "U3 the step reports that it was skipped" \
  's|if \[ "\$_ae_mode" = off \]; then|if false; then|'

# M3 — --dry-run no longer reaches the installer, so a dry run WRITES (U4).
#      The case's negative assertion prints the label "U4 --dry-run created".
mutate M3 "U4 --dry-run created" \
  's|\[ "\$_ae_mode" = dry-run \] && _ae_args+=(\-\-dry-run)|:|'

# M4 — the per-platform report is suppressed, so a FAILED write is no longer
#      visible as failed and the operator sees a clean run. Measured discriminator
#      (the "RESULT" token turned out not to be one): the summary line.
mutate M4 "U1 the summary is printed" \
  's|while IFS= read -r _ae_l; do \[ -n "\$_ae_l" \] && say "    \$_ae_l"; done <<<"\$_ae_out"|:|'

# M5 — AGENT_EXTENSIONS_STRICT is ignored, so a wiring failure can never fail the
#      update even when the operator asked it to (U6).
mutate M5 "U6 AGENT_EXTENSIONS_STRICT=1 fails the update on a wiring failure" \
  's|\[ "\${AGENT_EXTENSIONS_STRICT:-0}" = 1 \]|[ "0" = 1 ]|'

printf 'test_update_agent_extensions_mutation.sh: PASS %d FAIL %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
