#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_capability_matrix_present_and_in_sync_mutation_test.sh — paired §1.1 meta-test for
# cm_capability_matrix_present_and_in_sync.sh (CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC, §11.4.254).
#
# Mutation class (§1.1 / D43) — the CONDITION is the matrix document's content plus the
# .gitmodules join, so each case builds a SCRATCH TREE with a real git index and mutates the DOCUMENT:
# drop a row's class citation, invent an upstream the repository does not declare, duplicate a
# component number, empty the matrix. No gate line is edited.
#
# Cases
#   G1 a complete matrix in a scratch tree + declared upstreams -> exit 0 (golden-FALSE)
#   G2 the LIVE matrix of this repository                     -> exit 0
#   M1 a component row citing no §11.4.254(A) class           -> exit 1
#   M2 an upstream named but not declared in .gitmodules       -> exit 1
#   M3 a duplicated component number                           -> exit 1
#   M4 zero component rows                                     -> exit 1
#   M5 the matrix present but UNTRACKED                        -> exit 1
#   M6 no matrix at all                                        -> exit 3 SKIP (never PASS)
#
# Exit codes: 0 all good · 1 a case failed · 2 environment.
# Cross-references: §1.1, §11.4.254, §11.4.215, §11.4.201(1), docs/scripts/cm_capability_matrix_present_and_in_sync.md
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="${CM_MATRIX_GATE_UNDER_TEST:-$HERE/cm_capability_matrix_present_and_in_sync.sh}"
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "BLIND: git required" >&2; exit 2; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_matrix_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
P=0; F=0
ok(){ P=$((P+1)); echo "PASS: $1"; }; bad(){ F=$((F+1)); echo "FAIL: $1"; }

MATRIX_REL="docs/services/CAPABILITY_MATRIX.md"
body(){ # body <offers2> <requires2> <row3>
  cat <<EOF
# Capability matrix

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-06T00:00:00Z |

## 2. The matrix

| # | Component | Entry point(s) | Offers | Requires (class) |
|---|---|---|---|---|
| 1 | alpha | a.sh | serves X | **deps**: go |
| 2 | beta | b.sh \| b2.sh | ${1:-serves Y} | ${2:-**host**: disk} |
${3:-}

## 3. Capabilities required FROM others

| Required upstream | Required by | Present here? |
|---|---|---|
| \`submodules/docs_chain\` | alpha | present |
EOF
}
mk(){ # mk <name> -> scratch git root with a tracked matrix
  local d="$TMP/$1"; mkdir -p "$d/$(dirname "$MATRIX_REL")"
  printf '[submodule "submodules/docs_chain"]\n\tpath = submodules/docs_chain\n' > "$d/.gitmodules"
  git -C "$d" init -q >/dev/null 2>&1
  body > "$d/$MATRIX_REL"
  git -C "$d" add -A >/dev/null 2>&1
  printf '%s' "$d"
}
run(){ bash "$GATE" --root "$1" --quiet >"$TMP/out" 2>&1; echo $?; }
expect(){ if [ "$2" = "$1" ]; then ok "$3 -> exit $1"; else bad "$3 -> expected $1, got $2 ($(tail -1 "$TMP/out"))"; fi; }

D="$(mk g1)"; expect 0 "$(run "$D")" "G1 complete matrix + declared upstream"
expect 0 "$(run "$ROOT")" "G2 the live matrix of this repository"

D="$(mk m1)"; body "serves Y" "go toolchain only" > "$D/$MATRIX_REL"
expect 1 "$(run "$D")" "M1 a component row citing no class"

D="$(mk m2)"; sed -i 's|`submodules/docs_chain`|`submodules/ghost`|' "$D/$MATRIX_REL"
expect 1 "$(run "$D")" "M2 upstream not declared in .gitmodules"

D="$(mk m3)"; body "" "" "| 2 | gamma | c.sh | serves Z | **env**: X |" > "$D/$MATRIX_REL"
sed -i 's/^| 2 | beta/| 3 | beta/' "$D/$MATRIX_REL"
expect 1 "$(run "$D")" "M3 component numbers not sequential"

D="$(mk m4)"; { printf '# Capability matrix\n\n| Revision | 1 |\n\n## 2. The matrix\n\n| # | Component | Entry point(s) | Offers | Requires (class) |\n|---|---|---|---|---|\n\n'; } > "$D/$MATRIX_REL"
expect 1 "$(run "$D")" "M4 zero component rows"

D="$(mk m5)"; git -C "${D:?}" rm -q --cached "$MATRIX_REL" >/dev/null 2>&1
expect 1 "$(run "$D")" "M5 matrix present but untracked"

E="$TMP/empty"; mkdir -p "$E"; git -C "$E" init -q >/dev/null 2>&1
expect 3 "$(run "$E")" "M6 no matrix is SKIP, never PASS"

echo "SUMMARY pass=$P fail=$F"
[ "$F" -eq 0 ] || exit 1
exit 0
