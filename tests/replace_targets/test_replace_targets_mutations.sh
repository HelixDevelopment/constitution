#!/usr/bin/env bash
# tests/replace_targets/test_replace_targets_mutations.sh — paired §1.1 mutation test for the HelixQA
# go.mod replace-target derivation (tests/replace_targets/lib/replace_targets.sh).
#
# Purpose
#   Prove the derivation that feeds test_helixqa.sh's `helixqa.go_build` leg is LOAD-BEARING, not
#   decoration (§1.1, §11.4.224(C)). The defect it removes: the leg used to hold its eight targets as a
#   hardcoded literal, so the day HelixQA's go.mod gained a ninth `replace` target the leg would still
#   see its eight literal entries present, run `go build ./...`, and FAIL on the ninth sibling's absence
#   — a FALSE FAIL on absent topology (§11.4.1). M1 below replays exactly that and shows the hardcoded
#   approach misses the ninth target while the derivation sees it.
#
# Usage
#   bash tests/replace_targets/test_replace_targets_mutations.sh     # 0 all cases as expected, 1 a case diverged
#
# Inputs
#   tests/replace_targets/lib/replace_targets.sh, submodules/helixqa/go.mod + helix-deps.yaml (for the REAL
#   control case). Everything else is synthesised under $TMPDIR.
#
# Outputs
#   one `ok`/`BAD` line per case, then a `replace-targets mutations: PASS=n FAIL=n` summary.
#   Exit 0 when every case behaved as required, 1 otherwise.
#
# Side-effects
#   Creates and removes one scratch tree under $TMPDIR. Never writes the pinned submodule (§11.4.287).
#
# Dependencies
#   bash, mktemp, awk, grep, tr, coreutils. No network, no Go toolchain — hermetic (§11.4.289).
#
# Cross-references
#   §1.1 (paired mutation) · §11.4.224 (test-first, RED-capable) · §11.4.1 (a false FAIL sends someone
#   to fix healthy code) · §11.4.201(7) (a bare directory is not a satisfied dependency) ·
#   §11.4.201(7)(b) (control needle) · §11.4.6 (no-guessing) · tests/helixqa/test_helixqa.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="${HELIXQA_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
LIB="$ROOT/tests/replace_targets/lib/replace_targets.sh"
REAL_SUB="$ROOT/submodules/helixqa"

[ -r "$LIB" ] || { echo "BAD setup missing $LIB" >&2; exit 1; }
# shellcheck source=tests/replace_targets/lib/replace_targets.sh
. "$LIB"

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-replace-targets.XXXXXX")" || { echo "BAD setup mktemp failed" >&2; exit 1; }
case "$SB" in "$TMPBASE"/test-replace-targets.*) ;; *) echo "BAD setup scratch outside temp base: $SB" >&2; exit 1 ;; esac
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
ok()  { echo "ok  $*"; PASS_N=$((PASS_N + 1)); }
bad() { echo "BAD $*"; FAIL_N=$((FAIL_N + 1)); }
check() { if [ "$1" = 0 ]; then ok "$2"; else bad "$2${3:+ — $3}"; fi; }

# --- fixture helpers -----------------------------------------------------------------------------
mkmod() { # mkmod <dir> ; stdin = go.mod body
  mkdir -p "$1" && cat > "$1/go.mod"
}
depsfile() { # depsfile <path> <Name> <ssh_url> ...
  local f="$1"; shift
  { printf 'schema_version: 1\n\ndeps:\n'
    while [ "$#" -ge 2 ]; do
      printf '  - name: %s\n    ssh_url: %s\n    ref: main\n' "$1" "$2"; shift 2
    done
  } > "$f"
}

# ---- M1: THE DEFECT THIS FIX CLOSES — a ninth replace target is seen by the derivation ------------
# A module root with a ninth, undeclared target. The DERIVATION must report 9 targets and classify the
# ninth as genuinely-absent; the OLD hardcoded eight must miss it entirely. If the derivation ever
# regresses to a literal, this case fails.
M1="$SB/m1"; mkdir -p "$M1/mod"
mkmod "$M1/mod" <<'EOF'
module digital.vasic.helixqa
go 1.25
replace (
	digital.vasic.challenges => ../challenges
	digital.vasic.containers => ../containers
	digital.vasic.newthing => ../new_thing
)
EOF
mkdir -p "$M1/challenges" "$M1/containers"
printf 'module a\ngo 1.25\n' > "$M1/challenges/go.mod"
printf 'module b\ngo 1.25\n' > "$M1/containers/go.mod"
got_n="$(helixqa_replace_targets "$M1/mod/go.mod" | grep -c . || true)"
check "$([ "$got_n" = 3 ] && echo 0 || echo 1)" "M1 derivation sees all 3 targets incl. the added one (got $got_n, want 3)" "a hardcoded list would pin this at 2"
cls9="$(helixqa_classify_target "$M1/mod" "../new_thing" "")"
check "$([ "$cls9" = genuinely-absent ] && echo 0 || echo 1)" "M1 the added ninth/third target classifies genuinely-absent (got '$cls9')"
# The old approach: a literal two-name list cannot see the third. This is the load-bearing proof.
hardcoded="challenges containers"
hardcoded_missing=0
for d in $hardcoded; do [ -f "$M1/mod/../$d/go.mod" ] || hardcoded_missing=$((hardcoded_missing + 1)); done
check "$([ "$hardcoded_missing" = 0 ] && echo 0 || echo 1)" "M1 MUTATION: the former hardcoded list reports 0 missing while the derivation reports 1 — the literal was blind" "hardcoded_missing=$hardcoded_missing"

