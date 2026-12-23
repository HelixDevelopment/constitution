#!/usr/bin/env bash
# tests/install/test_e2e_mutations.sh -- paired §1.1 mutation driver for the §11.4.27 `e2e` test type.
#
# Purpose
#   A test type is COVERED only when the suites that carry it have been SEEN TO FAIL (§11.4.27 + §1.1 +
#   §11.4.115(F) + §11.4.201). The four `e2e` rows (`tests/{install,extensions,pi-constitution,sync}/
#   test_e2e.sh`) drive the REAL installer over a local HTTP server, over `file://`, and on a real
#   pseudo-terminal, but nothing proved they can FAIL — so the matrix honestly recorded the type PARTIAL
#   rather than resting a COVERED on a row count. This driver closes that gap for the cheapest e2e entry
#   (`tests/install/test_e2e.sh`, all 31 of its assertions) by mutating the SUBJECT it measures — the
#   installer `scripts/install_constitution.sh` — and requiring the suite to go RED.
#
#   The mutation surface is ALWAYS the installer (the program under test), NEVER the suite's assertions:
#   copying the test and neutering one of its checks would only prove that a broken test is broken.
#
#   Method (the house pattern of tests/security/test_ddos_resilience_mutations.sh and
#   tests/test_run_full_suite_mutations.sh):
#     0. build ONE fixture upstream with the suite's own helper (`make_upstream` from tests/install/lib.sh,
#        which clones this repository, commits the working-tree installer + updater with the labelled
#        prompt fixtures and tags it helixconstitution-v999.0). That seed is the fixture the suite already
#        knows how to consume through its HELIX_TEST_UPSTREAM_SEED seam (tests/install/lib.sh line 117,
#        the same seam tests/install/test_unit.sh uses), so no private harness is invented here.
#     1. run `tests/install/test_e2e.sh` against the UNMUTATED seed -- the GOLDEN-GOOD control. Without it
#        a suite that always fails would "kill" every mutant for the wrong reason (§11.4.201(1)).
#     2. per mutant: reset the seed worktree to its fixture commit, apply ONE mutation to the installer
#        INSIDE THE SEED (never the live tree), commit it, move the fixture tag onto that commit, build a
#        fresh bare upstream from it, and run the UNMODIFIED suite against that upstream. A kill requires
#        a non-zero exit AND at least one failing assertion line (`  FAIL ...`): a crash with no failing
#        assertion is NOT a kill.
#     3. an anchor that does not occur EXACTLY ONCE, or a mutated file byte-identical to the original, is
#        reported BLIND and fails the run: a mutant that silently changed nothing proves nothing
#        (§11.4.201(6)-(7)).
#
# Usage
#   bash tests/install/test_e2e_mutations.sh                 # every mutant
#   bash tests/install/test_e2e_mutations.sh <ID> [...]      # only the named mutant(s)
#   bash tests/install/test_e2e_mutations.sh --list          # mutant ids, one per line
#   bash tests/install/test_e2e_mutations.sh --help
#   Exit codes: 0 = golden-good PASSED and every selected mutation was KILLED
#               1 = a survivor, or the golden-good control failed -- the type is not proven
#               2 = config error (the suite/helper/installer is missing, a mutation anchor is BLIND,
#                   or the e2e suite reported an ENVIRONMENT error)
#               77 = honest SKIP (curl/script/python3/git absent -- hardware_not_present; or the mutated
#                   suite itself SKIPped, so no verdict is attributable)
#
# Inputs
#   tests/install/test_e2e.sh          READ ONLY -- the suite under judgement (copied by the seed, never edited)
#   tests/install/lib.sh               READ ONLY -- make_upstream / tagsha / the sandbox + git isolation
#   scripts/install_constitution.sh    READ ONLY -- copied into the seed, then mutated THERE only
#   Env: TMPDIR (scratch root; everything this driver creates lives under one mktemp -d there)
#
# Outputs
#   stdout: one line per case (`GOLDEN-GOOD ... PASS|FAIL (exit N, <suite tally>)`,
#           `M<id>: KILLED|SURVIVED ... -- <first failing assertion>`, `M<id>: BLIND ...`), then
#           `RESULT: pass=<n> fail=<m> total=<t>` (the runner reads it as the summary). The full suite log of every case stays in the scratch.
#
# Side-effects
#   Creates ONE mktemp -d scratch (asserted non-empty and under the temp base before removal) and removes
#   it through the EXIT trap via scripts/lib/safe_rm.sh (§11.4.287). Inside it: the seed bare repo + seed
#   worktree, one bare upstream per mutant, and each suite run's own sandbox (TMPDIR is pointed into the
#   scratch, so a suite that leaks a sandbox still cannot outlive this driver). The repository is only
#   READ: neither tests/install/test_e2e.sh nor scripts/install_constitution.sh is ever edited in place,
#   $HOME is never read for state and never written, and there is no network egress (the upstream is a
#   local path; the suite's HTTP server binds 127.0.0.1).
#
# Dependencies
#   bash, git, curl, script (util-linux), python3, timeout, coreutils. Any absent -> honest SKIP (77).
#   A full e2e run costs ~1 min on an idle 16-core host (measured), so this driver is a `heavy` row: it
#   runs with `--include-heavy`, never in the default tier.
#
# Determinism
#   Fixed mutant order, no clocks in any verdict, no PIDs or paths in the output, and every mutation is
#   structural (a wrong path, a wrong label, an accepted-invalid input, a wrong release) rather than a
#   timing race, so two runs on the same tree return the same verdicts (§11.4.50).
#
# Cross-references
#   tests/install/test_e2e.sh                the suite whose assertions this driver proves load-bearing
#   tests/install/lib.sh                     make_upstream + the HELIX_TEST_UPSTREAM_SEED seam used here
#   docs/notes/test-type-coverage.md         the §11.4.27 matrix row (`e2e`) this evidence feeds
#   config/full_suite_manifest.tsv           the census row that registers this driver (§11.4.40)
#   tests/security/test_ddos_resilience_mutations.sh   the driver pattern this file follows
#   §11.4.27 test-type breadth · §1.1 paired mutation · §11.4.115(F) machine-written verdicts
#   §11.4.201(1)/(6)-(7) mutation-oracle honesty · §11.4.289 live, no stubs as evidence
#   §11.4.287 guarded cleanup · §11.4.18 this documentation block
#   docs/scripts/test_e2e_mutations.md       external user guide -- OWED (§11.4.18 part 2), not yet written;
#                                            the in-source block above is currently the only documentation
#
# Last verified: 2026-12-06 -- measured on this repository: GOLDEN-GOOD PASS (`e2e: PASS 31 FAIL 0`,
#   exit 0), all four mutants KILLED, `RESULT: pass=5 fail=0 total=5`, driver exit 0.
set -u
# git-env-hermetic: clear the caller's repository-locating git variables (list = CL_GIT_SCRUB_VARS of
# scripts/lib/constitution_layout.sh) so this driver behaves identically under a hook.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUBJECT="$ROOT/tests/install/test_e2e.sh"
HELPER="$ROOT/tests/install/lib.sh"
INSTALLER="$ROOT/scripts/install_constitution.sh"
TAG=helixconstitution-v999.0

