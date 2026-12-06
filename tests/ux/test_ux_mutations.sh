#!/usr/bin/env bash
# tests/ux/test_ux_mutations.sh — the paired §1.1 mutation test for the §11.4.27 `ux` type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records `ux` as COVERED on the strength of `tests/ux/test_ux.sh`.
#   A row count does not prove that suite can FAIL, and `tests/test_type_coverage.sh` refuses a COVERED
#   claim with no proof artefact. This file supplies the proof: it runs the REAL, UNMODIFIED
#   `tests/ux/test_ux.sh` twice against a MIRRORED repository root — once with the real user-visible
#   status surface and once with a MUTATED one — and requires the ux assertions to distinguish them (§1.1).
#
#   WHY A MIRRORED ROOT. `tests/ux/test_ux.sh` takes the repository root from `UX_TEST_ROOT`, and the ux
#   legs read the user-visible surface at `$ROOT/scripts/jev/jev-status.sh`. Mirroring the tree in scratch
#   (every top-level entry symlinked, with `scripts/` and `tests/` rebuilt as real directories of links)
#   lets the registered suite run byte-for-byte against a mutated surface without editing either the suite
#   or the real script. The mutation is a real UX regression, not a tampered assertion: the status surface
#   silently loses its `Mode` section, which the `ux.status_snapshot` leg exists to assert.
#
#   CASES
#     ux.control          mirrored root, real status surface   -> exit 0 (baseline, §11.4.201(1))
#     ux.mutation_applied  the mutant status surface differs from the real one
#     ux.mutation_killed   mirrored root, mutated status surface -> non-zero exit AND a
#                          `ux.status_snapshot` FAIL line
#
# Usage
#   bash tests/ux/test_ux_mutations.sh           # 0 all cases held, 1 a case failed, 77 subject SKIP
#   bash tests/ux/test_ux_mutations.sh --help    # this block
#   Environment: UX_MUTATIONS_ROOT (repo-root override; default = this file's repository)
#
# Inputs
#   tests/ux/test_ux.sh                  (the registered `ux` entry point — RUN, never edited)
#   tests/jev_live/run_matrix.sh         (the real ux driver the entry point drives)
#   scripts/jev/jev-status.sh            (the user-visible surface — copied, then mutated in the copy)
#   jq + curl (the subject self-SKIPs at 77 without them).
#
# Outputs
#   stdout: `PASS <case>` / `FAIL <case> ...` per case, the suite's failing lines indented under the FAIL,
#           then `ux-mutations: PASS=n FAIL=n`.
#   Exit codes: 0 every case held; 1 a case failed; 77 the subject could not run (§11.4.3 — never a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). The mirror contains SYMLINKS only (plus the two copied status
#   files); nothing under the real repository or $HOME is written, and the driver's own sandbox HOME is
#   its own.
#
# Dependencies
#   bash >= 4, jq, curl, coreutils. No network egress: the suite runs the driver with `--skip-live`.
#
# Determinism
#   Two runs of the (internally deterministic) ux suite per case, fixed expectations, no clocks in the
#   decision. Costs ~15 s in total.
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `ux` is the type whose coverage this proves
#   §11.4.115 the mutant run IS the observed RED for this type
#   §11.4.201 / §11.4.201(1) the gate asserts the real condition and refuses a healthy subject
#   §11.4.289 the suite drives the REAL driver and the REAL status script; only the surface degrades
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose COVERED claim names this file
#
# Classification: universal (§11.4.17) — subject path, surface path and mutation are consumer DATA.
set -uo pipefail

ROOT="${UX_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/ux/test_ux.sh"
STATUS="$ROOT/scripts/jev/jev-status.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,58p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"
[ -f "$STATUS" ] || die "status surface (the mutated subject) missing: $STATUS"
for dep in jq curl; do
  command -v "$dep" >/dev/null 2>&1 || {
    echo "SKIP ux_mutations required tool '$dep' is not installed, so the subject cannot run (reason topology_unsupported)"
    echo "ux-mutations: PASS=0 FAIL=0 SKIP=1"
    exit 77
  }
