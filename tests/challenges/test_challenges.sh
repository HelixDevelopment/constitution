#!/usr/bin/env bash
# tests/challenges/test_challenges.sh — the §11.4.27 `Challenges` test-type entry point.
#
# Purpose
#   Give the `Challenges` test type a REAL, runnable entry point in the default full suite instead of
#   an untracked gap. §11.4.27(B) names the vasic-digital/Challenges submodule a REQUIRED dependency
#   and requires it fully incorporated; before this file the type had ZERO rows in
#   config/full_suite_manifest.tsv — the only `challeng` match in the test tree was the gate
#   cm_unchallenged_capability_blocks_release_mutation_test.sh, whose `challeng` substring matches
#   "un-challeng-ed", a carrier and not a test. The submodule is declared (helix-deps.yaml) and
#   checked out at submodules/challenges; this file drives it for real against THIS repository.
#
#   WHAT IT DRIVES (real commands against the real submodule, never a stub — §11.4.289):
#     * `go build ./...` in the pinned checkout — the framework really compiles in this hub.
#     * tests/challenges/harness/ — a committed Go module whose go.mod pins the framework by a relative
#       `replace` to submodules/challenges (go.sum carries the same module hashes, so `GOPROXY=off` builds
#       offline and writes nothing back). Its main.go loads
#       tests/challenges/banks/constitution-hub.bank.json with the real pkg/bank loader, validates it
#       with the real pkg/bank validator, reads each challenge's target value FROM THIS REPOSITORY at
#       run time, and evaluates every declared assertion through the real pkg/assertion engine. The
#       Challenges framework therefore genuinely exercises this repo as its SUBJECT.
#     * A value digest cross-check: the harness prints len + sha256 for every string target, and this
#       script recomputes both with `wc -c` / `sha256sum`. A harness that invented its values would be
#       caught (§11.4.245 — the oracle is independent of the code under test).
#     * Two §1.1 paired mutations, both observed against the REAL framework: (a) mutate a declared
#       assertion's expected value to a needle absent from the repo — the real engine MUST fail that
#       assertion and only that one; (b) duplicate a challenge ID — the real validator MUST report the
#       duplicate. A mutation that still passed would prove the oracle a rubber stamp.
#
# Usage
#   bash tests/challenges/test_challenges.sh           # 0 all PASS/SKIP, 1 FAIL, 77 SKIP (submodule absent)
#   bash tests/challenges/test_challenges.sh --help    # this block
#   Environment: CHALLENGES_TEST_ROOT (repo-root override; default = this file's repository),
#                CHALLENGES_TEST_NO_BUILD=1 (skip only the full `go build ./...` leg; the harness build,
#                which compiles the packages this test actually uses, always runs).
#
# Inputs
#   submodules/challenges (the pinned checkout) and the parent's recorded gitlink.
#   tests/challenges/banks/constitution-hub.bank.json, tests/challenges/harness/ (main.go + go.mod +
#   go.sum).
#   go (required for every framework leg), python3 (mutation fixtures), git, timeout, coreutils.
#
# Outputs
#   stdout: one `PASS <id> ...` / `SKIP <id> <reason> ...` / `FAIL <id> ...` line per assertion, then a
#           `challenges: PASS=n FAIL=n SKIP=n determinism=<IDENTICAL|DIVERGED>` summary line.
#   Exit: 0 when no assertion FAILed, 1 when one did, 77 when the submodule is absent (a declared
#   dependency missing — §11.4.3 SKIP, never counted as a PASS).
#
# Side-effects
#   Creates and removes one scratch directory under $TMPDIR (the built harness binary and the mutated
#   bank copies live there). The pinned submodule checkout and the committed harness module are NEVER
#   written (§11.4.287); removal goes through scripts/lib/safe_rm.sh when present.
#
# Dependencies
#   bash, git, go, python3, timeout, coreutils (mktemp, wc, sha256sum, grep, awk, sort).
#
# Cross-references
#   §11.4.27(B) (Challenges incorporation) · §11.4.31 (dependency manifest) · §11.4.3 / §11.4.69
#   (closed SKIP reasons) · §11.4.50 (determinism) · §11.4.201(7)(b) (control needle) ·
#   §11.4.245 (independent oracle) · §11.4.289 (no stubs as evidence) · §1.1 (paired mutation) ·
#   docs/notes/test-type-coverage.md
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="${CHALLENGES_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUB="$ROOT/submodules/challenges"
BANK="$ROOT/tests/challenges/banks/constitution-hub.bank.json"
HARNESS_SRC="$ROOT/tests/challenges/harness/main.go"