die() { printf 'CONFIG-ERROR %s\n' "$1" >&2; exit 2; }
[ -r "$SUBJECT" ]  || die "the e2e suite under judgement is missing or unreadable: $SUBJECT"
[ -r "$HELPER" ]   || die "the installer test helper is missing or unreadable: $HELPER"
[ -r "$INSTALLER" ] || die "the e2e subject (the installer) is missing or unreadable: $INSTALLER"

# --- the closed mutant set --------------------------------------------------------------------------
# Each id names ONE change to the installer, and what the change proves the e2e suite can catch.
MUTANT_IDS=(inheritance-import-path report-status-not-success timeout-accepts-zero newest-tag-off-by-one)
mutant_what() {
  case "$1" in
    inheritance-import-path)
      printf '%s' "the inheritance block written into CLAUDE.md points at @constitution/... instead of @submodules/constitution/... (the project would inherit NOTHING: a pointer to a path that does not exist)" ;;
    report-status-not-success)
      printf '%s' "a successful install writes a status other than 'success' into its machine-readable report (automation reading report.json would treat a good install as not-success)" ;;
    timeout-accepts-zero)
      printf '%s' "the interactive timeout validator accepts 0 (a value the prompt itself refuses), so an impossible timeout reaches the run instead of being re-asked" ;;
    newest-tag-off-by-one)
      printf '%s' "the default ref is the SECOND-newest release tag instead of the newest, so a fresh install silently pins an older release" ;;
    *) return 1 ;;
  esac
}

