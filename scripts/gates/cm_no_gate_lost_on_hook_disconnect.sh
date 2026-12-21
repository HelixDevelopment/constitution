#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_gate_lost_on_hook_disconnect.sh — CM-NO-GATE-LOST-ON-HOOK-DISCONNECT
# gate (§11.4.234(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.234(B) permits disconnecting a blocking automatic git hook; clause (C)
# forbids the silent consequence: "Dropping a check silently because the hook no
# longer fires is a §11.4 PASS-bluff at the process layer ('the gate still
# exists' while nothing invokes it); the script's stage list MUST name every
# check it runs and every check it defers, with the deferral target recorded."
#
# This gate asserts that CONDITION: every check the PRESERVED hook invoked is
#   (a) also invoked by the dedicated script (§11.4.234(A)), OR
#   (b) named on an explicit deferral record inside that script that NAMES ITS
#       TARGET (`DEFERRED: <check> -> <tag gate | scheduled run | …>`).
# A check in neither place is a LOST gate and FAILs, named.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_no_gate_lost_on_hook_disconnect.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_PRESERVED_HOOK          repo-relative path of the preserved hook whose
#                              checks must survive
#                              (default: scripts/hooks/pre-push)
#   CM_HOOK_VALIDATION_SCRIPT  repo-relative path of the dedicated script
#                              (default: scripts/commit-push-all.sh)
#   CM_DEFERRAL_MARKER         the deferral-record marker the script must use
#                              (default: DEFERRED:)
#   All three select WHAT is compared, so each is verdict-affecting and is a
#   TEST SEAM only: a value is honoured only under HELIX_TEST_MODE=1
#   (scripts/lib/gate_env_override.sh); with the switch off the defaults above
#   are used and the ambient value is ignored with a stderr note (§11.4.201(6)).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` + one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (hook unreadable / needle blind) ·
#            3 SKIP (no preserved hook in this tree — latent binding, never a
#            PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only (grep over two files plus an in-memory needle probe).
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   Reads CHECK IDENTITIES a hook names — repo-relative `.sh`/`.py` script
#   references and `CM-…` ids. A check invoked only through an opaque command
#   (an inline `cmake --build`, a function defined in a sourced library) is
#   invisible to a text instrument: the declared NOT-CHECKED gap. It also cannot
#   prove the deferred target actually runs the check — presence of a NAMED
#   target is what the anchor requires, and truth of that target stays review.
#   Declared boundaries of the TEXT match (review gm_s3 F3/F4; both are decisions,
#   not accidents): (1) an echo, printf or heredoc carrier that merely MENTIONS a
#   script path (`echo "skipping $ROOT/scripts/gates/x.sh"`) counts as kept, as a
#   mention is indistinguishable from a run without parsing shell. (2) `..` segments
#   are NOT folded: `"$ROOT"/other/../scripts/gates/x.sh` is reported LOST
#   although it names the same file; this errs on the refusing side, and the fix is
#   to write the plain path. `./` segments after a root form ARE folded
#   (`"$ROOT"/./scripts/gates/x.sh` is kept).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.234(C) (mandate) · §11.4.234(A) (the destination script) ·
#   §11.4.234(B) (the disconnect) · §11.4.201 (control needles) · §11.4.96
#   (latent binding) · §1.1 (paired test:
#   cm_no_gate_lost_on_hook_disconnect_mutation_test.sh)
#   guide: docs/scripts/cm_no_gate_lost_on_hook_disconnect.md
# Classification: universal (§11.4.17).
set -uo pipefail
export LC_ALL=C   # every text match of this gate is by bytes: no locale may change what a name or a path boundary is (review gm_s2 R5, the G4 class)

GATE="CM-NO-GATE-LOST-ON-HOOK-DISCONNECT"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,56p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
[ -d "$ROOT" ] || blind "root not found: $ROOT"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set HOOK_REL CM_PRESERVED_HOOK scripts/hooks/pre-push value
cm_gate_env_set SCRIPT_REL CM_HOOK_VALIDATION_SCRIPT scripts/commit-push-all.sh value
cm_gate_env_set MARKER CM_DEFERRAL_MARKER 'DEFERRED:' value
[ -n "$MARKER" ] || blind "CM_DEFERRAL_MARKER is empty"