# The challenges this repo declares. Kept here so a silently emptied or renamed bank is a FAIL rather
# than a smaller number that still looks healthy.
EXPECTED_IDS="constitution-hub-constitution-substantial
constitution-hub-framework-packages-present
constitution-hub-governance-triad
constitution-hub-mandate-11-4-27-present
constitution-hub-readme-doc-link-section"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

# A declared dependency that is genuinely absent is a SKIP (§11.4.3/§11.4.69), never a FAIL, never a PASS.
if [ ! -d "$SUB" ]; then
  echo "SKIP challenges.submodule submodules/challenges is not checked out — git submodule update --init submodules/challenges (reason topology_unsupported: the required component is absent, §11.4.3/§11.4.69)"
  echo "challenges: PASS=0 FAIL=0 SKIP=1 determinism=n/a"
  exit 77
fi

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-challenges.XXXXXX")" || die "mktemp failed"
case "$SB" in "$TMPBASE"/test-challenges.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 1 ;; esac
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

PASS_N=0; FAIL_N=0; SKIP_N=0
pass() { echo "PASS $*"; PASS_N=$((PASS_N + 1)); }
fail() { echo "FAIL $*"; FAIL_N=$((FAIL_N + 1)); }
skip() { echo "SKIP $*"; SKIP_N=$((SKIP_N + 1)); }

# ---- assertion 1: the submodule is a real git checkout at the pinned commit ---------------------
# The pin comes from the PARENT's recorded gitlink and is compared with the child's HEAD, so a drifted
# checkout (a silent re-pin) is a FAIL, not a quietly different framework under test.
GITLINK="$(cd "$ROOT" && git ls-tree HEAD submodules/challenges 2>/dev/null | awk '{print $3}')"
HEAD_SHA="$(cd "$SUB" && git rev-parse HEAD 2>/dev/null)"
if [ -z "$HEAD_SHA" ]; then
  fail "challenges.checkout submodules/challenges is not a readable git checkout (no HEAD)"
elif [ -z "$GITLINK" ]; then
  skip "challenges.pin the parent records no gitlink for submodules/challenges yet (never staged); HEAD=$HEAD_SHA — nothing to compare against (reason artifact_not_yet_built)"
elif [ "$HEAD_SHA" = "$GITLINK" ]; then
  pass "challenges.pin the checkout is at the recorded gitlink ${HEAD_SHA:0:12}"
else
  fail "challenges.pin checkout HEAD ${HEAD_SHA:0:12} != recorded gitlink ${GITLINK:0:12} (drifted submodule — the thing under test is not the pinned one)"
fi

# ---- assertion 2: the framework's real package surface and this test's own inputs exist ----------
missing=""
for p in pkg/bank pkg/assertion pkg/runner pkg/challenge; do
  [ -d "$SUB/$p" ] || missing="$missing $p"
done
[ -f "$SUB/go.mod" ] || missing="$missing go.mod"
if [ -n "$missing" ]; then
  fail "challenges.layout the pinned checkout is missing its documented framework layout:$missing"
else
  pass "challenges.layout the pinned checkout carries pkg/{bank,assertion,runner,challenge} and go.mod"
fi
[ -f "$BANK" ] || fail "challenges.bank expected the challenge bank at $BANK"
[ -f "$HARNESS_SRC" ] || fail "challenges.harness_src expected the harness source at $HARNESS_SRC"

# Everything below needs the toolchain; a genuinely absent tool is an honest SKIP per leg (§11.4.3).
HAVE_GO=1; command -v go >/dev/null 2>&1 || HAVE_GO=0
HAVE_PY=1; command -v python3 >/dev/null 2>&1 || HAVE_PY=0

