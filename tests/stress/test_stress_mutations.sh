#!/usr/bin/env bash
# tests/stress/test_stress_mutations.sh — the paired §1.1 mutation test for the §11.4.27 `stress` type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records `stress` as COVERED on the strength of five rows
#   (`tests/decisions/test_chaos_stress.sh` and four `test_stress_perf.sh`). A row count does not prove
#   those suites can FAIL, and `tests/test_type_coverage.sh` refuses a COVERED claim with no proof
#   artefact. This file supplies the proof: it runs the REAL, UNMODIFIED
#   `tests/pi-constitution/test_stress_perf.sh` twice — once against a healthy subject and once against a
#   MUTATED one — and requires the stress assertions to distinguish them (§1.1).
#
#   WHY THIS SUBJECT. Of the five stress rows this is the only one that both (a) runs in under a second
#   and (b) takes its subject from an ENVIRONMENT SEAM, so the registered suite can be run byte-for-byte
#   with a mutated subject and no edit to any assertion. `tests/pi-constitution/lib.sh` reads
#   `PLAYER="${PLAYER:-…}"` and the suite stresses the audit against `$PLAYER/submodules/constitution`.
#   The mutation is therefore a real regression of the audited repository — its governance file loses the
#   mandate sections the audit asserts — not a tampered assertion.
#
#   HONEST SCOPE (§11.4.6). The mutation kills the three `stress player run N exit 0` assertions. It does
#   NOT exercise the suite's ten-run determinism assertion (that loop audits an in-sandbox fixture with no
#   environment seam), so what is proven here is that the stress type's assertions CAN fail — not that
#   every one of them has been observed failing.
#
#   CASES
#     stress.control         healthy fixture subject + the real suite -> exit 0 (baseline, §11.4.201(1))
#     stress.mutation_killed mutated fixture subject + the real suite -> non-zero exit AND a
#                            `FAIL stress player run` line
#
# Usage
#   bash tests/stress/test_stress_mutations.sh           # 0 all cases held, 1 a case failed, 77 subject SKIP
#   bash tests/stress/test_stress_mutations.sh --help    # this block
#   Environment: STRESS_MUTATIONS_ROOT (repo-root override; default = this file's repository)
#
# Inputs
#   tests/pi-constitution/test_stress_perf.sh   (the registered `stress` entry point — RUN, never edited)
#   git (optional: the fixture's audit HEAD assertion degrades honestly without it)
#   coreutils (mktemp, grep, printf).
#
# Outputs
#   stdout: `PASS <case>` / `FAIL <case> ...` per case, the suite's failing lines indented under the
#           FAIL, then `stress-mutations: PASS=n FAIL=n`.
#   Exit codes: 0 every case held; 1 a case failed; 77 the subject could not run (§11.4.3 — never a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). Both fixture "player" projects live in that scratch; the real
#   repository, the real external player project and $HOME are never written.
#
# Dependencies
#   bash >= 4, git (optional), coreutils. No network, no device, no LLM.
#
# Determinism
#   Two fixed runs, boolean expectations, no clocks in the decision: consecutive runs return the same
#   verdict. Costs ~2 s in total.
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `stress` is the type whose coverage this proves
#   §11.4.115 the mutant run IS the observed RED for this type
#   §11.4.201 / §11.4.201(1) the gate asserts the real condition and refuses a healthy subject
#   §11.4.289 the fixture is a real git repository with real governance files, never a mock service
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose COVERED claim names this file
#
# Classification: universal (§11.4.17) — subject path, seam name and mutation are consumer DATA.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="${STRESS_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/pi-constitution/test_stress_perf.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,58p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/stress-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/stress-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
# shellcheck disable=SC2329  # invoked indirectly: `trap cleanup EXIT` below
cleanup() {
  [ -n "${SB:-}" ] || return 0
  if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
    SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SB" >/dev/null 2>&1
  else
    rm -rf -- "${SB:?}"
  fi
}
trap cleanup EXIT

PASS_N=0; FAIL_N=0
pass() { echo "PASS $*"; PASS_N=$((PASS_N + 1)); }
fail() { echo "FAIL $*"; FAIL_N=$((FAIL_N + 1)); }
finish() {
  echo "stress-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# make_player DIR MODE — a fixture consumer project whose `submodules/constitution` is a real git repo
# carrying the four mandate sections the audit looks for. MODE=broken applies the MUTATION: the CLAUDE.md
# governance file loses those sections, which is exactly the regression the audit (and therefore the
# stress suite) exists to catch.
make_player() {
  local d="$1" mode="$2" c f
  c="$d/submodules/constitution"
  mkdir -p "$c" || return 1
  printf '# fixture consumer project\n' >"$d/README.md"
  for f in Constitution.md CLAUDE.md AGENTS.md; do
    {
      printf '# %s (TEST FIXTURE)\n\n' "$f"
      printf '### §11.4.26 — fixture mandate\n'
      printf '### §11.4.28 — fixture mandate\n'
      printf '### §11.4.31 — fixture mandate\n'
      printf '### §11.4.32 — fixture mandate\n'
    } >"$c/$f"
  done
  if [ "$mode" = broken ]; then
    # MUTATION: the audited repository degrades — its governance file no longer carries the mandates.
    printf '# CLAUDE.md (MUTATED: the mandate sections are gone)\n' >"$c/CLAUDE.md"
  fi
  if command -v git >/dev/null 2>&1; then
    (
      cd "$c" || exit 1
      git init -q -b main >/dev/null 2>&1 || exit 1
      git add -A >/dev/null 2>&1 || exit 1
      git -c user.email=stress-mutations@example.invalid -c user.name=stress-mutations \
          commit -q -m "fixture constitution" >/dev/null 2>&1
    ) || true   # git is optional: the audit's HEAD line degrades honestly when there is no commit
  fi
  return 0
}

make_player "$SB/healthy" healthy || die "could not build the healthy fixture"
make_player "$SB/broken"  broken  || die "could not build the mutated fixture"

# The two fixtures must differ, or the mutation did not land and both runs would prove nothing.
if cmp -s "$SB/healthy/submodules/constitution/CLAUDE.md" "$SB/broken/submodules/constitution/CLAUDE.md"; then
  fail "stress.mutation_applied the mutated fixture is identical to the healthy one — the mutation did not land"
  finish
  exit 1
else
  pass "stress.mutation_applied the mutated fixture's governance file differs from the healthy one (mandate sections removed)"
fi

# ---- control: healthy subject, real suite, must be GREEN -----------------------------------------
PLAYER="$SB/healthy" bash "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "stress.control the real tests/pi-constitution/test_stress_perf.sh exits 0 against a healthy subject ($(tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP stress_mutations the subject SKIPped (exit 77) — a dependency is absent, so there is nothing to mutate (reason artifact_not_yet_built)"
  echo "stress-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "stress.control the real stress suite exits $CTL_RC against a HEALTHY subject — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -6 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation must be KILLED by the real, unmodified suite -----------------------------------
PLAYER="$SB/broken" bash "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -q 'FAIL stress player run' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "stress.mutation_killed the real stress suite exits $MUT_RC and FAILs 'stress player run N exit non-zero' against the mutated subject — the stress assertions are load-bearing (§1.1)"
else
  fail "stress.mutation_killed expected a non-zero exit AND a 'FAIL stress player run' line; measured exit=$MUT_RC signature=$sig — the stress assertions are decoration; tail:"
  tail -8 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