SELECTED=()
case "${1:-}" in
  --list) printf '%s\n' "${MUTANT_IDS[@]}"; exit 0 ;;
  --help|-h) awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 && !/^#/ { exit }' "${BASH_SOURCE[0]}"; exit 0 ;;
  "") SELECTED=("${MUTANT_IDS[@]}") ;;
  *) for _a in "$@"; do
       case "$_a" in -*) die "unknown argument: $_a (try --help)" ;; esac
       mutant_what "$_a" >/dev/null || die "unknown mutant id: $_a (try --list)"
       SELECTED+=("$_a")
     done ;;
esac

# --- dependencies: an absent tool is an honest SKIP, never a fabricated verdict ----------------------
for _t in git curl script python3 timeout; do
  command -v "$_t" >/dev/null 2>&1 || {
    printf 'SKIP reason=hardware_not_present (%s is not installed; the e2e suite cannot run here)\n' "$_t"
    exit 77
  }
done

TMPBASE="${TMPDIR:-/tmp}"
SCRATCH="$(mktemp -d "$TMPBASE/e2e-mut.XXXXXX")" || die "mktemp -d failed"
: "${SCRATCH:?scratch root empty}"
case "$SCRATCH" in "$TMPBASE"/e2e-mut.*) ;; *) die "scratch outside the temp base: $SCRATCH" ;; esac
# shellcheck disable=SC2329  # invoked indirectly: `trap cleanup EXIT` below
cleanup() {
  [ -n "${SCRATCH:-}" ] || return 0
  [ -d "$SCRATCH" ] || return 0
  if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
    SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SCRATCH" >/dev/null 2>&1
  else
    rm -rf -- "${SCRATCH:?}"
  fi
}
trap cleanup EXIT

# Everything the suite creates -- its own sandbox included -- stays inside this scratch.
mkdir -p "$SCRATCH/tmp"
export TMPDIR="$SCRATCH/tmp"

# --- 0. the fixture upstream, built by the suite's OWN helper ---------------------------------------
# Sourcing tests/install/lib.sh gives make_upstream (a real bare clone of this repository carrying the
# working-tree installer + updater and the labelled prompt fixtures, tagged $TAG), new_sandbox (the git
# isolation: GIT_CONFIG_GLOBAL inside the scratch, no system config) and tagsha.
T_NAME=seed
# shellcheck source=lib.sh
. "$HELPER" || die "cannot source $HELPER"
new_sandbox || die "new_sandbox failed"
SEED="$SCRATCH/seed"
mkdir -p "$SEED"
make_upstream "$SEED" >"$SCRATCH/make-upstream.log" 2>&1 || {
  tail -5 "$SCRATCH/make-upstream.log" >&2
  die "make_upstream could not build the fixture upstream from $ROOT"
}
BASE_WORK="$SEED/upwork"
BASE_SHA="$(git -C "$BASE_WORK" rev-parse HEAD 2>/dev/null)" || die "the seed worktree has no HEAD"
BASE_TAG_SHA="$(tagsha "$SEED" "$TAG" 2>/dev/null)" || die "the seed carries no $TAG"
[ "$BASE_SHA" = "$BASE_TAG_SHA" ] || die "seed fixture inconsistent: $TAG does not point at the seed HEAD"
printf 'seed: fixture upstream built from %s at %s (tag %s)\n' "$ROOT" "${BASE_SHA:0:12}" "$TAG"

