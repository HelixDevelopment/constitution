#!/usr/bin/env bash
# scripts/custody/guards/con517_dryrun_id_dedup_unconfirmed_live.sh
#
# Purpose : LIVE regression guard for CON-517 — tag_and_release.sh --dry-run printed
#           `RESULT: OK dry-run` for a release whose GitHub repository-identity
#           de-duplication could not be confirmed (gh absent or not authenticated),
#           so a leg that the real run would skip or refuse showed only after the
#           tags were pushed (rehearsal B-M5). The fix makes an unconfirmed
#           de-duplication a would-gap: exit 5, `RESULT: GAPS`, and a
#           `WOULD-GAP ... ID-DEDUP-UNCONFIRMED` line. The defect is the DECISION of
#           a real bash process, so this guard runs the DEPLOYED script with a real
#           `gh` that is not authenticated (an empty GH_CONFIG_DIR, no token
#           variable) and reads its exit status and output.
#
#           Transport: the two push urls are `git@github.com:...` ssh urls whose
#           transport is a local script (GIT_SSH_COMMAND) that runs the requested
#           git-upload-pack / git-receive-pack against local bare repositories. It
#           stands in for the network only; git, the script and gh are real.
#
#           Observations:
#             C1  control: two local remotes, no github.com url: the dry run stays OK
#                 (rc 0, RESULT: OK) — the check does not apply, so a script that
#                 reports a gap for everything cannot pass (section 11.4.201(1))
#             C2  control: gh is really unauthenticated here (`gh auth status` != 0), or
#                 absent, so the id check cannot be completed — the precondition of D1
#                 is observed, not assumed
#             D1  two github.com push urls, de-duplication unconfirmed: rc 5,
#                 RESULT: GAPS, a WOULD-GAP line naming ID-DEDUP-UNCONFIRMED, and the
#                 push side itself readable (no PUSH-URL-UNREADABLE), so the gap comes
#                 from the id check alone (pre-fix: rc 0, RESULT: OK)
#             D0  determinism: D1 observed twice must agree (section 11.4.50)
#
# Usage   : con517_dryrun_id_dedup_unconfirmed_live.sh [--artifact <path>]
#           --artifact  the tag_and_release.sh under test. Default: the repository's
#                       scripts/release/tag_and_release.sh. The custody pair points
#                       this at the file the live target installed; the target
#                       mirrors scripts/release and config/forge beside it.
# Inputs  : the artifact and its siblings; git, gh (optional), bash, mktemp, sha256sum.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256, final VERDICT: line; no
#           temp path in a verdict line (byte-stable, 11.4.50).
# Exit    : 0 all observations passed | 1 an observation failed | 2 the artifact, git
#           or the delete helper is unusable, or gh is AUTHENTICATED on this host so
#           the unconfirmed-id precondition cannot be observed (never a PASS).
# Side-effects: one mktemp station of local repositories, removed on exit through
#           safe_rm_rf (11.4.287). No network command runs (dry run; local transport).
# Deps    : bash, git, mktemp, sha256sum, timeout; gh optional.
# Cross-refs: CON-517 (item); first fix 49d410e9 (`49d410e9^` is the pre-fix artifact);
#           tests/release/test_con446_516_517.sh cases D1-D2 (gate-logic, mirrored
#           here with a real gh); scripts/custody/probes/live_items.tsv;
#           docs/scripts/con517_dryrun_id_dedup_unconfirmed_live.md; 11.4.115(F),
#           11.4.289(D), 11.4.292, 11.4.201(1).
# Classification: universal (11.4.17) — artifact path is consumer DATA.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/release/tag_and_release.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,56p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')" "${4:-}"; fi; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con517-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
: "${STATION:?}"
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)
TAG=custody-v9.2

# gh is REAL here; the guard only makes it unauthenticated (no token variable, an empty config directory).
mkdir -p "$STATION/ghcfg"
unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN
export GH_CONFIG_DIR="$STATION/ghcfg" GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# C2 precondition: the id check cannot be completed on this host.
if command -v gh >/dev/null 2>&1; then
    # host-limit: 30 s cap on one real `gh auth status` read so a hung gh fails the guard, not the suite
    if timeout 30 gh auth status >/dev/null 2>&1; then
        echo "VERDICT: FAIL gh is authenticated even with an empty config directory, so the unconfirmed-id precondition cannot be observed"; exit 2
    fi
    ok "C2: control -- a real gh is not authenticated in the guard's environment, so the id de-duplication cannot be completed"
