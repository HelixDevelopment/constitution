#!/usr/bin/env bash
# tests/helixqa/test_helixqa.sh — the hermetic §11.4.27(B) `HelixQA` test-type entry point.
#
# Purpose
#   Give the `HelixQA` test type a REAL, runnable entry point in the default full suite instead of an
#   untracked gap. §11.4.27(B) requires the HelixQA submodule to be fully incorporated and driven in
#   autonomous QA sessions; before this file the type had ZERO rows in config/full_suite_manifest.tsv
#   and the submodule was neither declared nor checked out, so the matrix honestly recorded it SKIPPED.
#   The submodule is now declared (helix-deps.yaml, layout grouped) and checked out at
#   submodules/helixqa; this file drives the parts of it that genuinely RUN in this hub.
#
#   WHAT IT DRIVES (all real commands run against the real submodule, never a stub — §11.4.289):
#     * scripts/anti-bluff/tests/run-fixtures.sh          — HelixQA's own scanner self-test: 7 fixtures,
#       6 of which MUST produce a BLUFF-* hit and 1 that must stay clean. Pure shell + grep, no Go
#       build, so it runs in a bare checkout.
#     * scripts/host-power-management/check-no-suspend-calls.sh — HelixQA's CONST-033 static guard
#       (host-safety: no suspend/hibernate/poweroff call sites). Runs in a bare checkout.
#     * `go build ./...` — the Go QA framework itself. NOT buildable in this hub: HelixQA's go.mod
#       composes EIGHT own-org modules through `replace ../<name>` directives (Challenges, containers,
#       doc_processor, llm_orchestrator, llm_provider, llms_verifier/llm-verifier, security,
#       vision_engine) and none of those sibling checkouts is declared here. Per §11.4.3 that leg is an
#       honest SKIP `topology_unsupported` (the required component topology is absent), NEVER a PASS and
#       NEVER a FAIL — a FAIL would send someone to fix healthy code (§11.4.1). The leg is
#       SELF-UPGRADING: the moment every sibling is present it runs `go build ./...` and PASS/FAILs on
#       the real exit code, so the gap cannot hide behind the SKIP.
#
# Usage
#   bash tests/helixqa/test_helixqa.sh          # 0 all assertions PASS/SKIP, 1 FAIL, 77 SKIP (submodule absent)
#   bash tests/helixqa/test_helixqa.sh --help    # this block
#   Environment: HELIXQA_TEST_ROOT (repo-root override; default = this file's repository).
#
# Inputs
#   submodules/helixqa (the pinned HelixQA checkout) and the parent's recorded gitlink.
#   go (optional; only the self-upgrading build leg needs it), timeout, git.
#
# Outputs
#   stdout: one `PASS <id> ...` / `SKIP <id> <reason> ...` / `FAIL <id> ...` line per assertion, then a
#           `helixqa: PASS=n FAIL=n SKIP=n determinism=<IDENTICAL|DIVERGED>` summary line.
#   Exit: 0 when no assertion FAILed, 1 when one did, 77 when the submodule is absent (declared
#   dependency missing — §11.4.3 SKIP, never counted as PASS).
#
# Side-effects
#   Creates and removes a scratch directory under $TMPDIR. The paired-mutation assertion copies two
#   script trees into that scratch directory and neuters a copy of the scanner there; the pinned
#   submodule checkout is NEVER written (§11.4.287).
#
# Dependencies
#   bash, git, timeout, coreutils. `go` only for the self-upgrading build leg.
#
# Cross-references
#   §11.4.27(B) (HelixQA incorporation) · §11.4.31 (dependency manifest) · §11.4.3 (SKIP reasons) ·
#   §11.4.69 (closed reason set) · §11.4.201(7)(b) (control needle) · §11.4.50 (determinism) ·
#   §1.1 (paired mutation) · §11.4.289 (no stubs as evidence) ·
#   docs/mission/v74/P4_helixqa_gap.md · docs/notes/test-type-coverage.md
set -uo pipefail

ROOT="${HELIXQA_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUB="$ROOT/submodules/helixqa"
SELFTEST="$SUB/scripts/anti-bluff/tests/run-fixtures.sh"
HOSTGUARD="$SUB/scripts/host-power-management/check-no-suspend-calls.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,48p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