# run_case <seed-dir> <log> -> the suite's exit code; the suite itself is never modified
run_case() {
  ( cd "$ROOT" && HELIX_TEST_UPSTREAM_SEED="$1" timeout -k 15 900 bash "$SUBJECT" ) >"$2" 2>&1
  return $?
}

# --- 1. GOLDEN-GOOD: the UNMUTATED seed must pass ---------------------------------------------------
run_case "$SEED" "$SCRATCH/control.log"
CTRL_RC=$?
TALLY="$(grep -E '^e2e: PASS [0-9]+ FAIL [0-9]+' "$SCRATCH/control.log" | tail -1)"
if [ "$CTRL_RC" -eq 77 ]; then
  printf 'GOLDEN-GOOD test_e2e.sh: SKIP -- the unmutated suite SKIPped, so no mutant verdict is attributable\n'
  printf 'SKIP reason=hardware_not_present\n'
  exit 77
fi
if [ "$CTRL_RC" -ne 0 ]; then
  printf 'GOLDEN-GOOD test_e2e.sh: FAIL (exit %s, %s)\n' "$CTRL_RC" "${TALLY:-no tally line}"
  grep -m3 '^  FAIL ' "$SCRATCH/control.log" | sed 's/^/    /'
  printf 'RESULT: pass=0 fail=1 total=0\n'
  printf '   The unmutated suite does not pass here, so a mutant failure could not be attributed to the mutation.\n'
  exit 1
fi
printf 'GOLDEN-GOOD test_e2e.sh: PASS (exit 0, %s)\n' "$(printf '%s' "${TALLY:-tally missing}" | sed 's/ FAIL / red=/')"   # the inner tally is quoted without a FAIL word (full-suite classifier, see the KILLED line)
PASS=1; FAILN=0

# --- the mutation primitives ------------------------------------------------------------------------
# sub_once <src> <old> <new> <dst>: write <src> with ONE occurrence of <old> replaced. Exit 3 when the
# anchor does not occur exactly once -- a mutation that changed nothing (or everything) proves nothing.
sub_once() {
  python3 -I - "$1" "$2" "$3" "$4" <<'PY'
import sys
src, old, new, dst = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
s = open(src, encoding="utf-8", newline="").read()
n = s.count(old)
if n != 1:
    sys.stderr.write("anchor occurs %d time(s), want exactly 1\n" % n)
    sys.exit(3)
open(dst, "w", encoding="utf-8", newline="").write(s.replace(old, new, 1))
PY
}

apply_mutation() { # <id> <installer-path> -> 0 applied, 3 BLIND
  local id="$1" f="$2" tmp
  tmp="$f.mutant"
  case "$id" in
    inheritance-import-path)
      sub_once "$f" '@submodules/constitution/%s' '@constitution/%s' "$tmp" || return 3 ;;
    report-status-not-success)
      sub_once "$f" 'hi_finish success 0' 'hi_finish completed 0' "$tmp" || return 3 ;;
    timeout-accepts-zero)
      sub_once "$f" 'hi_validate_timeout()  { hi_validate_uint "$1" && [ "$((10#$1))" -gt 0 ]' \
                    'hi_validate_timeout()  { hi_validate_uint "$1" && [ "$((10#$1))" -ge 0 ]' "$tmp" || return 3 ;;
    newest-tag-off-by-one)
      # the FIRST of the installer's two `sort -V | tail -n 1` pipelines: hi_newest_tag, the default ref
      # selected for a fresh install. Anchored on the whole two-line pipeline so the anchor is unique.
      sub_once "$f" '    | grep -E "$HI_RELEASE_TAG_RE" | sort -u | sort -V | tail -n 1' \
                    '    | grep -E "$HI_RELEASE_TAG_RE" | sort -u | sort -V | tail -n 2 | head -n 1' "$tmp" || return 3 ;;
    *) return 3 ;;
  esac
  [ -s "$tmp" ] || return 3
  chmod --reference="$f" "$tmp" 2>/dev/null || chmod 755 "$tmp"   # the shipped installer is 100755; keep it
  mv -- "$tmp" "$f" || return 3
  return 0
}

