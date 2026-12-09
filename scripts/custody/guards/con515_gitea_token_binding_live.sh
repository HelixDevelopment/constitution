#!/usr/bin/env bash
# scripts/custody/guards/con515_gitea_token_binding_live.sh
#
# Purpose : LIVE regression guard for CON-515 — the gitea leg of
#           tag_and_release.sh passed no --token-var to the publisher, so the
#           M3W token was exported to it unconditionally and sent to WHATEVER
#           https host a gitea spec named, codeberg.org included. The defect is a
#           property of a REAL bash process's argument decision, so this guard
#           OBSERVES that decision: it runs the DEPLOYED script with a gitea spec
#           and reads the process's own exit status and diagnostics. The token
#           value under observation is a sentinel this guard sets itself, and the
#           guard asserts the sentinel never reaches any output.
#
#           The four observations, in the order the script makes them:
#             * a spec naming no token variable must be refused as malformed
#               (the fifth field is REQUIRED after the fix);
#             * a spec naming a token variable the binding table lists for that
#               host must be ACCEPTED (the false-positive direction: a fix that
#               refused every gitea spec would be useless);
#             * a spec naming a token variable the table does NOT list for that
#               host must be refused BEFORE anything is fetched or written, with
#               the binding table named in the diagnostic — this is the security
#               property the item is about;
#             * the token value must appear in no output.
#
# Usage   : con515_gitea_token_binding_live.sh [--artifact <path>]
#           --artifact   the tag_and_release.sh under test. Default: the
#                        repository's own scripts/release/tag_and_release.sh. The
#                        CON-515 custody pair points this at the file the live
#                        deployment target has installed, so the guard runs the
#                        DEPLOYED bytes, not the working tree.
#
# Inputs  : the artifact file; the binding table the artifact reads at
#           `../../config/forge/hosts.tsv` relative to scripts/release (the guard
#           refuses when it is absent, because the check cannot be observed
#           without it); bash; git; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent, the binding table
#           is absent, the station sits inside a git repository so the run would
#           not stop at the point this guard observes, or the sanctioned delete
#           helper cannot load) — a refusal, never a PASS.
# Side-effects: one mktemp station used as the working directory of each run
#           (so the run aborts at its own "not inside a git repository" check
#           rather than touching a real repository), removed on exit through
#           `safe_rm_rf` (§11.4.287: no unguarded recursive delete). Every run is
#           `--dry-run` and stops before any network command.
# Deps    : bash, git, mktemp, sha256sum, grep.
# Cross-refs: CON-515 (rehearsal B-M2 of the v73.4 dry run; the fix landed in
#           85f4e880, so `85f4e880^` is the artifact the guard never passed);
#           rc_gitea_binding in scripts/release/redact_cut.sh and the table
#           config/forge/hosts.tsv; the item's own regression tests
#           tests/release/test_tag_and_release.sh and
#           tests/release/test_publish_gitea.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); docs/scripts/con515_gitea_token_binding_live.md
#           (the §11.4.18 guide); §11.4.115(F) (machine-written verdicts),
#           §11.4.50 (determinism), §11.4.289(D) (live target identity),
#           §11.4.292 (reproduce live first), §11.4.10 (a credential value is
#           never printed), §11.4.201(1) (the accept-direction needle).
# Classification: universal (§11.4.17) — the artifact path and the two host /
#           variable pairs are consumer DATA; nothing project-specific is baked
#           into the mechanism beyond the defaults those parameters override.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/release/tag_and_release.sh}"

# The two pairs the observation needs, as DATA: a host the binding table lists,
# a token variable that table binds to it, and a token variable it does not.
BOUND_HOST="${CON515_BOUND_HOST:-https://codeberg.org}"
BOUND_VAR="${CON515_BOUND_VAR:-CODEBERG_TOKEN}"
UNBOUND_VAR="${CON515_UNBOUND_VAR:-M3W_GITEA_TOKEN}"
OWNER_REPO="${CON515_OWNER_REPO:-OWNER/REPO}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing"; exit 2; }

