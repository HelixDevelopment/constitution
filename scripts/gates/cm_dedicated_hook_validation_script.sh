#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_dedicated_hook_validation_script.sh — CM-DEDICATED-HOOK-VALIDATION-SCRIPT
# gate (§11.4.234(A)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.234(A): validation must live as an EXPLICIT stage of ONE dedicated,
# executable, idempotent commit/push script that runs, IN ORDER,
#   1 submodule/workspace sync · 2 commit · 3 hook validations ·
#   4 push to all upstreams · 5 closing green/clean verification
# and prints per-stage evidence. Relocating validation out of an automatic hook
# (§11.4.234(B)) is only lawful if this script IS that destination; otherwise
# the disconnect silently deleted the validation.
#
# This gate asserts the SHAPE of the mechanism, mechanically:
#   (a) the script exists, is executable, and PARSES under the interpreter its
#       own shebang names (§11.4.67 — a bash-only script with `#!/bin/sh` is
#       rejected at parse time, the incident class);
#   (b) it never carries `--no-verify` on an executable line (that flag is the
#       bypass §11.4.234(B) forbids, not the relocation);
#   (c) all five stage markers are present AND appear in the mandated ORDER.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_dedicated_hook_validation_script.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_HOOK_VALIDATION_SCRIPT  repo-relative path of the dedicated script
#                              (default: scripts/commit-push-all.sh)
#   CM_HOOK_VALIDATION_STAGES  space-separated stage markers, IN THE MANDATED
#                              ORDER (default: "sync commit validate push verify")
#   CM_HOOK_WIRING             auto|on|off — is an automatic git hook wired?
#                              (default auto: `core.hooksPath` non-empty). Only
#                              used to decide SKIP-vs-FAIL when the script is
#                              absent: with wiring, a missing script is half a
#                              mechanism and FAILs; without wiring, no mechanism
#                              exists at all and the gate SKIPs (§11.4.96).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` + one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (config unreadable) · 3 SKIP (no hook
#            wiring and no dedicated script — latent, never a PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only (stat / shebang read / `-n` parse into a throwaway copy in
#   ${TMPDIR}). The script is never executed.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   Proves the five stages are NAMED, in order, in a parseable executable script.
#   It does NOT prove each stage does its job when run: that is the script's own
#   test (§11.4.18/§11.4.224) and the reviewer's (§11.4.142). A stage label that
#   is echoed while the stage is empty is invisible to a text instrument — the
#   declared NOT-CHECKED gap.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, git (only for the CM_HOOK_WIRING=auto probe)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.234(A) (mandate) · §11.4.234(B)/(C) (sibling gates) · §11.4.67
#   (parseability) · §11.4.201 · §1.1 (paired test:
#   cm_dedicated_hook_validation_script_mutation_test.sh)
#   guide: docs/scripts/cm_dedicated_hook_validation_script.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE="CM-DEDICATED-HOOK-VALIDATION-SCRIPT"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1; anything else is
# IGNORED and the real default used (fail closed). REL/STAGES/WIRING choose which script is inspected, which stages must exist
# and whether an absent script is SKIP or FAIL — each is a verdict knob, never a passive hint.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
[ -d "$ROOT" ] || blind "root not found: $ROOT"

cm_gate_env_set REL CM_HOOK_VALIDATION_SCRIPT "scripts/commit-push-all.sh" value
cm_gate_env_set STAGES CM_HOOK_VALIDATION_STAGES "sync commit validate push verify" value
cm_gate_env_set WIRING CM_HOOK_WIRING "auto" value
[ -n "$STAGES" ] || blind "CM_HOOK_VALIDATION_STAGES is empty"

wired=0
case "$WIRING" in
    on)  wired=1 ;;
    off) wired=0 ;;
    auto)
        if [ -n "$(git -C "$ROOT" config --get core.hooksPath 2>/dev/null || true)" ]; then wired=1; fi ;;
    *) blind "CM_HOOK_WIRING must be auto|on|off, got: $WIRING" ;;
esac

f="$ROOT/$REL"
if [ ! -e "$f" ]; then
    if [ "$wired" -eq 1 ]; then
        echo "VERDICT: FAIL"
        echo "${GATE}: FAIL -- hooks are wired but the dedicated script is absent: $REL (§11.4.234(A) — validation has nowhere to relocate to)"
        exit 1
    fi
    echo "VERDICT: SKIP"
    echo "${GATE}: SKIP -- no automatic hook wiring and no dedicated script: the mechanism is absent, not proven absent-by-design (§11.4.96)"
    exit 3
fi
[ -f "$f" ] || { echo "VERDICT: FAIL"; echo "${GATE}: FAIL -- not a regular file: $REL"; exit 1; }

findings=0
bad() { echo "${GATE}: FAIL -- $*"; findings=$((findings+1)); }

[ -x "$f" ] || bad "$REL is not executable (a dedicated entrypoint nobody can run is not an entrypoint)"

# Parse under the interpreter the script ITSELF names (§11.4.67).
shebang=$(head -1 "$f")
case "$shebang" in
    *bash*) interp=bash ;;
    *sh)    interp=sh ;;
    *)      interp=bash ;;
esac
if ! command -v "$interp" >/dev/null 2>&1; then
    blind "interpreter '$interp' not available to parse $REL"
fi
if ! "$interp" -n "$f" 2>/dev/null; then
    bad "$REL does not parse under $interp -n (§11.4.67)"
fi

# --no-verify is the bypass the anchor forbids, never the relocation.
nv=$(grep -nE '(^|[^A-Za-z0-9_])--no-verify([^A-Za-z0-9_]|$)' "$f" | grep -vE '^[0-9]+:[[:space:]]*#' || true)
[ -n "$nv" ] && bad "$REL carries --no-verify on an executable line (§11.4.234(B))"

# Stage markers present, in the mandated order. Comment lines are documentation
# about a stage, not the stage; the marker must appear in executable text.
prev=0; idx=0
for stage in $STAGES; do
    idx=$((idx+1))
    ln=$(grep -nE "(^|[^A-Za-z0-9_.-])${stage}([^A-Za-z0-9_.-]|$)" "$f" \
         | grep -vE '^[0-9]+:[[:space:]]*#' | head -1 | cut -d: -f1)
    if [ -z "$ln" ]; then
        bad "stage marker '$stage' (position $idx of ${#STAGES} words) is absent from $REL's stage list"
        continue
    fi
    if [ "$ln" -le "$prev" ]; then
        bad "stage marker '$stage' appears at line $ln, at or before the previous stage at line $prev — the mandated order is: $STAGES"
    fi
    prev="$ln"
done

# CONTROL NEEDLE: the order instrument must SEE a marker, else "in order" is a
# blind verdict. Probe a marker that cannot be present in a conforming script.
probe=$(mktemp "${TMPDIR:-/tmp}/cm_dhvs.XXXXXX")
printf '# a comment only\nCM_NEEDLE_STAGE_PROBE() { :; }\n' > "$probe"
if ! grep -qE '(^|[^A-Za-z0-9_.-])CM_NEEDLE_STAGE_PROBE([^A-Za-z0-9_.-]|$)' "$probe"; then
    rm -f "$probe"; blind "control needle not seen: the stage-marker extractor is blind"
fi
rm -f "$probe"

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- $REL present, executable, parses under $interp, carries all 5 stages in order, no --no-verify"
exit 0