# A build that cannot reach its module dependencies is an ENVIRONMENT gap, not a defect: on a host with
# a cold module cache and no network the offline build fails for a reason that says nothing about the
# code. Reporting that as FAIL would be the §11.4.201(1) false-positive refusal this test must not
# commit. So a build failure is classified by its own output: a dependency-resolution/toolchain cause is
# retried with the ambient Go configuration and, if still blocked, recorded as an honest SKIP; anything
# else (a genuine compile error) stays a FAIL.
build_blocked_by_env() {
  grep -qE 'module lookup disabled|missing go\.sum entry|no required module provides|cannot find module providing|dial tcp|i/o timeout|proxy\.golang\.org|GOTOOLCHAIN|go: cannot download|requires go >=|connection refused|network is unreachable' "$1" 2>/dev/null
}

# ---- assertion 3: the framework compiles in this hub --------------------------------------------
if [ "$HAVE_GO" = 0 ]; then
  skip "challenges.module_build 'go' is not installed (reason topology_unsupported)"
elif [ "${CHALLENGES_TEST_NO_BUILD:-0}" = 1 ]; then
  skip "challenges.module_build skipped by CHALLENGES_TEST_NO_BUILD=1"
else
  ( cd "$SUB" && timeout -k 15 900 env GOPROXY=off go build ./... ) >"$SB/gobuild.log" 2>&1
  BRC=$?
  if [ "$BRC" != 0 ] && build_blocked_by_env "$SB/gobuild.log"; then
    # second attempt with the host's own Go configuration (a warm cache or a reachable proxy)
    ( cd "$SUB" && timeout -k 15 900 go build ./... ) >"$SB/gobuild2.log" 2>&1 && BRC=0 || BRC=$?
    if [ "$BRC" != 0 ]; then
      cat "$SB/gobuild.log" "$SB/gobuild2.log" >"$SB/gobuild.merged.log" 2>/dev/null
      if build_blocked_by_env "$SB/gobuild.merged.log"; then
        skip "challenges.module_build the framework's module dependencies are not resolvable on this host (cold module cache and no reachable proxy) (reason topology_unsupported)"
      else
        fail "challenges.module_build 'go build ./...' exited $BRC (want 0); output:"
        tail -8 "$SB/gobuild2.log" | sed 's/^/    /'
      fi
    fi
  fi
  if [ "$BRC" = 0 ]; then
    pass "challenges.module_build 'go build ./...' on the real pinned Challenges tree exited 0"
  fi
fi

# ---- assertion 4: build the harness against the pinned framework through a throwaway module ------
# tests/challenges/harness is a real committed Go module: its go.mod pins the framework by a relative
# `replace` to the checkout asserted above and its go.sum carries the same module hashes, so the build
# is offline, reproducible and writes nothing back into the module directory.
HARNESS_DIR="$ROOT/tests/challenges/harness"
HARNESS="$SB/harness/harness"
if [ "$HAVE_GO" = 0 ]; then
  skip "challenges.harness_build 'go' is not installed (reason topology_unsupported)"
elif [ ! -f "$BANK" ] || [ ! -f "$HARNESS_SRC" ]; then
  skip "challenges.harness_build the bank or the harness source is absent (reason artifact_not_yet_built)"
elif [ ! -f "$HARNESS_DIR/go.mod" ] || [ ! -f "$HARNESS_DIR/go.sum" ]; then
  fail "challenges.harness_build $HARNESS_DIR must carry its own go.mod and go.sum so the framework dependency is pinned, not resolved at run time"
