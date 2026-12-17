#!/usr/bin/env bash
# tests/challenges/test_challenges_mutations.sh — the paired §1.1 mutation test for the §11.4.27
# `Challenges` type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records `Challenges` on the strength of
#   `tests/challenges/test_challenges.sh`, which drives the real `submodules/challenges` framework. A row
#   count and a green run do not prove that entry point can FAIL, and `tests/test_type_coverage.sh`
#   refuses a COVERED claim with no proof artefact. This file supplies the outer proof: it runs the REAL,
#   UNMODIFIED entry point twice against a MIRRORED repository root — once as the repository really is and
#   once with the AUDITED REPOSITORY MUTATED — and requires the Challenges assertions to distinguish them
#   (§1.1).
#
#   TWO LAYERS, STATED SO NEITHER IS MISTAKEN FOR THE OTHER (§11.4.6):
#     * the entry point carries its OWN in-run §1.1 mutations (`challenges.mutation_assertion` mutates a
#       declared expectation, `challenges.mutation_validator` duplicates a challenge id). Those prove the
#       FRAMEWORK's engine and validator are load-bearing.
#     * this file proves the TYPE-LEVEL verdict is load-bearing: the same registered entry point exits
#       non-zero when its subject regresses. The mutation is a real regression of the audited repository —
#       `Constitution.md` is replaced by a stub, so the `contains`/existence assertions the real bank
#       declares against this repository must fail — never a tampered assertion.
#
#   CASES
#     challenges.control          mirrored root, real subject   -> exit 0 (baseline, §11.4.201(1))
#     challenges.mutation_applied  the mirrored subject differs from the real Constitution.md
#     challenges.mutation_killed   mirrored root, mutated subject -> non-zero exit AND a
#                                  `challenges.assertions_pass` FAIL line
#
# Usage
#   bash tests/challenges/test_challenges_mutations.sh           # 0 all cases held, 1 failed, 77 SKIP
#   bash tests/challenges/test_challenges_mutations.sh --help    # this block
#   Environment: CHALLENGES_MUTATIONS_ROOT (repo-root override; default = this file's repository)
#
# Inputs
#   tests/challenges/test_challenges.sh          (the registered `Challenges` entry point — RUN, unedited)
#   tests/challenges/banks/constitution-hub.bank.json  (the declared challenges, COPIED into the mirror so
#                                                 a mutated subject cannot corrupt the tracked bank)
#   submodules/challenges                        (the pinned framework; symlinked into the mirror)
#   go (the entry point SKIPs its Go legs at 77 when it is absent).
#
# Outputs
#   stdout: `PASS <case>` / `FAIL <case> ...` per case, the entry point's failing lines indented under the
#           FAIL, then `challenges-mutations: PASS=n FAIL=n`.
#   Exit codes: 0 every case held; 1 a case failed; 77 the subject could not run (§11.4.3 — never a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). The mirror holds SYMLINKS to the real repository plus ONE copied
#   bank directory; the tracked bank, the pinned submodule and $HOME are never written.
#
# Dependencies
#   bash >= 4, go, git, coreutils. No network: the entry point builds with GOPROXY=off.
#
# Determinism
#   Two runs, fixed expectations, no clocks in the decision. Costs ~4 s (the Go build is cached from the
#   registered run; a cold cache makes the first case slower, never different).
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `Challenges` is the type whose coverage this proves (incl. §11.4.27(B))
#   §11.4.115 the mutant run IS the observed RED for this type
#   §11.4.201 / §11.4.201(1) the gate asserts the real condition and refuses a healthy subject
#   §11.4.289 the framework, bank loader, validator and assertion engine are the real ones
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose disposition names this file
#
# Classification: universal (§11.4.17) — subject path, subject file and mutation are consumer DATA.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="${CHALLENGES_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/challenges/test_challenges.sh"
BANKS="$ROOT/tests/challenges/banks"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"
[ -d "$BANKS" ]   || die "bank directory missing: $BANKS"
if [ ! -d "$ROOT/submodules/challenges" ]; then
  echo "SKIP challenges_mutations submodules/challenges is not checked out, so the subject would SKIP and there is nothing to mutate (reason topology_unsupported)"
  echo "challenges-mutations: PASS=0 FAIL=0 SKIP=1"
  exit 77