# A declared dependency that is genuinely absent is a SKIP (§11.4.3/§11.4.69), never a FAIL, never a PASS.
if [ ! -d "$SUB" ]; then
  echo "SKIP helixqa.submodule submodules/helixqa is not checked out — git submodule update --init submodules/helixqa (reason topology_unsupported: the required component is absent, §11.4.3/§11.4.69)"
  echo "helixqa: PASS=0 FAIL=0 SKIP=1 determinism=n/a"
  exit 77
fi

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-helixqa.XXXXXX")" || die "mktemp failed"
case "$SB" in "$TMPBASE"/test-helixqa.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 1 ;; esac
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
# The pin is read from the PARENT's recorded gitlink and compared with the child's HEAD, so a drifted
# checkout (a silent re-pin) is a FAIL, not a quietly different thing under test.
GITLINK="$(cd "$ROOT" && git ls-tree HEAD submodules/helixqa 2>/dev/null | awk '{print $3}')"
HEAD_SHA="$(cd "$SUB" && git rev-parse HEAD 2>/dev/null)"
if [ -z "$HEAD_SHA" ]; then
  fail "helixqa.checkout submodules/helixqa is not a readable git checkout (no HEAD)"
elif [ -z "$GITLINK" ]; then
  skip "helixqa.pin the parent records no gitlink for submodules/helixqa yet (never staged); HEAD=$HEAD_SHA — nothing to compare against (reason artifact_not_yet_built)"
elif [ "$HEAD_SHA" = "$GITLINK" ]; then
  pass "helixqa.pin the checkout is at the recorded gitlink ${HEAD_SHA:0:12}"
else
  fail "helixqa.pin checkout HEAD ${HEAD_SHA:0:12} != recorded gitlink ${GITLINK:0:12} (drifted submodule — the thing under test is not the pinned one)"
fi

[ -f "$SELFTEST" ] || fail "helixqa.scanner_selftest expected $SELFTEST to exist in the pinned checkout"
[ -f "$HOSTGUARD" ] || fail "helixqa.host_power_guard expected $HOSTGUARD to exist in the pinned checkout"

# ---- assertion 2 + 3: HelixQA's OWN test — the anti-bluff scanner self-test ----------------------
# Real exit code, real output. `sig` below is the deterministic part of it (fixture name + verdict).
sig_of() { grep -E '^(OK|FAIL) ' "$1" 2>/dev/null | awk '{print $1 "\t" $2}' | LC_ALL=C sort; }

run_selftest() { # run_selftest <outfile> -> echoes the exit code
  timeout -k 10 180 bash "$SELFTEST" >"$1" 2>&1
  echo $?
}

if [ -f "$SELFTEST" ]; then
  RC1="$(run_selftest "$SB/selftest1.log")"
  RC2="$(run_selftest "$SB/selftest2.log")"
  sig1="$(sig_of "$SB/selftest1.log")"; sig2="$(sig_of "$SB/selftest2.log")"
  rows1="$(printf '%s\n' "$sig1" | grep -c . || true)"

  if [ "$RC1" = 0 ] && [ "$RC2" = 0 ]; then
    pass "helixqa.scanner_selftest the real anti-bluff scanner self-test exited 0 on both runs"
  else
    fail "helixqa.scanner_selftest the scanner self-test exited rc1=$RC1 rc2=$RC2 (want 0/0); last lines:"
    tail -6 "$SB/selftest1.log" | sed 's/^/    /'
  fi

  # CONTROL NEEDLE (§11.4.201(7)(b)): zero verdict rows means the instrument could not see, which is
  # never a PASS. The needle is a string the passing run is known to print.
  if printf '%s\n' "$rows1" | grep -qx '7' && grep -q 'Scanner self-test PASSED' "$SB/selftest1.log"; then
    pass "helixqa.control_needle the self-test really reported all 7 fixture verdicts and 'Scanner self-test PASSED'"
  else
    fail "helixqa.control_needle expected 7 fixture verdicts + the PASSED needle, got ${rows1:-0} row(s): $(printf '%s' "$sig1" | tr '\n' ' ') — a blind instrument is not evidence"
  fi

  # Determinism (§11.4.50): the same assertion on the same pinned artifact twice.
  if [ -n "$sig1" ] && [ "$sig1" = "$sig2" ]; then
    pass "helixqa.determinism two runs produced identical fixture verdict signatures ($rows1 fixture(s))"
  else
    fail "helixqa.determinism the two runs DIVERGED (a non-deterministic measurement is not evidence)"
    diff <(printf '%s\n' "$sig1") <(printf '%s\n' "$sig2") | sed -n '1,10p' | sed 's/^/    /'
  fi

  # ---- assertion 4: PAIRED MUTATION (§1.1) — the self-test is load-bearing, not a rubber stamp ----
  # Copy the scanner library + its fixtures into scratch and neuter the Go matcher so it reports
  # nothing. If the self-test is honest, the 6 fixtures that MUST produce a hit now fail. The pinned
  # checkout is never written: only the scratch copy is mutated.
  mkdir -p "$SB/mut/tests" "$SB/mut/lib"
  cp -a "$SUB/scripts/anti-bluff/tests/." "$SB/mut/tests/" 2>/dev/null
  cp -a "$SUB/scripts/anti-bluff/lib/." "$SB/mut/lib/" 2>/dev/null
  printf 'scan_go() { :; }\n' > "$SB/mut/lib/go.sh"
  MRC="$(timeout -k 10 180 bash "$SB/mut/tests/run-fixtures.sh" >"$SB/mut.log" 2>&1; echo $?)"
  if [ "$MRC" = 0 ]; then
    fail "helixqa.mutation a scanner mutated to report NOTHING still exited 0 — the self-test is a rubber stamp (§1.1)"
  elif grep -q 'Scanner self-test FAILED' "$SB/mut.log"; then
    pass "helixqa.mutation the neutered scanner copy exited $MRC with 'Scanner self-test FAILED' — the self-test genuinely catches a silent scanner (§1.1)"
  else
    fail "helixqa.mutation the neutered scanner copy exited $MRC but never printed the FAILED needle; the failure is not attributable"
  fi