# The binding table the artifact reads (`../../config/forge/hosts.tsv` relative to
# its own directory). Without it the artifact cannot make the binding decision at
# all, so an absent table is a refusal, never a PASS.
TABLE="${ARTIFACT%/scripts/release/*}/config/forge/hosts.tsv"
case "$ARTIFACT" in
    */scripts/release/*) ;;
    *) TABLE="" ;;
esac
[ -n "$TABLE" ] && [ -f "$TABLE" ] && [ -r "$TABLE" ] || {
    echo "VERDICT: FAIL the binding table beside the artifact is absent or unreadable: ${TABLE:-<the artifact is not under scripts/release/>}"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con515-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT

# ── N0: the station must not sit inside a git repository ────────────────────
# Every run below ends at the artifact's own "not inside a git repository" abort,
# which is what makes "the arguments were accepted" observable without a network
# command. Inside a repository the run would go further and the observation would
# change meaning, so the precondition is ASSERTED rather than assumed.
if git -C "$STATION" rev-parse --git-dir >/dev/null 2>&1; then
    echo "VERDICT: FAIL the station sits inside a git repository, so the run would not stop at the point this guard observes: $STATION"
    exit 2
fi
ok "N0: the station is outside any git repository, so an accepted spec stops at the artifact's own abort"

# The sentinel is a value shaped like a credential so the redaction paths are
# exercised; it is a constant, it is compared, and it is never derived from the
# environment (§11.4.10: this guard handles a VALUE only to prove it stays out of
# every output, and it holds no real credential).
TOKEN_SENTINEL="custody-sentinel-m3w-token-value"

# A 40-digit hexadecimal id: the artifact only needs `--sha` to be well formed at
# the argument stage, and no run reaches the git lookups that would need it real.
SHA40="0123456789abcdef0123456789abcdef01234567"

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"
printf 'BINDING_TABLE_SHA256: %s\n' "$(sha256sum "$TABLE" 2>/dev/null | cut -d' ' -f1)"

# run SPEC: run the DEPLOYED script from the station with SPEC as the one release
# spec, the sentinel in the unbound variable's place, and --dry-run. Sets RC to
# the exit status and OUT to everything the process printed.
run() {
    OUT="$( cd "$STATION" && M3W_GITEA_TOKEN="$TOKEN_SENTINEL" \
        timeout 120 bash "$ARTIFACT" \
            --tag v0.0.0-custody --sha "$SHA40" --remotes origin \
            --release "$1" --dry-run 2>&1 )"
    RC=$?
}

# ── N1: the accept-direction needle ─────────────────────────────────────────
# A GitHub spec is accepted by the pre-fix and the fixed script alike, so it
# proves the instrument can SEE "arguments accepted, the run began" — without it
# every later refusal could be an artefact of the fixture.
run "github:origin:${OWNER_REPO}"
case "$OUT" in
    *"start tag="*) ok "N1: control needle -- an accepted spec reaches the artifact's run phase (its own start banner is printed)" ;;
    *) bad "N1: an accepted GitHub spec did not reach the run phase (rc ${RC}: ${OUT//$'\n'/ })" \
            "the accept direction is blind, so the later verdicts would mean nothing" ;;
esac

# ── N2: a gitea spec with no token variable is malformed after the fix ──────
# The fifth field is the whole point: a spec that names no variable gives the
# publisher nothing to bind, which is exactly how the token used to fall through
# to the M3W default.
run "gitea:origin:${BOUND_HOST}:${OWNER_REPO}"
if [ "$RC" -eq 2 ] && case "$OUT" in *"bad --release spec"*) : ;; *) false ;; esac \
    && case "$OUT" in *TOKEN_VAR*) : ;; *) false ;; esac; then
    ok "N2: a gitea spec that names no token variable is refused as malformed (rc 2, the required field is named)"
else
    bad "N2: a gitea spec naming no token variable was not refused as malformed (rc ${RC}) -- the spec grammar still admits it (the CON-515 defect surface)" \
        "${OUT//$'\n'/ }"
fi

# ── N3: a BOUND variable is accepted (the false-positive direction) ─────────
# Without this line a guard would pass for a script that simply refused every
# gitea spec — the §11.4.201(1) false-positive refusal this fix must not create.
run "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${BOUND_VAR}"
case "$OUT" in
    *"bad --release spec"*|*"is not bound to"*)
        bad "N3: a gitea spec naming a variable the binding table lists for that host was REFUSED (rc ${RC}) -- a working configuration is now unusable" \
            "${OUT//$'\n'/ }" ;;
    *"start tag="*) ok "N3: a gitea spec naming a table-bound token variable is accepted and reaches the run phase" ;;
    *) bad "N3: the table-bound spec reached neither the run phase nor a refusal (rc ${RC}: ${OUT//$'\n'/ })" ;;
esac

# ── N4: the security property — an unbound pair is refused before any run ───
# This is the defect: the M3W token must never be offered to a host the table
# does not bind it to. The refusal must NAME the binding table, which is what
# distinguishes "the pair was checked" from "the spec was rejected as nonsense".
run "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${UNBOUND_VAR}"
if [ "$RC" -eq 2 ] && case "$OUT" in *"config/forge/hosts.tsv"*) : ;; *) false ;; esac; then
    ok "N4: an unbound (host, token variable) pair is refused before any fetch or write, with the binding table named"
else
    bad "N4: the unbound pair ${UNBOUND_VAR} -> ${BOUND_HOST} was not refused by the binding check (rc ${RC}) -- the token variable is not bound to its host (the CON-515 defect)" \
        "${OUT//$'\n'/ }"
fi
case "$OUT" in
    *"start tag="*) bad "N4b: the unbound pair reached the run phase -- the token could be offered to ${BOUND_HOST}" ;;
    *) ok "N4b: the unbound pair never reaches the run phase (no start banner)" ;;
esac

# ── N5: the token value appears in no output (§11.4.10) ─────────────────────
# Re-run every spec and scan the collected text: a guard that printed the value
# while proving it is otherwise safe would be the leak it is testing for.
LEAK=""
for spec in "github:origin:${OWNER_REPO}" \
            "gitea:origin:${BOUND_HOST}:${OWNER_REPO}" \
            "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${BOUND_VAR}" \
            "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${UNBOUND_VAR}"; do
    run "$spec"
    case "$OUT" in *"$TOKEN_SENTINEL"*) LEAK="$spec" ;; esac
done
if [ -z "$LEAK" ]; then
    ok "N5: the token value appears in no output of any run"
else
    bad "N5: the token value was printed by the run of $LEAK" "the value is a sentinel, but the leak is the same shape as a real one"
fi

# ── N6: determinism — the same live observation twice must agree ────────────
run "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${UNBOUND_VAR}"; rc_a=$RC
run "gitea:origin:${BOUND_HOST}:${OWNER_REPO}:${UNBOUND_VAR}"; rc_b=$RC
if [ "$rc_a" -eq "$rc_b" ]; then
    ok "N6: the live observation is repeatable (rc ${rc_b} both times)"
else
    bad "N6: the live observation is not repeatable (rc ${rc_a} then ${rc_b})"
fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed tag_and_release.sh observed through a real bash process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
