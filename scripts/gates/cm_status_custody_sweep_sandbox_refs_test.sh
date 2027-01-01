#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_status_custody_sweep_sandbox_refs_test.sh — fault-injection test of the sandbox ref
# handling in scripts/gates/cm_status_custody_sweep_mutation_test.sh.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The mutation unit copies every real ref into its sandbox and must neither refuse a valid
# repository nor pass on a broken enumeration. This test extracts that sandbox-building
# block and runs it against fixture repositories with a git shim on PATH that injects
# faults (failing or truncated for-each-ref, partial fetch, show-ref status 128/129, a ref
# deleted or added once after the fetch, a repository with zero refs).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_status_custody_sweep_sandbox_refs_test.sh [script-with-block]
# The optional argument names another copy of the unit (used to replay the test on an older
# revision); the default is the unit next to this file.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# The unit under test (read-only). No network.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# One "OK <case>" or "BAD <case>" line per case, then a summary; exit 0 when no case is BAD.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# A mktemp directory with tiny fixture repositories, removed on exit. Never writes to the
# tracked tree and never reassigns HOME (§11.4.287).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, git, awk.
#
# ── Cross-references ─────────────────────────────────────────────────────────
# §1.1, §11.4.201(6), docs/scripts/cm_status_custody_sweep_sandbox_refs_test.md
#
# ── Last verified ────────────────────────────────────────────────────────────
# 2027-01-01
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${1:-$HERE/cm_status_custody_sweep_mutation_test.sh}"
T="$(mktemp -d "${TMPDIR:-/tmp}/sbrefs.XXXXXX")" || exit 1
trap '[ -n "${T:-}" ] && [ -d "$T" ] && rm -rf -- "${T:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
G=/usr/bin/git
# fixtures
$G init -q -b main "$T/many" && $G -C "$T/many" commit -q --allow-empty -m one \
  && $G -C "$T/many" branch a && $G -C "$T/many" branch b && $G -C "$T/many" tag v1
SHA="$($G -C "$T/many" rev-parse HEAD)"
$G init -q "$T/zero" && $G -C "$T/zero" fetch -q "$T/many" "$SHA" && $G -C "$T/zero" checkout -q --detach FETCH_HEAD
$G -C "$T/zero" for-each-ref | wc -l | grep -qx 0 || { echo "fixture: zero repo has refs"; exit 1; }
# shim
mkdir "$T/shim"
cat > "$T/shim/git" <<'SH'
#!/usr/bin/env bash
REAL=/usr/bin/git
a=" $* "
on_root() { [[ "$a" == *" -C $SHIM_ROOT "* ]]; }
case "$a" in
 *" for-each-ref "*--format=*refname*) if on_root && [[ "$a" != *" refs/real"* ]]; then
    n=0; [ -e "$SHIM_STATE.enum" ] && n=$(cat "$SHIM_STATE.enum"); echo $((n+1)) >"$SHIM_STATE.enum"
    case "$SHIM_MODE" in
     enum128) exit 128;;
     trunc128) $REAL "$@" | head -n 2; exit 128;;
     empty0) exit 0;;
     list2fail) [ "$n" -ge 3 ] && exit 128;;  # the 3 retry tries list once each (n=0..2); any further listing (e.g. inside comm) fails
     headsw_b) if [ "$n" = 0 ]; then $REAL "$@"; $REAL -C "$SHIM_ROOT" checkout -q -b switched; exit 0; fi;;
     headsw_m) if [ "$n" = 0 ]; then $REAL "$@"; $REAL -C "$SHIM_ROOT" branch -q -m main renamed; exit 0; fi;;
     delafter) if [ "$n" = 0 ]; then $REAL -C "$SHIM_ROOT" update-ref -d refs/heads/b; fi;;
     addafter) if [ "$n" = 0 ]; then $REAL -C "$SHIM_ROOT" update-ref refs/heads/late HEAD; fi;;
    esac; fi;;
 *" for-each-ref "*--format=x*) if on_root && [[ "$a" != *" refs/real"* ]]; then  # old code's count call
    n=0; [ -e "$SHIM_STATE.cnt" ] && n=$(cat "$SHIM_STATE.cnt"); echo $((n+1)) >"$SHIM_STATE.cnt"
    case "$SHIM_MODE" in
     enum128) exit 128;;
     trunc128) $REAL "$@" | head -n 2; exit 128;;
     empty0) exit 0;;
     delafter) if [ "$n" = 0 ]; then $REAL -C "$SHIM_ROOT" update-ref -d refs/heads/b; fi;;
     addafter) if [ "$n" = 0 ]; then $REAL -C "$SHIM_ROOT" update-ref refs/heads/late HEAD; fi;;
    esac; fi;;
 *" show-ref "*) case "$SHIM_MODE" in showref128) exit 128;; showref129) exit 129;; esac;;
 *" fetch "*"+refs/*:refs/real/*"*) case "$SHIM_MODE" in partial|list2fail|showref128|showref129) args=(); for x in "$@"; do [ "$x" = "+refs/*:refs/real/*" ] && x="+refs/heads/main:refs/real/heads/main"; args+=("$x"); done; exec $REAL "${args[@]}";; esac;;