hook="$ROOT/$HOOK_REL"
script="$ROOT/$SCRIPT_REL"

# CONTROL NEEDLE, run BEFORE any verdict: the check-extractor must SEE a check
# on a synthetic hook, so an empty result later is evidence, not blindness.
needle=$(mktemp "${TMPDIR:-/tmp}/cm_ngl.XXXXXX")
cat > "$needle" <<'NEEDLE'
#!/bin/sh
bash scripts/gates/CM_NEEDLE_PROBE.sh
NEEDLE
# A CM- name ends on both sides where scripts/lib/gate_name_boundary.sh says it does (also after a printf escape):
# `CM-AB-LONG`, `CM-AB_v2`, `PRE-CM-AB` are not CM-AB. Written out so a lone copy of this gate still works;
# scripts/fastcycle/tests/test_gate_token_boundary.sh compares the behaviour with the library.
NAME_CLASS='A-Za-z0-9_-'
# A path written behind the repository root in the stage script or the hook (`"$ROOT/scripts/x.sh"`, `${ROOT}/scripts/x.sh`,
# `"$(git rev-parse --show-toplevel)/scripts/x.sh"`, `$(pwd)/scripts/x.sh`) names the SAME repo-relative check as `scripts/x.sh`
# (review gm_s1 G2: 510 tracked scripts of the reference tree use `"$ROOT/scripts/..."`). Any variable is taken to be the root:
# a text instrument cannot tell `$ROOT` from `$HOME` (declared boundary); a LITERAL directory before the path
# (`constitution/scripts/x.sh`, `~/scripts/x.sh`) is another file and stays a different check.
ROOT_PREFIX_SED='s#\$\{[A-Za-z_][A-Za-z0-9_]*\}"?/##g; s#\$[A-Za-z_][A-Za-z0-9_]*"?/##g; s#\$\(git rev-parse --show-toplevel\)"?/##g; s#\$\(pwd\)"?/##g'
# A comment is not an invocation (§11.4.201(7)(a) thing-vs-carrier): a whole-line `# ...` AND a trailing ` # ...` are
# removed before any check is read or looked up (review gm_s2 R6, L8/L25/L32/X6). A `#` starts a comment only at a line
# start or after white space, outside quotes (so `$#`, `${#x}`, `'#'` and `"a #b"` stay code); quote state is per line.
strip_comments() {  # strip_comments <file>
    LC_ALL=C awk '{
        out = ""; q = ""; n = length($0)
        for (i = 1; i <= n; i++) {
            c = substr($0, i, 1)
            if (c == "\\" && q != "\047") { out = out c substr($0, i + 1, 1); i++; continue }
            if (q == "") {
                if (c == "\047" || c == "\"") q = c
                else if (c == "#" && (i == 1 || substr($0, i - 1, 1) ~ /[ \t]/)) break
            } else if (c == q) q = ""
            out = out c
        }
        print out
    }' "$1" 2>/dev/null
}
extract() {  # extract <file> -> one check token per line, sorted unique
    local code
    # `./x.sh` is `x.sh` (same file); `../x.sh` is NOT (outside the root): only the `./` forms are folded (review gm_s2 X2)
    code="$(strip_comments "$1" | sed -E "$ROOT_PREFIX_SED" | sed -E 's#(^|[^A-Za-z0-9_./-])(\./)+#\1#g')"
    {
        printf '%s\n' "$code" | LC_ALL=C grep -oE '[A-Za-z0-9_.][A-Za-z0-9_./-]*\.(sh|py)'
        printf '%s\n' "$code" | LC_ALL=C grep -oE "(\\\\[nrt])?[$NAME_CLASS]+" | sed -E 's/^\\[nrt]//' | grep -xE 'CM-[A-Z0-9][A-Z0-9-]*'
        true   # an empty half is not a failure (pipefail)
    } | sort -u
}
names() {  # names <check> : filter stdin to the lines that name exactly this check
    case "$1" in
        CM-*[!A-Z0-9-]*) grep -F -- "$1" ;;
        CM-*) LC_ALL=C grep -E -- "(^|[^$NAME_CLASS]|\\\\[nrt])$1([^$NAME_CLASS]|\$)" ;;
        *.sh|*.py)
            # a script path is matched as a PATH TOKEN (round 7, review r6 N4): `check.sh` is not `check.sh.disabled`,
            # `scripts/gates/check.sh` is not `constitution/scripts/gates/check.sh`, `run_tests.sh` is not `pre_run_tests.sh`.
            # Left: start, a char outside [A-Za-z0-9_./-], `./`, or a quote/brace/variable before `/` (`"$R"/x.sh`, `${R}/x.sh`),
            # each of those root forms also followed by any number of `./` (`"$R"/./x.sh`, review gm_s3 F3); a bare `/` before
            # `./` is NOT a left context (`other/./x.sh` is another file).
            # Right: end, a char outside [A-Za-z0-9_.-], or a `.` that does not start an extension (`x.sh.` in prose).
            local re
            re="$(printf '%s' "$1" | sed -E 's/[][\\.^$*+?(){}|/]/\\&/g')"
            LC_ALL=C grep -E -- "(^|[^A-Za-z0-9_./-]|^\\./|[^.A-Za-z0-9_/-]\\./|[}\"'][/](\\./)*|\\\$[A-Za-z_][A-Za-z0-9_]*[/](\\./)*|show-toplevel\\)\"?[/](\\./)*|\\\$\\(pwd\\)\"?[/](\\./)*)${re}(\$|[^A-Za-z0-9_.-]|\\.([^A-Za-z0-9_]|\$))" ;;
        *) grep -F -- "$1" ;;
    esac
}
if ! extract "$needle" | grep -qx 'scripts/gates/CM_NEEDLE_PROBE.sh'; then
    rm -f "$needle"; blind "control needle not seen: the check extractor is blind"