else
    ok "C2: control -- gh is absent, so the id de-duplication cannot be completed"
fi

# mk <name>: bare repos F, P, P2, r2 and a work repo whose HEAD is the release commit (as the gate-logic tests build it).
mk() {
    D="$STATION/$1"; mkdir -p "$D"
    for b in F P P2 r2; do "${G[@]}" init -q --bare "$D/$b.git"; done
    "${G[@]}" init -q "$D/w"; git -C "$D/w" config user.email t@t; git -C "$D/w" config user.name t
    ( cd "$D/w" && printf '# Changelog\n\n## Unreleased — base\n' >CHANGELOG.md && "${G[@]}" add CHANGELOG.md && "${G[@]}" commit -q -m base \
      && "${G[@]}" remote add r1 "$D/F.git" && "${G[@]}" remote add r2 "$D/r2.git" \
      && for b in F P P2; do "${G[@]}" push -q "$D/$b.git" HEAD:refs/heads/main; done && "${G[@]}" push -q r2 HEAD:refs/heads/main \
      && printf '# Changelog\n\n## %s — 2026-01-01 — PROVISIONAL pre-release\nNOTES-BODY\n\n## Unreleased — base\n' "$TAG" >CHANGELOG.md \
      && "${G[@]}" commit -q -am release )
    REL="$(git -C "$D/w" rev-parse HEAD)"
}
run_dry() { # the DEPLOYED script, --dry-run; sets RC and OUT
    # host-limit: per-command wall-clock cap of 180 s on this one fixture invocation so a hang fails the guard, not the suite
    OUT="$(cd "$D/w" && GIT_SSH_COMMAND="${SSHCMD:-false}" timeout 180 bash "$ARTIFACT" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"
    RC=$?
}
last_word() { printf '%s\n' "$OUT" | tail -n 1 | cut -d' ' -f1-2; }

# C1 control: no github.com url at all.
mk c1; git -C "$D/w" remote set-url --push r1 "$D/P.git"; SSHCMD=false run_dry
chk "C1: control -- local remotes, no github.com url: the dry run stays OK (rc 0)" "$RC" 0 "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
chk "C1: control -- its last line is RESULT: OK" "$(last_word)" "RESULT: OK"

# D1: two github.com push urls served by a local ssh transport.
d1() {
    mk "$1"; mkdir -p "$D/gh/acc"; ln -s "$D/P.git" "$D/gh/acc/one.git"; ln -s "$D/P2.git" "$D/gh/acc/two.git"
    printf '#!/bin/sh\nfor a; do last=$a; done\ncd %s && exec sh -c "$last"\n' "$D/gh" >"$D/fakessh"; chmod +x "$D/fakessh"
    git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/two.git'
    SSHCMD="$D/fakessh" run_dry
}
d1 d1
chk "D1: two github.com push urls, id de-duplication unconfirmed: the dry run is a gap (rc 5) -- pre-fix it printed OK" "$RC" 5 "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
chk "D1: its last line is RESULT: GAPS" "$(last_word)" "RESULT: GAPS"
case "$OUT" in *"WOULD-GAP"*"ID-DEDUP-UNCONFIRMED"*) ok "D1: a would-gap line names the unconfirmed de-duplication" ;; *) bad "D1: no would-gap line names ID-DEDUP-UNCONFIRMED" "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)" ;; esac
case "$OUT" in *PUSH-URL-UNREADABLE*) bad "D1: the push side was unreadable, so the gap is not attributable to the id check" "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)" ;; *) ok "D1: the push side is readable, so the gap comes from the id check alone" ;; esac
D1_RC=$RC
# D0 determinism.
d1 d1b
if [ "$RC" = "$D1_RC" ]; then ok "D0: the D1 observation is repeatable (rc ${RC})"; else bad "D0: the D1 observation is not repeatable (rc ${D1_RC} then ${RC})"; fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed tag_and_release.sh --dry-run observed through a real bash process)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
