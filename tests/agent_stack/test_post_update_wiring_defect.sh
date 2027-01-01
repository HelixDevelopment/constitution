#!/usr/bin/env bash
# =============================================================================
# tests/agent_stack/test_post_update_wiring_defect.sh — the SC-09 contract, proved
# at the POST-UPDATE HOOK level (not just at the classifier): an agent-wiring
# failure that the repository is responsible for MUST fail the hook, and a
# legitimately empty host MUST NOT.
#
# ── Why this test exists separately from tests/lib/test_agent_wiring_verdict.sh ─
# The unit suite proves the classifier decides correctly. This suite proves the
# classifier is actually WIRED INTO the hook's exit code — §11.4.108: source-present
# is not runtime-active, and a classifier no seam consults refuses nothing.
#
# ── Cases ──────────────────────────────────────────────────────────────────
#   D1 installer exits 1 (a real failure)          -> hook exit 3, "Defects (" block
#   D2 installer exits 4 (BLIND) while platforms.tsv shows a platform IS installed
#                                                  -> hook exit 3 (a contradiction)
#   D3 installer exits 4 and NO platform is installed -> hook exit 0, BLIND warning
#   D4 installer exits 0                            -> hook exit 0, no Defects block
#                                                     (the golden-FALSE guard: the
#                                                     contract must not fire on a
#                                                     correctly wired host)
#   D5 the wiring classifier is TRACKED at HEAD but absent from the checkout
#                                                   -> hook exit 1 (broken checkout,
#                                                      its own louder failure)
#
# Usage : bash tests/agent_stack/test_post_update_wiring_defect.sh
# Exit  : 0 all cases hold · 1 a case failed · 2 environment error
# Fixtures: a throwaway $TMPDIR tree; the fake HOME lives inside it.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
HOOK_SRC="$REPO/scripts/post_update_hook.sh"
LIB_SRC="$REPO/scripts/lib/agent_wiring_verdict.sh"
for f in "$HOOK_SRC" "$LIB_SRC"; do [ -r "$f" ] || { echo "env: missing $f" >&2; exit 2; }; done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/puh_defect.XXXXXX")" || { echo "env: no temp dir" >&2; exit 2; }
# shellcheck disable=SC2064
trap 'rm -rf -- "$TMP"' EXIT INT TERM

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS  %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$*"; }
eq() { if [ "$2" = "$3" ]; then ok "$1 (got '$3')"; else bad "$1 (got '$3', want '$2')"; fi; }
has() { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else bad "$1 (missing '$3')"; fi; }
hasnt() { if printf '%s' "$2" | grep -qF -- "$3"; then bad "$1 (unexpected '$3')"; else ok "$1"; fi; }

# ── fixture: a minimal constitution whose 4g installer exits <rc> ──────────
build() { # <name> <installer rc> <platforms row or "">
    local name=$1 rc=$2 row=$3
    local c="$TMP/$name/const" p="$TMP/$name/proj" h="$TMP/$name/home"
    mkdir -p "$c/scripts/lib" "$c/scripts/agent_extensions" "$c/scripts/label-sync/hooks" "$p" "$h"
    cp "$HOOK_SRC" "$c/scripts/post_update_hook.sh"
    cp "$LIB_SRC" "$c/scripts/lib/agent_wiring_verdict.sh"
    # the hook fails closed (BLIND, exit 1) when the 11.4.32 sweep engine is absent; this suite only
    # exercises the wiring-verdict path, so the fixture carries a sweep stub that passes.
    printf '#!/bin/sh\necho "SWEEP-RESULT|stub"\nexit 0\n' >"$c/scripts/verify-all-constitution-rules.sh"
    chmod +x "$c/scripts/verify-all-constitution-rules.sh"
    printf '#!/bin/sh\necho "install_agent_extensions: detected=1 installed=0"\nexit %s\n' "$rc" \
        >"$c/scripts/agent_extensions/install_agent_extensions.sh"
    {
        printf '# platform\tdetect_cli\tdetect_dirs\tmechanism\tproject_skills_dir\tuser_skills_dir\tproject_extension_dir\tuser_extension_dir\tevidence\n'
        [ -n "$row" ] && printf '%s\n' "$row"
    } >"$c/scripts/agent_extensions/platforms.tsv"
    echo '# c' >"$c/Constitution.md"
    (
        cd "$c" || exit 2
        git init -q -b main .
        git add -A
        git -c user.email=t@t -c user.name=t commit -q -m fixture
    ) || return 2
    printf '%s' "$c"
}