else
  mkdir -p "$SB/harness"
  ( cd "$HARNESS_DIR" && timeout -k 15 600 env GOPROXY=off go build -o "$HARNESS" . ) >"$SB/harness-build.log" 2>&1
  HRC=$?
  if [ "$HRC" != 0 ] && build_blocked_by_env "$SB/harness-build.log"; then
    # second attempt with the host's own Go configuration (a warm cache or a reachable proxy)
    ( cd "$HARNESS_DIR" && timeout -k 15 600 go build -o "$HARNESS" . ) >"$SB/harness-build2.log" 2>&1 && HRC=0 || HRC=$?
    if [ "$HRC" != 0 ]; then
      cat "$SB/harness-build.log" "$SB/harness-build2.log" >"$SB/harness-build.merged.log" 2>/dev/null
      if build_blocked_by_env "$SB/harness-build.merged.log"; then
        skip "challenges.harness_build the framework's module dependencies are not resolvable on this host (cold module cache and no reachable proxy) (reason topology_unsupported)"
        HRC=skip
      fi
    fi
  fi
  if [ "$HRC" = 0 ] && [ -x "$HARNESS" ] && [ -f "$HARNESS_DIR/go.mod" ]; then
    case "$(cat "$HARNESS_DIR/go.mod")" in
      *"replace digital.vasic.challenges => ../../../submodules/challenges"*)
        pass "challenges.harness_build the harness compiled offline (GOPROXY=off) against the framework pinned by tests/challenges/harness/go.mod" ;;
      *)
        fail "challenges.harness_build tests/challenges/harness/go.mod does not pin digital.vasic.challenges to ../../../submodules/challenges — the harness is not built against the pinned checkout" ;;
    esac
  elif [ "$HRC" != skip ]; then
    fail "challenges.harness_build the harness failed to build (exit $HRC); output:"
    tail -8 "$SB/harness-build.log" | sed 's/^/    /'
  fi
fi

# ---- assertion 5 + 6: the real loader/validator/engine run against THIS repository --------------
run_harness() { # run_harness <bank> [extra args...] -> stdout to <outfile>, echoes the exit code
  local bank="$1" out="$2"; shift 2
  timeout -k 10 300 "$HARNESS" --root "$ROOT" --bank "$bank" "$@" >"$out" 2>&1
  echo $?
}

sig_of() { grep -E '^(BANK|ASSERT|SUMMARY) ' "$1" 2>/dev/null | LC_ALL=C sort; }

if [ "$HAVE_GO" = 0 ] || [ ! -x "${HARNESS:-/nonexistent}" ]; then
  skip "challenges.bank_loaded the harness is not built ('go' absent or build skipped) (reason topology_unsupported)"
  skip "challenges.assertions_pass the harness is not built (reason topology_unsupported)"
  skip "challenges.determinism the harness is not built (reason topology_unsupported)"
elif [ ! -f "$BANK" ]; then
  skip "challenges.bank_loaded the bank file is absent (reason artifact_not_yet_built)"
