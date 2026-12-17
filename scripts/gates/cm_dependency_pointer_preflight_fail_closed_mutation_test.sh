#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Purpose:  Paired §1.1 mutation test for
#           scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh
#           (§11.4.233(G)).
#
#           Each case BUILDS A REAL SCRATCH TREE and mutates the CONDITION the
#           gate asserts — a declared submodule pointer that is absent,
#           uninitialised, drifted or unfetchable. It never edits an artefact the
#           gate reads, because a mutation that only rewrites a ledger proves
#           nothing (D43).
#
#           Why this gate needs a seam at all (measured 2026-12-06): 27 of 29
#           declared submodules in this repository carried content but were NOT
#           git checkouts, so their recorded gitlinks were unverifiable. The gate
#           correctly FAILED. A gate that is correct but unwired protects
#           nothing, so it is wired only after this test proves it can fail.
#
# Usage:    bash scripts/gates/cm_dependency_pointer_preflight_fail_closed_mutation_test.sh
# Outputs:  ok/NOT OK per case, a summary, exit 0 iff all pass.
# Side-effects: scratch trees under mktemp -d only.
# Dependencies: bash 4+, git.
# Cross-references: §1.1, §11.4.233(G), §11.4.201(1), §11.4.224
# Last verified: 2026-12-06
set -uo pipefail

GATE_NAME="CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="$ROOT/scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh"

asserts=0; fails=0
ok() { asserts=$((asserts+1)); printf 'ok     - %s\n' "$1"; }
no() { asserts=$((asserts+1)); fails=$((fails+1)); printf 'NOT OK - %s\n' "$1"; }

[ -f "$GATE" ] || { printf 'NOT OK - gate missing at %s\n' "$GATE"; exit 1; }
bash -n "$GATE" || { printf 'NOT OK - gate is not syntactically valid\n'; exit 1; }

T="$(mktemp -d "${TMPDIR:-/tmp}/deppointer.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT

# Build a scratch project whose ONE submodule is a genuine, initialised git repo
# at exactly the recorded gitlink. This is the golden-GOOD case.
mk_good_tree() {
  local d="$1" sub="$2"
  mkdir -p "$d/$sub"
  ( cd "$d" && git init -q 2>/dev/null
    printf '[submodule "%s"]\n\tpath = %s\n\turl = %s\n' "$sub" "$sub" "git@example.invalid:x/y.git" > .gitmodules
    git add .gitmodules >/dev/null 2>&1
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
      git commit -q -m init >/dev/null 2>&1 )
  ( cd "$d/$sub" && git init -q 2>/dev/null; printf 'x\n' > f; git add f >/dev/null 2>&1
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
      git commit -q -m sub >/dev/null 2>&1 )
  local sha; sha="$(cd "$d/$sub" && git rev-parse HEAD 2>/dev/null)"
  ( cd "$d" && git add "$sub" >/dev/null 2>&1
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
      git commit -q -m pin >/dev/null 2>&1 )
  printf '%s\n' "$sha"
}

echo "# --- golden-GOOD: a real, initialised, aligned pointer must PASS ---"
d="$T/good"; sha="$(mk_good_tree "$d" submodules/alpha)"
if out="$(bash "$GATE" --root "$d" 2>&1)"; then
  ok "golden-good tree passes (gitlink $sha)"
else
  no "golden-good tree FAILED the gate: $(printf '%s' "$out" | tail -2 | tr '\n' ' ')"
fi

echo "# --- MUTATION A: submodule present but NOT a git checkout (uninitialised) ---"
d="$T/uni"; mk_good_tree "$d" submodules/alpha >/dev/null
# §11.4.287: a destructive delete MUST guard its target with ${VAR:?}. This is a
# scratch tree under mktemp, but the rule is unconditional — "it is only a temp
# dir" is exactly the reasoning that turns an empty variable into an unbounded
# delete. The sweep flagged this line before it shipped.
rm -rf "${d:?}/submodules/alpha/.git"
if out="$(bash "$GATE" --root "$d" 2>&1)"; then
  no "uninitialised submodule PASSED — the gate cannot see the 27-of-29 condition"
else
  ok "uninitialised submodule FAILED the gate"
fi

echo "# --- MUTATION B: checkout HEAD drifted from the recorded gitlink ---"
d="$T/drift"; mk_good_tree "$d" submodules/alpha >/dev/null
( cd "$d/submodules/alpha" && printf 'y\n' >> f && git add f >/dev/null 2>&1
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
    git commit -q -m drift >/dev/null 2>&1 )
if out="$(bash "$GATE" --root "$d" 2>&1)"; then
  no "drifted HEAD PASSED — a submodule on a different commit is not verifiable"
else
  ok "drifted HEAD FAILED the gate"
fi

echo "# --- MUTATION C: declared submodule ABSENT from the tree ---"
d="$T/absent"; mk_good_tree "$d" submodules/alpha >/dev/null
rm -rf "${d:?}/submodules/alpha"
if out="$(bash "$GATE" --root "$d" 2>&1)"; then
  no "absent submodule PASSED — a missing checkout read as present is the §11.4.233(G) defect"
else
  ok "absent submodule FAILED the gate"
fi

echo "# --- CONTROL NEEDLE: the gate is not simply failing everything (§11.4.201(7)(b)) ---"
d="$T/needle"; mk_good_tree "$d" submodules/alpha >/dev/null
if bash "$GATE" --root "$d" >/dev/null 2>&1; then
  ok "control needle — a correct tree still PASSES, so the FAILs above are the condition"
else
  no "control needle FAILED — the gate rejects correct trees, so its FAILs prove nothing"
fi

echo
printf 'TOTALS: assertions=%d failures=%d\n' "$asserts" "$fails"
if [ "$fails" -eq 0 ]; then
  printf '%s: MUTATION PAIR VALID\n' "$GATE_NAME"; exit 0
fi
printf '%s: MUTATION PAIR INVALID\n' "$GATE_NAME"; exit 1