esac
exec $REAL "$@"
SH
chmod +x "$T/shim/git"
# extract block: from BASE= line to the line before the mkdir of the sandbox layout
awk '/^BASE="\$SB\/base"/{on=1} /^mkdir -p "\$BASE\/scripts\/gates"/{on=0} on' "$SCRIPT" > "$T/block.sh"
[ -s "$T/block.sh" ] || { echo "no block extracted"; exit 1; }
bad=0
run() { # run <name> <expect PASS|FAIL> <mode> <repo-dir>
  local name="$1" exp="$2" mode="$3" repo="$T/$4" out got
  # fresh mutable copy of the repo (cp -a keeps the detached / zero-ref shape)
  rm -rf -- "${T:?}/fx"; cp -a "$repo" "$T/fx"
  rm -f "$T"/st.*
  out="$(PATH="$T/shim:$PATH" SHIM_MODE="$mode" SHIM_ROOT="$T/fx" SHIM_STATE="$T/st" ROOT="$T/fx" SB="$T/sbx" bash -c '
    set -uo pipefail; rm -rf "$SB"; mkdir -p "$SB"
    . "'"$T"'/block.sh"; echo SANDBOX_OK' 2>&1)"
  if grep -q '^SANDBOX_OK$' <<<"$out"; then got=PASS; else got=FAIL; fi
  if [ "$got" = "$exp" ]; then printf 'OK %s (expected %s, got %s)\n' "$name" "$exp" "$got"; else
    bad=$((bad+1)); printf 'BAD %s (expected %s, got %s)\n    %s\n' "$name" "$exp" "$got" "$(tail -n 2 <<<"$out")"; fi
}
run normal-branches          PASS none      many
run zero-ref-sha-checkout    PASS none      zero
run enum-rc128               FAIL enum128   many
run enum-truncated-rc128     FAIL trunc128  many
run enum-empty-rc0-HEADsym   FAIL empty0    many
run partial-fetch            FAIL partial   many
run partial-fetch-2nd-list-fails FAIL list2fail many
run showref-128              FAIL showref128 many
run showref-129              FAIL showref129 many
run ref-deleted-after-fetch  PASS delafter  many
run ref-added-once-after-fetch PASS addafter many
run head-switched-once-checkout-b PASS headsw_b many
run head-switched-once-branch-m   PASS headsw_m many
run enum-rc128-detached-HEAD  FAIL enum128 zero

if [ "$bad" -eq 0 ]; then echo "summary: all cases as expected"; else echo "summary: $bad case(s) BAD"; exit 1; fi