# ---- M2: declared-but-absent is NOT genuinely-absent ---------------------------------------------
M2="$SB/m2"; mkdir -p "$M2/mod"
mkmod "$M2/mod" <<'EOF'
module m
go 1.25
replace (
	digital.vasic.visionengine => ../vision_engine
)
EOF
depsfile "$M2/deps.yaml" VisionEngine git@github.com:HelixDevelopment/VisionEngine.git
cls="$(helixqa_classify_target "$M2/mod" "../vision_engine" "$M2/deps.yaml")"
check "$([ "$cls" = declared-not-incorporated ] && echo 0 || echo 1)" "M2 a target declared in helix-deps.yaml but absent on disk is declared-not-incorporated (got '$cls')"
url="$(helixqa_declared_dep_url "$M2/deps.yaml" "../vision_engine")"
check "$([ "$url" = "git@github.com:HelixDevelopment/VisionEngine.git" ] && echo 0 || echo 1)" "M2 the declared ssh_url is resolved for the remedy message (got '$url')"
cls_no="$(helixqa_classify_target "$M2/mod" "../vision_engine" "")"
check "$([ "$cls_no" = genuinely-absent ] && echo 0 || echo 1)" "M2 MUTATION: with no deps file the same target degrades to genuinely-absent (got '$cls_no') — the declaration lookup is load-bearing"

# ---- M3/M4: present needs a real go.mod, not just a directory ------------------------------------
M3="$SB/m3"; mkdir -p "$M3/mod/../present_dep"; printf 'module p\ngo 1.25\n' > "$M3/present_dep/go.mod"
check "$([ "$(helixqa_classify_target "$M3/mod" "../present_dep" "")" = present ] && echo 0 || echo 1)" "M3 a sibling carrying go.mod is present"
mkdir -p "$M3/mod/../empty_dep"
check "$([ "$(helixqa_classify_target "$M3/mod" "../empty_dep" "")" = genuinely-absent ] && echo 0 || echo 1)" "M4 MUTATION: a BARE directory without go.mod is NOT present (§11.4.201(7)) — a directory is not a satisfied dependency"

# ---- M5: the one-line replace form is parsed ------------------------------------------------------
M5="$SB/m5"; mkdir -p "$M5"
mkmod "$M5" <<'EOF'
module o
go 1.25
replace digital.vasic.challenges => ../challenges
replace (
	digital.vasic.security => ../security
)
EOF
got="$(helixqa_replace_targets "$M5/go.mod" | tr '\n' ' ')"
check "$([ "$got" = "../challenges ../security " ] && echo 0 || echo 1)" "M5 both the one-line and block replace forms are parsed (got '$got')"

# ---- M6: control needle — parse and arrow count agree on the REAL go.mod --------------------------
if [ -r "$REAL_SUB/go.mod" ]; then
  rn="$(helixqa_replace_targets "$REAL_SUB/go.mod" | grep -c . || true)"
  ra="$(helixqa_replace_arrow_count "$REAL_SUB/go.mod")"
  check "$([ "$rn" = "$ra" ] && echo 0 || echo 1)" "M6 CONTROL NEEDLE: on the real go.mod the parse ($rn) and the arrow count ($ra) agree — the instrument sees what the file contains"
  # M7: first-segment match — llms_verifier/llm-verifier is satisfied by the LLMsVerifier declaration.
  if [ -r "$REAL_SUB/helix-deps.yaml" ]; then
    c="$(helixqa_classify_target "$REAL_SUB" "../llms_verifier/llm-verifier" "$REAL_SUB/helix-deps.yaml")"
    check "$([ "$c" = declared-not-incorporated ] && echo 0 || echo 1)" "M7 the nested target llms_verifier/llm-verifier resolves to the LLMsVerifier declaration by first segment (got '$c')"
  else
    echo "ok  M7 skipped: no $REAL_SUB/helix-deps.yaml"
    PASS_N=$((PASS_N + 1))
  fi
else
  echo "ok  M6/M7 skipped: no $REAL_SUB/go.mod (submodule not checked out)"
  PASS_N=$((PASS_N + 1))
fi

# ---- M8: a go.mod with no replace directives is a legitimate zero, not a blind parse --------------
M8="$SB/m8"; mkdir -p "$M8"
printf 'module z\n\ngo 1.25\n' > "$M8/go.mod"
zn="$(helixqa_replace_targets "$M8/go.mod" | grep -c . || true)"
za="$(helixqa_replace_arrow_count "$M8/go.mod")"
check "$([ "$zn" = 0 ] && [ "$za" = 0 ] && echo 0 || echo 1)" "M8 a go.mod with no replace directives yields 0 parsed and 0 arrows (agreeing) — not a blind parse (got $zn/$za)"

echo "replace-targets mutations: PASS=$PASS_N FAIL=$FAIL_N"
[ "$FAIL_N" -eq 0 ]