fi
command -v go >/dev/null 2>&1 || {
  echo "SKIP challenges_mutations 'go' is not installed, so the framework legs cannot run (reason topology_unsupported)"
  echo "challenges-mutations: PASS=0 FAIL=0 SKIP=1"
  exit 77
}

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/challenges-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/challenges-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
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
  echo "challenges-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# ---- build the mirrored root ---------------------------------------------------------------------
# Every top-level entry is symlinked (so the pinned submodule, the harness and the real Constitution.md are
# used as they are); `tests/challenges/banks` is COPIED so the tracked bank is never a write target, and
# `Constitution.md` is materialised in the mirror so the mutation can replace it for the second case.
MIRROR="$SB/root"
mkdir -p "$MIRROR/tests/challenges" || die "could not create the mirror"
for e in "$ROOT"/* "$ROOT"/.[!.]*; do
  [ -e "$e" ] || continue
  b="$(basename "$e")"
  case "$b" in tests|Constitution.md|.|..) continue ;; esac
  ln -s "$e" "$MIRROR/$b" || die "could not link $b into the mirror"
done
for e in "$ROOT"/tests/*; do
  b="$(basename "$e")"
  [ "$b" = challenges ] && continue
  ln -s "$e" "$MIRROR/tests/$b" || die "could not link tests/$b into the mirror"
done
ln -s "$ROOT/tests/challenges/harness" "$MIRROR/tests/challenges/harness" || die "could not link the harness"
cp -R "$BANKS" "$MIRROR/tests/challenges/banks" || die "could not copy the bank directory"
cp "$ROOT/Constitution.md" "$MIRROR/Constitution.md" || die "could not copy Constitution.md into the mirror"

# ---- control: unmutated mirror, real entry point, must be GREEN ---------------------------------
CHALLENGES_TEST_ROOT="$MIRROR" bash "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "challenges.control the real tests/challenges/test_challenges.sh exits 0 on the unmutated mirrored root ($(tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP challenges_mutations the subject SKIPped (exit 77) — a dependency is absent, so there is nothing to mutate (reason artifact_not_yet_built)"
  echo "challenges-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "challenges.control the real Challenges entry point exits $CTL_RC on the UNMUTATED mirror — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -8 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation: the audited repository loses its Constitution.md ------------------------------
# The bank declares assertions against this repository's governance file; replacing it with a stub is the
# regression those assertions exist to catch.
MUTATED="$MIRROR/Constitution.md"
{
  printf '# MUTATION (test_challenges_mutations.sh): the audited repositorys governance file is a stub.\n'
  printf '# Every mandate/assertion the real bank declares against Constitution.md must now fail.\n'
} >"$MUTATED" || die "could not write the mutated Constitution.md"
if cmp -s "$ROOT/Constitution.md" "$MUTATED"; then
  fail "challenges.mutation_applied the mutated Constitution.md is identical to the real one — nothing was mutated"
  finish
  exit 1
else
  pass "challenges.mutation_applied the mirrored Constitution.md differs from the real one (replaced by a stub)"
fi

# ---- the mutation must be KILLED by the real, unmodified entry point ----------------------------
CHALLENGES_TEST_ROOT="$MIRROR" bash "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -q '^FAIL challenges.assertions_pass' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "challenges.mutation_killed the real Challenges entry point exits $MUT_RC and FAILs 'challenges.assertions_pass' against the mutated subject — the type-level verdict is load-bearing (§1.1)"
else
  fail "challenges.mutation_killed expected a non-zero exit AND a 'FAIL challenges.assertions_pass' line; measured exit=$MUT_RC signature=$sig — the entry point's verdict is decoration; tail:"
  tail -10 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