else
  skip "helixqa.scanner_selftest the scanner self-test is absent from the pinned checkout (reason artifact_not_yet_built)"
fi

# ---- assertion 5: HelixQA's CONST-033 host-power guard -------------------------------------------
if [ -f "$HOSTGUARD" ]; then
  timeout -k 10 180 bash "$HOSTGUARD" "$SUB" >"$SB/hostguard.log" 2>&1
  HRC=$?
  if [ "$HRC" = 0 ]; then
    pass "helixqa.host_power_guard CONST-033 found no host-level power-state call site in the checkout (exit 0)"
  else
    fail "helixqa.host_power_guard CONST-033 exited $HRC (want 0); output:"; tail -6 "$SB/hostguard.log" | sed 's/^/    /'
  fi
fi

# ---- assertion 6: the Go framework leg — real build when the topology exists, else honest SKIP ----
# The eight own-org modules HelixQA's go.mod `replace` block points at, relative to the module root.
# A target counts as present only when it carries a `go.mod` — that file is exactly the precondition the
# Go toolchain needs, so a bare empty directory never counts as a satisfied dependency (§11.4.201(7)).
REPLACE_DIRS="challenges containers doc_processor llm_orchestrator llm_provider llms_verifier/llm-verifier security vision_engine"
missing=""
for d in $REPLACE_DIRS; do
  [ -f "$SUB/../$d/go.mod" ] || missing="$missing $d"
done
if [ -n "$missing" ]; then
  skip "helixqa.go_build the Go QA framework is NOT buildable in this hub: go.mod replace targets absent —$missing (reason topology_unsupported: the required sibling-module topology is absent, §11.4.3/§11.4.69; never a FAIL — the code is healthy, §11.4.1)"
elif ! command -v go >/dev/null 2>&1; then
  skip "helixqa.go_build every replace target is present but 'go' is not installed (reason topology_unsupported)"
else
  ( cd "$SUB" && timeout -k 15 900 env GOFLAGS=-mod=mod go build ./... ) >"$SB/gobuild.log" 2>&1
  GRC=$?
  if [ "$GRC" = 0 ]; then
    pass "helixqa.go_build 'go build ./...' on the real HelixQA module tree exited 0"
  else
    fail "helixqa.go_build 'go build ./...' exited $GRC (want 0); output:"; tail -8 "$SB/gobuild.log" | sed 's/^/    /'
  fi
fi

echo "helixqa: PASS=$PASS_N FAIL=$FAIL_N SKIP=$SKIP_N determinism=$([ "${sig1:-x}" = "${sig2:-y}" ] && echo IDENTICAL || echo DIVERGED)"
[ "$FAIL_N" -eq 0 ]