else
  RC1="$(run_harness "$BANK" "$SB/run1.log")"
  RC2="$(run_harness "$BANK" "$SB/run2.log")"
  sig1="$(sig_of "$SB/run1.log")"; sig2="$(sig_of "$SB/run2.log")"

  # The real validator must accept the bank, and the real loader must register exactly the declared
  # challenges — no more, no fewer.
  v_errors="$(sed -n 's/^BANK validate_errors=\([0-9]*\)$/\1/p' "$SB/run1.log" | head -1)"
  loaded="$(sed -n 's/^BANK loaded_count=\([0-9]*\).*$/\1/p' "$SB/run1.log" | head -1)"
  ids_measured="$(sed -n 's/^BANK id=//p' "$SB/run1.log" | LC_ALL=C sort)"
  want_n="$(printf '%s\n' "$EXPECTED_IDS" | grep -c .)"
  if [ "${v_errors:-x}" = 0 ] && [ "${loaded:-x}" = "$want_n" ] && [ "$ids_measured" = "$(printf '%s\n' "$EXPECTED_IDS" | LC_ALL=C sort)" ]; then
    pass "challenges.bank_loaded the real validator accepted the bank (0 errors) and the real loader registered all $want_n declared challenges"
  else
    fail "challenges.bank_loaded expected 0 validation errors and $want_n loaded ids; measured validate_errors=${v_errors:-none} loaded_count=${loaded:-none} ids=[$(printf '%s' "$ids_measured" | tr '\n' ' ')]"
  fi

  # Every declared assertion must pass against the repository, and the run must exit 0.
  passed="$(sed -n 's/^SUMMARY .* passed=\([0-9]*\) failed=.*$/\1/p' "$SB/run1.log" | head -1)"
  failed="$(sed -n 's/^SUMMARY .* failed=\([0-9]*\)$/\1/p' "$SB/run1.log" | head -1)"
  if [ "$RC1" = 0 ] && [ "${failed:-x}" = 0 ] && [ "${passed:-x}" = "$want_n" ]; then
    pass "challenges.assertions_pass all $want_n declared assertions passed through the real assertion engine (exit 0)"
  else
    fail "challenges.assertions_pass expected exit 0 with passed=$want_n failed=0; measured rc=$RC1 passed=${passed:-none} failed=${failed:-none}"
    grep -E '^ASSERT fail ' "$SB/run1.log" | sed 's/^/    /'
  fi

  # CONTROL NEEDLE (§11.4.201(7)(b)) + INDEPENDENT ORACLE (§11.4.245): the harness prints len+sha256 of
  # each string target, and this script recomputes the same two numbers with its own instrument. Agreeing
  # digests prove the harness measured the real repository file rather than inventing a value; a blind or
  # inventing harness would disagree or print nothing.
  needle_ok=1
  for target_file in "constitution_md:Constitution.md" "readme_md:README.md"; do
    target="${target_file%%:*}"; file="${target_file#*:}"
    want_len="$(wc -c < "$ROOT/$file" 2>/dev/null | tr -d ' ')"
    want_sha="$(sha256sum "$ROOT/$file" 2>/dev/null | cut -d' ' -f1)"
    got_len="$(sed -n "s/^VALUE $target len=\([0-9]*\) sha256=.*$/\1/p" "$SB/run1.log" | head -1)"
    got_sha="$(sed -n "s/^VALUE $target len=[0-9]* sha256=\([0-9a-f]*\)$/\1/p" "$SB/run1.log" | head -1)"
    if [ -z "$want_len" ] || [ "$got_len" != "$want_len" ] || [ "$got_sha" != "$want_sha" ]; then
      needle_ok=0
      echo "    $target: harness len=${got_len:-none} sha=${got_sha:-none} vs independent len=${want_len:-none} sha=${want_sha:-none}"
    fi
  done
  if [ "$needle_ok" = 1 ]; then
    pass "challenges.control_needle len+sha256 of Constitution.md and README.md match an independent wc -c / sha256sum measurement"
  else
    fail "challenges.control_needle the harness's measured digests disagree with an independent measurement — the instrument is not measuring the repository"
  fi

  # Determinism (§11.4.50): the same bank, the same pinned framework, the same tree, twice. Zero
  # assertion rows means the instrument could not see, which is never a determinism PASS (§11.4.201(7)(b)).
  rows1="$(printf '%s\n' "$sig1" | grep -c '^ASSERT ' || true)"
  if [ -n "$sig1" ] && [ "$sig1" = "$sig2" ] && [ "${rows1:-0}" = "$want_n" ] && [ "$RC1" = "$RC2" ]; then
    pass "challenges.determinism two runs produced identical bank/assertion signatures and exit codes ($rows1 assertion row(s), rc=$RC1)"
  elif [ "${rows1:-0}" = 0 ]; then
    fail "challenges.determinism the runs produced ZERO assertion rows — a blind instrument is not evidence"
  else
    fail "challenges.determinism the two runs DIVERGED (rc1=$RC1 rc2=$RC2; a non-deterministic measurement is not evidence)"
    diff <(printf '%s\n' "$sig1") <(printf '%s\n' "$sig2") | sed -n '1,10p' | sed 's/^/    /'
  fi
fi

# ---- assertions 7 + 8: §1.1 paired mutations against the REAL framework -------------------------
# (a) Mutate ONE declared assertion's expected value to a needle that provably does not occur in
# README.md. The real engine MUST fail that assertion and only that one; if the run still exits 0 the
# oracle is a rubber stamp.
# (b) Duplicate a challenge ID. The real validator MUST report the duplicate; a bank the validator
# waves through would let a broken bank masquerade as a healthy one.
if [ "$HAVE_GO" = 0 ] || [ ! -x "${HARNESS:-/nonexistent}" ] || [ ! -f "$BANK" ]; then
  skip "challenges.mutation_assertion the harness or bank is unavailable (reason topology_unsupported)"
  skip "challenges.mutation_validator the harness or bank is unavailable (reason topology_unsupported)"