# build_mutant_seed <id> <seed-out-dir> -> 0 built, 3 BLIND
build_mutant_seed() {
  local id="$1" out="$2" pre
  git -C "$BASE_WORK" reset -q --hard "$BASE_SHA" || return 2
  pre="$SCRATCH/pre-$id"; cp "$BASE_WORK/scripts/install_constitution.sh" "$pre" || return 2
  apply_mutation "$id" "$BASE_WORK/scripts/install_constitution.sh" || return 3
  cmp -s "$pre" "$BASE_WORK/scripts/install_constitution.sh" && return 3   # byte-identical = BLIND
  git -C "$BASE_WORK" commit -q -am "test fixture: mutation $id" || return 2
  git -C "$BASE_WORK" tag -f -a "$TAG" -m "mutation $id" >/dev/null || return 2
  mkdir -p "$out"
  git clone -q --bare "$BASE_WORK" "$out/upstream.git" || return 2
  git -C "$out/upstream.git" config uploadpack.allowFilter true || return 2
  return 0
}

# --- 2. the mutants ---------------------------------------------------------------------------------
for id in "${SELECTED[@]}"; do
  MSEED="$SCRATCH/mseed-$id"
  build_mutant_seed "$id" "$MSEED"
  brc=$?
  if [ "$brc" -ne 0 ]; then
    if [ "$brc" -eq 3 ]; then
      printf 'M%s: BLIND -- the anchor for this mutation no longer occurs exactly once (or the mutated file is byte-identical); a mutation that changed nothing proves nothing\n' "$id"
    else
      printf 'M%s: CONFIG-ERROR -- could not build the mutated fixture upstream\n' "$id"
    fi
    FAILN=$((FAILN + 1))
    continue
  fi
  log="$SCRATCH/m-$id.log"
  run_case "$MSEED" "$log"
  rc=$?
  if [ "$rc" -eq 77 ]; then
    printf 'M%s: SKIP -- the mutated suite SKIPped (%s); no verdict claimed\n' "$id" "$(grep -m1 '^SKIP reason=' "$log" || echo 'reason unknown')"
    printf 'RESULT: pass=%s fail=%s total=%s\n' "$PASS" "$FAILN" "$((PASS + FAILN))"
    printf 'SKIP reason=hardware_not_present\n'
    exit 77
  fi
  first_fail="$(grep -m1 '^  FAIL ' "$log" || true)"
  if [ "$rc" -ne 0 ] && [ -n "$first_fail" ]; then
    # The killing assertion line is quoted WITHOUT its FAIL token: the full-suite classifier reads a FAIL word at the
    # head of a quoted line as a failing summary, so a driver that PASSED (every mutant killed) was classified FAIL.
    printf 'M%s: KILLED (exit %s) -- %s\n     proved: %s\n' "$id" "$rc" "${first_fail/  FAIL /  rejected by assertion: }" "$(mutant_what "$id")"
    PASS=$((PASS + 1))
  else
    printf 'M%s: SURVIVED (exit %s, failing assertions: %s) -- %s\n' "$id" "$rc" "${first_fail:-none}" "$(mutant_what "$id")"
    tail -15 "$log" | sed 's/^/    /'
    FAILN=$((FAILN + 1))
  fi
done

printf 'RESULT: pass=%s fail=%s total=%s\n' "$PASS" "$FAILN" "$((PASS + FAILN))"
if [ "$FAILN" -ne 0 ]; then
  printf '   A survivor means the e2e suite does not actually assert the behaviour its mutation changed.\n'
  exit 1
fi
printf '   Every mutation of scripts/install_constitution.sh was caught by tests/install/test_e2e.sh.\n'
exit 0