fi
rm -f "$needle"

if [ ! -f "$hook" ]; then
    echo "VERDICT: SKIP"
    echo "${GATE}: SKIP -- no preserved hook in this tree ($HOOK_REL): nothing was disconnected here, so nothing can be proven lost (§11.4.96 latent binding)"
    exit 3
fi

if [ ! -f "$script" ]; then
    echo "VERDICT: FAIL"
    echo "${GATE}: FAIL -- checks cannot be relocated: the dedicated script $SCRIPT_REL is absent while the hook $HOOK_REL is preserved (§11.4.234(A)/(C))"
    exit 1
fi

checks=$(extract "$hook")
if [ -z "$checks" ]; then
    echo "VERDICT: PASS"
    echo "${GATE}: PASS -- the preserved hook names no check identity (needle-certified extractor); nothing can have been lost"
    exit 0
fi

findings=0
total=0
while IFS= read -r chk; do
    [ -n "$chk" ] || continue
    total=$((total+1))
    # (a) the script RUNS it — a raw substring hit anywhere would let a comment
    #     that merely MENTIONS the check satisfy the relocation (§11.4.201(7)(a)
    #     thing-vs-carrier), so only non-comment lines count here.
    if strip_comments "$script" | names "$chk" >/dev/null; then continue; fi
    # (b) a deferral record names it AND its target (a non-empty right side).
    if grep -F -- "$MARKER" "$script" | names "$chk" \
         | grep -qE -- "->[[:space:]]*[^[:space:]]"; then
        continue
    fi
    echo "${GATE}: FAIL -- LOST check: '$chk' is invoked by $HOOK_REL but neither run by $SCRIPT_REL nor deferred with a recorded target (§11.4.234(C))"
    findings=$((findings+1))
done <<< "$checks"

if [ "$findings" -gt 0 ]; then
    echo "VERDICT: FAIL"
    echo "${GATE}: $findings of $total check(s) invoked by $HOOK_REL survive in neither the script stage list nor a deferral record"
    exit 1
fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- all $total check(s) named by $HOOK_REL are run by $SCRIPT_REL or deferred with a recorded target"
exit 0