done

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/ux-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/ux-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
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
  echo "ux-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# ---- build the mirrored root ---------------------------------------------------------------------
# Every top-level entry is symlinked; `tests/` and `scripts/` are rebuilt as REAL directories of symlinks
# so exactly one file inside them — the status surface — can be replaced. The driver resolves its own root
# from its own path (`tests/jev_live/run_matrix.sh` -> ../.. = the mirror), which is why the mirror must be
# a faithful tree rather than a copy of one subtree.
MIRROR="$SB/root"
mkdir -p "$MIRROR/tests/jev_live" "$MIRROR/scripts/jev" || die "could not create the mirror"
for e in "$ROOT"/* "$ROOT"/.[!.]*; do
  [ -e "$e" ] || continue
  b="$(basename "$e")"
  case "$b" in tests|scripts|.|..) continue ;; esac
  ln -s "$e" "$MIRROR/$b" || die "could not link $b into the mirror"
done
for e in "$ROOT"/tests/*; do
  b="$(basename "$e")"
  [ "$b" = jev_live ] && continue
  ln -s "$e" "$MIRROR/tests/$b" || die "could not link tests/$b into the mirror"
done
for e in "$ROOT"/tests/jev_live/*; do
  ln -s "$e" "$MIRROR/tests/jev_live/$(basename "$e")" || die "could not link tests/jev_live into the mirror"
done
for e in "$ROOT"/scripts/*; do
  b="$(basename "$e")"
  [ "$b" = jev ] && continue
  ln -s "$e" "$MIRROR/scripts/$b" || die "could not link scripts/$b into the mirror"
done
for e in "$ROOT"/scripts/jev/*; do
  b="$(basename "$e")"
  [ "$b" = jev-status.sh ] && continue
  ln -s "$e" "$MIRROR/scripts/jev/$b" || die "could not link scripts/jev/$b into the mirror"
done
ln -s "$STATUS" "$MIRROR/scripts/jev/jev-status.sh" || die "could not link the real status surface"

# ---- control: unmutated mirror, real suite, must be GREEN ---------------------------------------
UX_TEST_ROOT="$MIRROR" bash "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "ux.control the real tests/ux/test_ux.sh exits 0 on the unmutated mirrored root ($(tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP ux_mutations the subject SKIPped (exit 77) — a dependency is absent, so there is nothing to mutate (reason artifact_not_yet_built)"
  echo "ux-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "ux.control the real ux suite exits $CTL_RC on the UNMUTATED mirror — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -8 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation: the status surface loses its `Mode` section -----------------------------------
# The wrapper runs the REAL status script and drops the `Mode` line: the user-visible snapshot degrades
# exactly the way the `ux.status_snapshot` leg forbids. Every other subject file stays real.
MUT="$MIRROR/scripts/jev/jev-status.sh"
rm -f "$MUT" || die "could not replace the mirrored status surface"
{
  printf '#!/usr/bin/env bash\n'
  printf '# MUTATION (test_ux_mutations.sh): the user-visible status surface loses its Mode section.\n'
  printf 'exec bash %q "$@" | sed "/^Mode/d"\n' "$STATUS"
} >"$MUT" || die "could not write the mutant status surface"
if cmp -s "$STATUS" "$MUT"; then
  fail "ux.mutation_applied the mutant surface is byte-identical to scripts/jev/jev-status.sh — nothing was mutated"
  finish
  exit 1
else
  pass "ux.mutation_applied the mutant surface differs from scripts/jev/jev-status.sh (the Mode section is dropped)"
fi

# ---- the mutation must be KILLED by the real, unmodified suite ----------------------------------
UX_TEST_ROOT="$MIRROR" bash "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -q 'ux.status_snapshot' "$SB/mutant.log" && grep -q '^FAIL ux.status_snapshot' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "ux.mutation_killed the real ux suite exits $MUT_RC and FAILs 'ux.status_snapshot' against the degraded surface — the ux assertions are load-bearing (§1.1)"
else
  fail "ux.mutation_killed expected a non-zero exit AND a 'FAIL ux.status_snapshot' line; measured exit=$MUT_RC signature=$sig — the ux assertions are decoration; tail:"
  tail -8 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