elif [ "$HAVE_PY" = 0 ]; then
  skip "challenges.mutation_assertion 'python3' is not installed to build the mutated bank fixture (reason topology_unsupported)"
  skip "challenges.mutation_validator 'python3' is not installed to build the mutated bank fixture (reason topology_unsupported)"
else
  NEEDLE="ZZZ-CHALLENGES-MUTATION-NEEDLE-ABSENT-ZZZ"
  python3 - "$BANK" "$SB/mut-assertion.bank.json" "$SB/mut-duplicate.bank.json" "$NEEDLE" <<'PY'
import json, sys
src, out_assert, out_dup, needle = sys.argv[1:5]
bank = json.load(open(src))
# (a) point the README `contains` assertion at a value that must be absent
mutated = json.loads(json.dumps(bank))
hit = 0
for ch in mutated.get("challenges", []):
    for a in ch.get("assertions", []):
        if a.get("target") == "readme_md" and a.get("type") == "contains":
            a["value"] = needle
            hit += 1
if hit != 1:
    sys.exit("expected exactly one readme containment assertion, found %d" % hit)
json.dump(mutated, open(out_assert, "w"))
# (b) duplicate a challenge id
dup = json.loads(json.dumps(bank))
dup["challenges"][1]["id"] = dup["challenges"][0]["id"]
json.dump(dup, open(out_dup, "w"))
PY
  if [ $? -ne 0 ]; then
    fail "challenges.mutation_assertion could not build the mutated bank fixture"
    fail "challenges.mutation_validator could not build the mutated bank fixture"
  else
    # NEGATIVE CONTROL: the needle really is absent from README.md, so a FAIL below is attributable to
    # the mutation rather than to a needle that was accidentally already present.
    if grep -qF "$NEEDLE" "$ROOT/README.md"; then
      fail "challenges.mutation_assertion the fabricated mutation needle already occurs in README.md — the fixture cannot discriminate"
    fi

    MRC="$(run_harness "$SB/mut-assertion.bank.json" "$SB/mut1.log")"
    m_failed="$(sed -n 's/^SUMMARY .* failed=\([0-9]*\)$/\1/p' "$SB/mut1.log" | head -1)"
    m_passed="$(sed -n 's/^SUMMARY .* passed=\([0-9]*\) failed=.*$/\1/p' "$SB/mut1.log" | head -1)"
    m_fail_types="$(grep -c '^ASSERT fail ' "$SB/mut1.log")"
    if [ "$MRC" = 1 ] && [ "${m_failed:-x}" = 1 ] && [ "${m_fail_types:-x}" = 1 ] && [ "${m_passed:-x}" = "$((want_n - 1))" ]; then
      pass "challenges.mutation_assertion a mutated assertion value made exactly one assertion FAIL and exit 1 — the engine genuinely evaluates (§1.1)"
    else
      fail "challenges.mutation_assertion a mutated assertion value did not produce exactly one failure (exit $MRC, failed=${m_failed:-none}, fail_rows=${m_fail_types:-none}); the oracle is a rubber stamp"
      grep -E '^ASSERT ' "$SB/mut1.log" | sed 's/^/    /'
    fi

    timeout -k 10 120 "$HARNESS" --validate-only "$SB/mut-duplicate.bank.json" >"$SB/mut2.log" 2>&1
    VRC=$?
    v_dup="$(sed -n 's/^BANK validate_errors=\([0-9]*\)$/\1/p' "$SB/mut2.log" | head -1)"
    if [ "$VRC" = 1 ] && [ "${v_dup:-0}" -ge 1 ] && grep -q 'duplicate ID' "$SB/mut2.log"; then
      pass "challenges.mutation_validator a duplicated challenge ID was reported by the real validator ('duplicate ID', exit 1)"
    else
      fail "challenges.mutation_validator a duplicated challenge ID was not reported (exit $VRC, validate_errors=${v_dup:-none}); output:"
      tail -4 "$SB/mut2.log" | sed 's/^/    /'
    fi
  fi
fi

echo "challenges: PASS=$PASS_N FAIL=$FAIL_N SKIP=$SKIP_N determinism=$([ "${sig1:-x}" = "${sig2:-y}" ] && echo IDENTICAL || echo DIVERGED)"
[ "$FAIL_N" -eq 0 ]
