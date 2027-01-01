#!/usr/bin/env bash
# scripts/custody/guards/con516_pushurl_readback_live.sh
#
# Purpose : LIVE regression guard for CON-516 — tag_and_release.sh verified a push
#           with `git ls-remote <remote>`, which reads the remote's FETCH url,
#           while `git push <remote>` writes to its PUSH url(s); a remote whose
#           two urls differ was therefore verified against another server
#           (rehearsal B-M3). The fix reads every push url back by the url itself.
#           The defect is the DECISION of a real bash process driving real git
#           over real local bare repositories, so this guard runs the DEPLOYED
#           script (a real, non-dry run; no network: every url is a local path)
#           and reads its exit status, its output and the resulting repository state.
#
#           Observations (remote r1 has fetch url F and push url P, two bare repos):
#             C1  control: fetch and push url are the same repository -> rc 0 and the
#                 tag lands (the accept direction; a script that refuses everything
#                 cannot pass this guard)
#             R1  the fetch side is a LAGGING mirror, the push url accepts: the read-back
#                 must follow the push url -> rc 0, tag on P, F untouched
#                 (pre-fix: the push succeeds, the read-back looks at F, rc 1)
#             R2  the fetch side already shows main and the tag, the PUSH url refuses
#                 main: the release must FAIL (rc 1), must not report r1 "already OK",
#                 and P must hold no tag (pre-fix: r1 reads as already OK from F, rc 0)
#             D0  determinism: R2 observed twice must agree (section 11.4.50)
#
# Usage   : con516_pushurl_readback_live.sh [--artifact <path>]
#           --artifact  the tag_and_release.sh under test. Default: the repository's
#                       scripts/release/tag_and_release.sh. The custody pair points
#                       this at the file the live target installed; the target
#                       mirrors scripts/release and config/forge beside it.
# Inputs  : the artifact and its siblings; git, bash, mktemp, sha256sum.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256, final VERDICT: line; no
#           temp path in a verdict line (byte-stable, 11.4.50).
# Exit    : 0 all observations passed | 1 an observation failed | 2 the artifact, git
#           or the delete helper is unusable (never a PASS).
# Side-effects: one mktemp station of local repositories, removed on exit through
#           safe_rm_rf (11.4.287). No network command runs: GIT_SSH_COMMAND=false.
# Deps    : bash, git, mktemp, sha256sum, timeout.
# Cross-refs: CON-516 (item); first fix 49d410e9 (`49d410e9^` is the pre-fix artifact);
#           tests/release/test_con446_516_517.sh cases P1-P3 (gate-logic, mirrored
#           here through a real run); scripts/custody/probes/live_items.tsv;
#           docs/scripts/con516_pushurl_readback_live.md; 11.4.115(F), 11.4.289(D),
#           11.4.292, 11.4.299, 11.4.201(1).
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
        -h|--help)    sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con516-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
: "${STATION:?}"
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)
TAG=custody-v9.1

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# mk <name>: bare repos F (fetch side) and P (push side) and a work repo whose HEAD is the release commit.
mk() {
    D="$STATION/$1"; mkdir -p "$D"
    for b in F P; do "${G[@]}" init -q --bare "$D/$b.git"; done
    "${G[@]}" init -q "$D/w"; git -C "$D/w" config user.email t@t; git -C "$D/w" config user.name t
    ( cd "$D/w" && printf '# Changelog\n\n## Unreleased — base\n' >CHANGELOG.md && "${G[@]}" add CHANGELOG.md && "${G[@]}" commit -q -m base \
      && "${G[@]}" remote add r1 "$D/F.git" && for b in F P; do "${G[@]}" push -q "$D/$b.git" HEAD:refs/heads/main; done \
      && printf '# Changelog\n\n## %s — 2026-01-01 — PROVISIONAL pre-release\nNOTES-BODY\n\n## Unreleased — base\n' "$TAG" >CHANGELOG.md \
      && "${G[@]}" commit -q -am release )
    REL="$(git -C "$D/w" rev-parse HEAD)"
}
run() { # the DEPLOYED script, a real run, no network; sets RC and OUT
    # host-limit: per-command wall-clock cap of 180 s on this one fixture invocation so a hang fails the guard, not the suite
    OUT="$(cd "$D/w" && GIT_SSH_COMMAND=false timeout 180 bash "$ARTIFACT" --tag "$TAG" --sha "$REL" --remotes r1 --no-badge-check 2>&1)"
    RC=$?
}
rtag() { git --git-dir="$D/$1.git" rev-parse -q --verify "refs/tags/$TAG^{commit}" 2>/dev/null || echo -; }
# refuse_main <name>: the push repository refuses updates of main (a real update hook).
refuse_main() {
    printf '#!/bin/sh\n[ "$1" = refs/heads/main ] && { echo rejected >&2; exit 1; }\nexit 0\n' >"$D/P.git/hooks/update"; chmod +x "$D/P.git/hooks/update"
}
# fetch_shows_done: the fetch repository already holds main at the release and the tag.
fetch_shows_done() {
    ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m t "$REL" && "${G[@]}" push -q "$D/F.git" "$REL:refs/heads/main" "refs/tags/$TAG" )
}

# C1 control: one url both ways.
mk c1; git -C "$D/w" remote set-url --push r1 "$D/F.git"; run
chk "C1: control -- fetch and push url are one repository: the release completes (rc 0)" "$RC" 0 "the accept direction is blind: $(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
chk "C1: control -- the tag landed on the repository" "$([ "$(rtag F)" = "$REL" ] && echo yes || echo no)" yes
# R1 lagging fetch mirror, accepting push url.
mk r1; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run
chk "R1: the push url accepted, the fetch url lags: the read-back follows the push url (rc 0) -- pre-fix read F and failed" "$RC" 0 "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
chk "R1: the tag landed on the PUSH repository" "$([ "$(rtag P)" = "$REL" ] && echo yes || echo no)" yes
chk "R1: the fetch repository was left untouched" "$(rtag F)" -
# R2 fetch shows done, push url refuses main.
mk r2; fetch_shows_done; refuse_main; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run
chk "R2: the push url refused main while the fetch url looks done: the release FAILS (rc 1) -- pre-fix read F and reported success" "$RC" 1 "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-300)"
case "$OUT" in *"PUSH r1 already OK"*) bad "R2: r1 was reported already OK from the fetch url" "$(printf '%s' "$OUT" | tr '\n' ' ' | cut -c1-200)" ;; *) ok "R2: r1 is not reported already OK from the fetch url" ;; esac
chk "R2: the push repository holds no tag" "$(rtag P)" -
R2_RC=$RC
# D0 determinism.
mk r2b; fetch_shows_done; refuse_main; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run
if [ "$RC" = "$R2_RC" ]; then ok "D0: the R2 observation is repeatable (rc ${RC})"; else bad "D0: the R2 observation is not repeatable (rc ${R2_RC} then ${RC})"; fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; deployed tag_and_release.sh observed through a real bash process over real git repositories)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