run_hook() { # <const> <proj> <home> -> sets HOUT / HRC
    local c=$1 p=$2 h=$3
    HRC=0
    HOUT="$(cd "$p" && HOME="$h" CONST_DIR="$c" PROJECT_ROOT="$p" bash "$c/scripts/post_update_hook.sh" 2>&1)" || HRC=$?
}

# A platforms row whose detect_dirs EXISTS under the fixture HOME (platform present).
mkdir -p "$TMP/ph/.pi/agent"
PRESENT_ROW="$(printf 'pi\tno-such-cli-puh\t~/.pi/agent\tskills-dir\t.pi/skills\t.pi/agent/skills\t.pi/extensions\t.pi/agent/extensions\tfixture row (present via dir)')"

echo "== D1: the installer fails (rc=1) — the hook MUST NOT claim success =="
c="$(build d1 1 "")" || { echo "env: fixture build failed" >&2; exit 2; }
run_hook "$c" "$TMP/d1/proj" "$TMP/ph"
eq "D1 hook exits 3 (a DEFECT, distinct from 1 = ERRORS)" 3 "$HRC"
has "D1 the summary prints a Defects block" "$HOUT" "Defects ("
has "D1 the defect names the installer" "$HOUT" "install_agent_extensions.sh exited 1"
hasnt "D1 the hook does NOT print 'completed successfully'" "$HOUT" "Post-update hook completed successfully"
has "D1 the hook still reached the SUMMARY (every later step ran)" "$HOUT" "SUMMARY"

echo "== D2: BLIND (rc=4) while a platform IS installed — a contradiction =="
c="$(build d2 4 "$PRESENT_ROW")" || exit 2
run_hook "$c" "$TMP/d2/proj" "$TMP/ph"
eq "D2 hook exits 3" 3 "$HRC"
has "D2 the defect names the contradiction (BLIND on a host with a platform)" "$HOUT" "contradiction"

echo "== D3: BLIND on a host with NO platform — honest, not a defect (the false-positive guard) =="
c="$(build d3 4 "")" || exit 2
run_hook "$c" "$TMP/d3/proj" "$TMP/ph"
eq "D3 hook exits 0 (an empty host must not fail a pull)" 0 "$HRC"
has "D3 the run is reported as BLIND, not as a pass" "$HOUT" "BLIND, not a pass"
hasnt "D3 no Defects block is printed" "$HOUT" "Defects ("

echo "== D4: the installer succeeds — the contract must NOT fire (golden-FALSE) =="
c="$(build d4 0 "$PRESENT_ROW")" || exit 2
run_hook "$c" "$TMP/d4/proj" "$TMP/ph"
eq "D4 hook exits 0" 0 "$HRC"
has "D4 the extensions are reported wired" "$HOUT" "extensions wired/verified"
hasnt "D4 no Defects block is printed" "$HOUT" "Defects ("

echo "== D5: the classifier is TRACKED at HEAD but missing — a broken checkout =="
c="$(build d5 0 "")" || exit 2
rm -f "$c/scripts/lib/agent_wiring_verdict.sh"
run_hook "$c" "$TMP/d5/proj" "$TMP/ph"
eq "D5 hook exits 1 (it cannot classify anything, so it refuses loudly)" 1 "$HRC"
has "D5 the refusal names the missing classifier" "$HOUT" "tracked at HEAD but missing"

echo "----------------------------------------------------------------------"
echo "post-update wiring-defect suite: $pass passed, $fail failed"
if [ "$fail" -eq 0 ]; then
    echo "RESULT: GREEN"
    exit 0
fi
echo "RESULT: RED"
exit 1
