#!/usr/bin/env bash
# tests/release/test_tag_and_release.sh — hermetic test of scripts/release/tag_and_release.sh.
#
# Class (§11.4.289(C)): the git side is REAL (real git, real bare repositories on the local file
# system as remotes, real pre-receive hooks); the gh and glab command-line tools are UNIT-CLASS
# test doubles on PATH that record their arguments. The run proves the script's logic (ordering,
# atomic push, per-remote OK gate, resume, exit status); it is NOT live proof against any hosting
# platform.
#
# Usage: bash tests/release/test_tag_and_release.sh        (TAR_SCRIPT=<path> tests another copy)
# Exit 0 when every case passes, 1 when a case failed, 77 when a case was SKIPPED (suite_exit of
# tests/release/env_allow.sh; RELEASE_TESTS_ALLOW_SKIP=1 makes a skip exit 0). Prints "RESULT: pass=N fail=M".
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# round 6 (K3): the release scripts pass an allow-listed environment to their children; the state-file
# variables of the test doubles are added to that list here (rc_env_lockdown refuses credential-like names).
# Round 11: RELEASE_ENV_KEEP reaches LOCAL children only (the gitea publisher double here); git, gh, glab and
# timeout run through rc_net, whose environment is the fixed network allow-list. Their doubles therefore read
# their state from the file $W/.stubenv (written by mk for each scenario, a default per name that an exported
# value of a local child overrides), never only from their environment.
export RELEASE_ENV_KEEP="STUB_LOG STUB_STATE GITEA_MODE READY SEEN"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
S="${TAR_SCRIPT:-$ROOT/scripts/release/tag_and_release.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
. "$HERE/env_allow.sh"   # round 7: the allow-list, the dirty environment and the SIGHUP detector of the L1 L2 L4 cases
skipped=0; skp(){ skipped=$((skipped+1)); echo "SKIP $*"; }
HUPWHY="SIGHUP is ignored in this process (nohup or an ignoring parent): bash cannot trap a signal that was ignored when it started, so the case would test the caller's signal state, not the script (round 7, L4)"
case "$(hup_control)" in ok) ok "L4 the SIGHUP detector sees an ignored and a not ignored SIGHUP (control needles)" ;;
  ok-positive-only) ok "L4 the SIGHUP detector sees an ignored SIGHUP (control needle; the negative needle cannot run: SIGHUP is ignored here)" ;;
  *) bad "L4 the SIGHUP detector is blind: $(hup_control)" ;; esac
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/tar_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM   # round 7 (L5): a signal ends the suite (the EXIT trap cleans up); a handler that returns would let the suite run on
TAG=fixture-v9.1
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)

# ---- test doubles for gh / glab (UNIT-CLASS, record every call) ----
mkdir -p "$W/bin"
cat >"$W/bin/gh" <<'SH'
#!/bin/sh
[ -r "${0%/*}/../.stubenv" ] && . "${0%/*}/../.stubenv"
echo "gh $*" >>"$STUB_LOG"
case "$1 $2" in
  "auth status") echo "Logged in to github.com, Token: gho_ZZSTUBGHTOKEN"; echo "Token: gho_ZZSTUBGHTOKEN" >&2   # RH10: never shown
                 [ "${GH_AUTH:-ok}" = fail ] && exit 1; exit 0 ;;
  "api repos/acc/one"|"api repos/acc/alias") echo 42; exit 0 ;;
  "api repos/acc/two") echo 43; exit 0 ;;
  "api repos/acc/evil") echo "ZZGHID https://u:ZZGHPW@h/x"; exit 0 ;;
  "api "*) exit 1 ;;
  "release view") grep -qx "ghrel $5" "$STUB_STATE" 2>/dev/null && exit 0; exit 1 ;;
  "release create") p=""; r=""; for a in "$@"; do [ "$p" = "-R" ] && r=$a; p=$a; done
                    echo "ghrel $r" >>"$STUB_STATE"; exit 0 ;;
esac
exit 0
SH
# The glab double (CON-416): "release create" also records the name, the first line of the notes file and
# the --released-at value; "api" answers a release read-back built from that record (jq -n). GLAPI_MODE in .stubenv
# chooses an answer: normal (default), fail (exit 1), hang (sleeps past RELEASE_NET_TIMEOUT), junk (not JSON),
# strip-name, strip-desc, upcoming-false, wrong-date, inject-date; GLAB_AUTH=fail makes "auth status" fail.
cat >"$W/bin/glab" <<'SH'
#!/bin/sh
[ -r "${0%/*}/../.stubenv" ] && . "${0%/*}/../.stubenv"
echo "glab $*" >>"$STUB_LOG"
case "$1 $2" in
  "auth status") echo "Token: glpat-ZZSTUBGLTOKEN"; echo "Token: glpat-ZZSTUBGLTOKEN" >&2   # RH10: never shown
                 [ "${GLAB_AUTH:-ok}" = fail ] && exit 1; exit 0 ;;
  "release view") grep -qx "glrel $5" "$STUB_STATE" 2>/dev/null && exit 0; exit 1 ;;
  "release create") p=""; nm=""; nf=""; at="-"
                    for a in "$@"; do [ "$p" = "-R" ] && r=$a; [ "$p" = "--name" ] && nm=$a; [ "$p" = "--notes-file" ] && nf=$a
                      [ "$p" = "--released-at" ] && at=$a; p=$a; done
                    echo "glrel $r" >>"$STUB_STATE"
                    printf '%s\n' "$nm" >"$STUB_STATE.glname"; head -n 1 "$nf" >"$STUB_STATE.glfirst"; printf '%s\n' "$at" >"$STUB_STATE.glat"
                    exit 0 ;;
  "api "*) case "${GLAPI_MODE:-normal}" in fail) exit 1 ;; hang) exec sleep 30 ;; junk) echo 'not json {'; exit 0 ;; esac
           nm="$(cat "$STUB_STATE.glname" 2>/dev/null)"; fl="$(cat "$STUB_STATE.glfirst" 2>/dev/null)"; at="$(cat "$STUB_STATE.glat" 2>/dev/null)"
           up=true; if [ -z "$at" ] || [ "$at" = - ]; then up=false; at=2026-01-01T00:00:00.000Z; else at="$(date -u -d "$at" +%Y-%m-%dT%H:%M:%S.000Z)"; fi
           case "${GLAPI_MODE:-normal}" in strip-name) nm="$(printf '%s' "$nm" | sed 's/PROVISIONAL/provisional/g')" ;;
             strip-desc) fl="An ordinary first line" ;; upcoming-false) up=false ;; wrong-date) at=2099-01-01T00:00:00.000Z ;;
             inject-date) at="$(printf 'x\nZZINJECTED-LINE 2099-01-01T00:00:00Z')" ;; esac
           jq -n --arg n "$nm" --arg d "$(printf '%s\n\nNOTES-BODY' "$fl")" --arg a "$at" --argjson u "$up" \
             '{tag_name:"t", name:$n, description:$d, released_at:$a, upcoming_release:$u}'
           exit 0 ;;
esac
exit 0
SH
chmod +x "$W/bin/gh" "$W/bin/glab"

# mk <name> : fresh scenario with bare remotes r1 r2 and a work repo whose HEAD is the release commit
mk() {
  D="$W/$1"; mkdir -p "$D"; : >"$D/stub.log"; : >"$D/stub.state"
  # round 11: the state of the network doubles (they run through rc_net and do not get RELEASE_ENV_KEEP)
  for v in STUB_LOG=stub.log STUB_STATE=stub.state SEEN=seen READY=ready NETLOG=net.log ENVLOG=env; do
    printf ': "${%s:=%s}"\n' "${v%%=*}" "$D/${v#*=}"; done >"$W/.stubenv"
  "${G[@]}" init -q --bare "$D/r1.git"; "${G[@]}" init -q --bare "$D/r2.git"
  "${G[@]}" init -q "$D/w"
  # round 11 (N-3 of the round-10 review): the work repository has its own fake identity, so the annotated tag the
  # script makes needs no identity of the caller (no ~/.gitconfig: the suite runs with an empty HOME too)
  git -C "$D/w" config user.email zz-tag-test@example.invalid; git -C "$D/w" config user.name zz-tag-test
  ( cd "$D/w" && printf '# Changelog\n\n## Unreleased — base\n' >CHANGELOG.md && "${G[@]}" add CHANGELOG.md && "${G[@]}" commit -q -m base \
    && "${G[@]}" remote add r1 "$D/r1.git" && "${G[@]}" remote add r2 "$D/r2.git" \
    && "${G[@]}" push -q r1 HEAD:refs/heads/main && "${G[@]}" push -q r2 HEAD:refs/heads/main \
    && printf '# Changelog\n\n## %s — 2026-01-01 — PROVISIONAL pre-release\nNOTES-BODY\n\n## Unreleased — base\n' "$TAG" >CHANGELOG.md \
    && "${G[@]}" commit -q -am release )
  REL="$(git -C "$D/w" rev-parse HEAD)"; BASE="$(git -C "$D/w" rev-parse HEAD~1)"
}
reject_main() { # bare-repo path : per-ref update hook that refuses ONLY refs/heads/main (other refs of the same
  # push are accepted unless the push is atomic, which is exactly what C2 and C7 tell apart)
  printf '#!/bin/sh\n[ "$1" = refs/heads/main ] && { echo "rejected by test hook" >&2; exit 1; }\nexit 0\n' >"$1/hooks/update"
  chmod +x "$1/hooks/update"
}
run() { # run the script in $D/w with extra args; sets RC and OUT
  OUT="$(cd "$D/w" && PATH="$W/bin:$PATH" STUB_LOG="$D/stub.log" STUB_STATE="$D/stub.state" \
         bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check "$@" 2>&1)"; RC=$?
}
rmain() { git --git-dir="$D/$1.git" rev-parse -q --verify refs/heads/main 2>/dev/null || echo -; }
rtag()  { git --git-dir="$D/$1.git" rev-parse -q --verify "refs/tags/$TAG^{commit}" 2>/dev/null || echo -; }
last()  { printf '%s\n' "$OUT" | tail -n 1 | cut -d' ' -f1-2; }

# C1 happy path: both remotes get main and the tag; exit 0
mk c1; run
chk "C1 exit 0" "$RC" 0; chk "C1 RESULT OK" "$(last)" "RESULT: OK"
chk "C1 r1 main" "$(rmain r1)" "$REL"; chk "C1 r2 tag peels to release" "$(rtag r2)" "$REL"
chk "C1 annotated tag" "$(git -C "$D/w" cat-file -t "refs/tags/$TAG")" tag

# C2 a remote refuses main: the atomic push leaves NO tag there, the run fails (exit 1)
mk c2; reject_main "$D/r2.git"; run
chk "C2 exit 1" "$RC" 1; chk "C2 RESULT FAIL" "$(last)" "RESULT: FAIL"
chk "C2 r2 has no tag" "$(rtag r2)" -; chk "C2 r2 main unchanged" "$(rmain r2)" "$BASE"
chk "C2 r1 still OK" "$(rtag r1)" "$REL"
printf '%s\n' "$OUT" | grep -q '^FAIL VERIFY r2 MISMATCH' && ok "C2 MISMATCH reported for r2" || bad "C2 MISMATCH reported for r2"

# C3 resume: the same command after the cause is removed reuses the tag object and finishes
obj1="$(git -C "$D/w" rev-parse "refs/tags/$TAG")"; rm -f -- "$D/r2.git/hooks/update"; run
chk "C3 resume exit 0" "$RC" 0
chk "C3 tag object reused" "$(git -C "$D/w" rev-parse "refs/tags/$TAG")" "$obj1"
chk "C3 r2 tag object equals local" "$(git --git-dir="$D/r2.git" rev-parse "refs/tags/$TAG")" "$obj1"
printf '%s\n' "$OUT" | grep -q 'PUSH r1 already OK' && ok "C3 OK remote skipped" || bad "C3 OK remote skipped"

# C4 a failed fetch aborts before any write (no tag, nothing pushed anywhere)
mk c4; git -C "$D/w" remote set-url r2 "$D/missing.git"; run
chk "C4 exit 1" "$RC" 1; printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r2' && ok "C4 fetch abort" || bad "C4 fetch abort"
chk "C4 no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -
chk "C4 r1 untouched" "$(rmain r1)" "$BASE"

# C5 a remote main that moved (not an ancestor of the release commit) aborts before any write
mk c5; ( cd "$D/w" && "${G[@]}" checkout -q -b side HEAD~1 && "${G[@]}" commit -q --allow-empty -m other \
         && "${G[@]}" push -q r2 HEAD:refs/heads/main && "${G[@]}" checkout -q - ) ; run
chk "C5 exit 1" "$RC" 1; printf '%s\n' "$OUT" | grep -q 'is not an ancestor' && ok "C5 ancestor abort" || bad "C5 ancestor abort"
chk "C5 no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -

# C6 the first CHANGELOG heading at the release commit must name the tag
mk c6; OUT="$(cd "$D/w" && bash "$S" --tag other-v1 --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C6 exit 1" "$RC" 1; printf '%s\n' "$OUT" | grep -q 'first .## . heading' && ok "C6 heading abort" || bad "C6 heading abort"

# C7 server without atomic push: main first; a refused main never gets the tag
mk c7; git --git-dir="$D/r2.git" config receive.advertiseAtomic false; reject_main "$D/r2.git"; run
chk "C7 exit 1" "$RC" 1; chk "C7 r2 has no tag" "$(rtag r2)" -
printf '%s\n' "$OUT" | grep -q 'no atomic push' && ok "C7 fallback path taken" || bad "C7 fallback path taken"
rm -f -- "$D/r2.git/hooks/update"; run
chk "C7 fallback completes on resume" "$RC" 0; chk "C7 r2 tag" "$(rtag r2)" "$REL"

# C8 a remote tag of the same name that is a different object stops the run; nothing is replaced
mk c8; ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m impostor HEAD~1 && "${G[@]}" push -q r2 "refs/tags/$TAG" && "${G[@]}" tag -d "$TAG" >/dev/null )
imp="$(git --git-dir="$D/r2.git" rev-parse "refs/tags/$TAG")"; run
chk "C8 exit 1" "$RC" 1; chk "C8 impostor kept" "$(git --git-dir="$D/r2.git" rev-parse "refs/tags/$TAG")" "$imp"
chk "C8 r1 untouched" "$(rmain r1)" "$BASE"

# C9 platform releases only for OK remotes; --ref on glab; github de-duplicated by id; gap = exit 5
mk c9; reject_main "$D/r2.git"
run --release gitlab:r2:grp/two --release github:r1:acc/one --release github:r1:acc/alias --release gitlab:r1:grp/one
chk "C9 exit 1 (r2 not OK)" "$RC" 1
grep -q 'glab release create.*grp/two' "$D/stub.log" && bad "C9 no release on the non-OK remote" || ok "C9 no release on the non-OK remote"
grep -q "glab release create $TAG -R grp/one --ref $REL" "$D/stub.log" && ok "C9 glab gets --ref SHA" || bad "C9 glab gets --ref SHA"
chk "C9 one github create for one repository id" "$(grep -c 'gh release create' "$D/stub.log")" 1
grep -q 'gh release create.*--verify-tag' "$D/stub.log" && ok "C9 gh --verify-tag" || bad "C9 gh --verify-tag"
rm -f -- "$D/r2.git/hooks/update"; : >"$D/stub.log"
run --release gitlab:r2:grp/two --release github:r1:acc/one --release gitlab:r1:grp/one --release github:r2:acc/nope
chk "C9 resume with an inaccessible repo exits 5 (GAPS)" "$RC" 5
chk "C9 existing releases not re-created" "$(grep -c 'release create' "$D/stub.log")" 1
grep -q "glab release create $TAG -R grp/two --ref $REL" "$D/stub.log" && ok "C9 resumed release on the now-OK remote" || bad "C9 resumed release on the now-OK remote"

# C10 dry run writes nothing
mk c10; run --dry-run
chk "C10 exit 0" "$RC" 0; chk "C10 no tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -
chk "C10 r1 untouched" "$(rmain r1)" "$BASE"

# C11 usage: the remote list is required (never guessed)
OUT="$(bash "$S" --tag "$TAG" --sha deadbeef 2>&1)"; RC=$?; chk "C11 missing --remotes is usage error" "$RC" 2

# ---- CON-227: cases a-f of the review harness (rev_rel734c/h2.sh), one per surviving mutant ----
ltag() { git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && echo yes || echo no; }
# C13 (mutant T4) a dirty working tree aborts before any write
mk c13; echo x >"$D/w/dirty"; run
chk "C13 dirty tree exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^ABORT working tree is not clean' && ok "C13 dirty-tree abort" || bad "C13 dirty-tree abort"
chk "C13 no local tag" "$(ltag)" no; chk "C13 r1 untouched" "$(rmain r1)" "$BASE"
# C14 (mutant T6) HEAD is a later commit than SHA (clean tree): abort, nothing tagged or pushed
mk c14; ( cd "$D/w" && "${G[@]}" commit -q --allow-empty -m after ); run
chk "C14 HEAD!=SHA exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^ABORT HEAD .* != ' && ok "C14 HEAD!=SHA abort" || bad "C14 HEAD!=SHA abort"
chk "C14 no local tag" "$(ltag)" no; chk "C14 r1 untouched" "$(rmain r1)" "$BASE"
# C15 (mutant T3) a correct local tag while a remote holds another object of the same name: abort
# before any write, the impostor kept, the other remote untouched
mk c15; ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m impostor HEAD~1 && "${G[@]}" push -q r2 "refs/tags/$TAG" \
          && "${G[@]}" tag -d "$TAG" >/dev/null && "${G[@]}" tag -a "$TAG" -m real HEAD )
imp="$(git --git-dir="$D/r2.git" rev-parse "refs/tags/$TAG")"; run
chk "C15 exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^ABORT r2 has a different' && ok "C15 different-object abort" || bad "C15 different-object abort"
chk "C15 impostor kept" "$(git --git-dir="$D/r2.git" rev-parse "refs/tags/$TAG")" "$imp"
chk "C15 r1 untouched" "$(rmain r1)" "$BASE"
# C16 (mutant T2) a remote whose main is already SHA but which has no tag is NOT skipped as OK
mk c16; git -C "$D/w" push -q r2 "$REL:refs/heads/main"; run
chk "C16 exit 0" "$RC" 0; chk "C16 r2 tag pushed" "$(rtag r2)" "$REL"
printf '%s\n' "$OUT" | grep -q 'PUSH r2 already OK' && bad "C16 r2 not skipped" || ok "C16 r2 not skipped"
# C17-C20 (mutant T5 and CON-233) the gitea leg, through a committed UNIT-CLASS publisher double that
# records its arguments and answers per GITEA_MODE
mkg() { mk "$1"; mkdir -p "$D/w/scripts"
  cat >"$D/w/scripts/release_publish_gitea.sh" <<'SH'
#!/bin/sh
echo "gitea $*" >>"$STUB_LOG"
case "${GITEA_MODE:-ok}" in
  ok) exit 0 ;;
  notoken) echo "SKIPPED-NO-TOKEN: env var M3W_GITEA_TOKEN is not set; nothing was published" >&2; exit 3 ;;
  config) echo "release_publish_gitea: jq is required" >&2; exit 3 ;;
  api) echo "release_publish_gitea: API failure" >&2; exit 4 ;;
  midline) echo "release_publish_gitea: notes file x/SKIPPED-NO-TOKEN: y is not readable" >&2; exit 3 ;;
  rawapi) echo "warning: https://u:ZZGRAWPW@h/x ZZGITEARAW" >&2; echo "release_publish_gitea: API failure" >&2; exit 4 ;;
  rawcfg) echo "error: ZZGITEARAW3 https://u:ZZGRAWPW3@h/x" >&2; echo "release_publish_gitea: jq is required" >&2; exit 3 ;;
  owncred) echo "release_publish_gitea: create failed https://u:ZZOWNPW@h/x" >&2; exit 4 ;;
esac
exit 9
SH
  ( cd "$D/w" && "${G[@]}" add scripts && "${G[@]}" commit -q --amend --no-edit ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
# B-M2 (2026-11-16): a gitea spec names its token variable (fifth field), bound to the URL in config/forge/hosts.tsv
GSPEC=gitea:r1:https://git.m3w.org:o/r:M3W_GITEA_TOKEN
mkg c17; GITEA_MODE=ok run --release "$GSPEC"
chk "C17 gitea ok exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q "^RELEASE $GSPEC CREATED-OR-UPDATED" && ok "C17 gitea created" || bad "C17 gitea created"
grep -q -- "--base-url https://git.m3w.org --repo o/r" "$D/stub.log" && ok "C17 base URL and repo passed" || bad "C17 base URL and repo passed"
grep -q -- "^gitea --token-var M3W_GITEA_TOKEN " "$D/stub.log" && ok "C17 B-M2: the publisher is called with --token-var M3W_GITEA_TOKEN" || bad "C17 B-M2: the publisher is called with --token-var M3W_GITEA_TOKEN ($(cut -c1-80 "$D/stub.log"))"
mkg c18; GITEA_MODE=notoken run --release "$GSPEC"
chk "C18 gitea missing token is a GAP (exit 5)" "$RC" 5
printf '%s\n' "$OUT" | grep -q "^GAP RELEASE $GSPEC SKIPPED-NO-TOKEN" && ok "C18 SKIPPED-NO-TOKEN gap" || bad "C18 SKIPPED-NO-TOKEN gap"
mkg c19; GITEA_MODE=config run --release "$GSPEC"
chk "C19 gitea rc 3 without SKIPPED-NO-TOKEN is a FAIL (exit 1)" "$RC" 1
printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC REFUSED rc=3" && ok "C19 refusal named" || bad "C19 refusal named"
mkg c20; GITEA_MODE=api run --release "$GSPEC"
chk "C20 gitea rc 4 exit 1" "$RC" 1
# C20b (R2) the SKIPPED-NO-TOKEN token in the middle of a line is NOT the no-credential signal: FAIL, not GAP
mkg c20b; GITEA_MODE=midline run --release "$GSPEC"
chk "C20b gitea rc 3 with the token mid-line is a FAIL (exit 1)" "$RC" 1
printf '%s\n' "$OUT" | grep -q "^GAP RELEASE $GSPEC" && bad "C20b mid-line token is not a GAP" || ok "C20b mid-line token is not a GAP"
# C20c (R6) the gitea stderr temp file is removed on every rc: run with a private TMPDIR and count leftovers
mkg c20c; mkdir -p "$D/gtmp"
for m in ok notoken config api; do TMPDIR="$D/gtmp" GITEA_MODE=$m run --release "$GSPEC"; done
left="$(find "$D/gtmp" -maxdepth 1 -name 'tar_gitea.*' | wc -l)"
[ -d "$D/gtmp" ] && ok "C20c private TMPDIR exists (control)" || bad "C20c private TMPDIR exists (control)"
[ "$left" = 0 ] && ok "C20c gitea stderr temp file removed (all rcs)" || bad "C20c gitea stderr temp file removed ($left left)"
# C22-C23 (CON-233) the REAL publisher (scripts/release_publish_gitea.sh of this repository, committed into
# the fixture): no token is a GAP; a token outside the charset is a configuration refusal, a FAIL. Both
# stop before any network call (the token check precedes curl). The token value is a fixture string,
# not a credential.
if command -v jq >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
  mkr() { mk "$1"; mkdir -p "$D/w/scripts/release"; cp -- "$ROOT/scripts/release_publish_gitea.sh" "$D/w/scripts/release_publish_gitea.sh"; cp -- "$ROOT/scripts/release/redact_cut.sh" "$D/w/scripts/release/redact_cut.sh"
    mkdir -p "$D/w/config/forge"; cp -- "$ROOT/config/forge/hosts.tsv" "$D/w/config/forge/hosts.tsv"   # B-M2: the publisher's host table
    ( cd "$D/w" && "${G[@]}" add scripts config && "${G[@]}" commit -q --amend --no-edit ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
  mkr c22; M3W_GITEA_TOKEN="" run --release "$GSPEC"
  chk "C22 real publisher, no token: GAP exit 5" "$RC" 5
  printf '%s\n' "$OUT" | grep -q "^GAP RELEASE $GSPEC SKIPPED-NO-TOKEN" && ok "C22 SKIPPED-NO-TOKEN gap" || bad "C22 SKIPPED-NO-TOKEN gap"
  mkr c23; M3W_GITEA_TOKEN="bad token!" run --release "$GSPEC"
  chk "C23 real publisher, bad token charset: FAIL exit 1" "$RC" 1
  printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC REFUSED rc=3 (configuration or precondition: release_publish_gitea: token has characters" \
    && ok "C23 refusal names the publisher's reason" || bad "C23 refusal names the publisher's reason"
  printf '%s\n' "$OUT" | grep -q 'bad token!' && bad "C23 token value not printed" || ok "C23 token value not printed"
else
  skp "C22-C23 real gitea publisher: jq or curl is not installed (the publisher refuses before its token check)"   # round 9 (F5): counted, so the suite exits 77
fi
# C21 (n-4) a failed fetch prints git's stderr with any URL userinfo redacted. git 2.53 already
# redacts its own "unable to access" message, so a UNIT-CLASS git double answers the fetch with an
# unredacted URL (the case of a git version or message that does not redact); every other git call
# goes to the real git.
REALGIT="$(command -v git)"; mkdir -p "$W/gitbin"
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: unable to access '"'"'http://user:s3cr3tvalue@127.0.0.1:9/none.git/'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
chmod +x "$W/gitbin/git"
mk c21; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21 exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 's3cr3tvalue' && bad "C21 userinfo not printed" || ok "C21 userinfo not printed"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1' && ok "C21 fetch abort (control)" || bad "C21 fetch abort (control)"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1 main failed (git exit 128, reason class: unknown; git.s own message is withheld' && ok "C21 the reason class is printed (positive needle)" || bad "C21 the reason class is printed (positive needle)"
printf '%s\n' "$OUT" | grep -q 'unable to access\|127.0.0.1:9' && bad "C21 no byte of git's message is printed" || ok "C21 no byte of git's message is printed"
# C21b a long message: the userinfo starts before byte 400 but its '@' falls past it (redact first, then cut)
PAD="$(printf 'x%.0s' $(seq 1 370))"
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: %s '"'"'https://user:SECRETTOKENVALUE1234567890@host.invalid/r.git'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$PAD" "$REALGIT" >"$W/gitbin/git"
mk c21b; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21b exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'SECRETTO' && bad "C21b long message: secret prefix not printed" || ok "C21b long message: secret prefix not printed"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1' && ok "C21b fetch abort (control)" || bad "C21b fetch abort (control)"

# C21c (G1) a failed PUSH prints git's stderr redacted too: the git double answers push with an unredacted
# URL whose password holds a raw "@" (G2); a second URL on the same line (G3, kills the g-flag mutant)
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = push ] && { echo "fatal: unable to access '"'"'https://user:ZZPUSHSECRET@ZZRAWAT@h1.invalid/r.git/'"'"' and '"'"'http://v:ZZTWOSECRET@h2.invalid/q'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c21c; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21c exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^PUSH r1 failed (git exit 128, reason class: unknown; git.s own message is withheld' && ok "C21c push failure printed with its class (control)" || bad "C21c push failure printed with its class (control)"
printf '%s\n' "$OUT" | grep -q 'ZZPUSHSECRET\|ZZRAWAT\|ZZTWOSECRET' && bad "C21c push stderr: no secret printed (raw @ and second URL included)" || ok "C21c push stderr: no secret printed (raw @ and second URL included)"
printf '%s\n' "$OUT" | grep -q 'unable to access\|h1.invalid\|h2.invalid' && bad "C21c no byte of git's push message is printed" || ok "C21c no byte of git's push message is printed"
printf '%s\n' "$OUT" | grep -q '^INFO r1: tag pushed only' && bad "C21c (G8) no 'tag pushed only' after a failed push" || ok "C21c (G8) no 'tag pushed only' after a failed push"
printf '%s\n' "$OUT" | grep -q '^INFO r1: .*NOT OK' && ok "C21c (G8) the INFO line says the push is NOT OK" || bad "C21c (G8) the INFO line says the push is NOT OK"
# C21d (G1 class) uncaptured stderr of other git commands (here a fetch that prints a second line after exit-0 is not
# an abort; the exit-time flush path) is redacted: the double prints an unredacted URL from "git merge-base"
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = merge-base ] && { echo "warning: https://u:ZZEXTSECRET@h.invalid/x" >&2; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c21d; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "C21d dry-run still exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q 'ZZEXTSECRET' && bad "C21d exit-time stderr flush: no secret" || ok "C21d exit-time stderr flush: no secret"
printf '%s\n' "$OUT" | grep -q 'https://<redacted>@h.invalid' && ok "C21d exit-time flush prints the redacted line (positive needle)" || bad "C21d exit-time flush prints the redacted line (positive needle)"
# C21e (G4) the 400-byte cap: a 5000-byte unredactable message prints as exactly 400 bytes (control: it is printed)
BIG="$(printf 'y%.0s' $(seq 1 5000))"
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { echo "%s" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$BIG" "$REALGIT" >"$W/gitbin/git"
mk c21e; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
printf '%s\n' "$OUT" | grep -q 'yyyyyyyyyy' && bad "C21e a 5000-byte git message: nothing of it printed" || ok "C21e a 5000-byte git message: nothing of it printed"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1 main failed (git exit 128, reason class: unknown' && ok "C21e the abort names the class (control)" || bad "C21e the abort names the class (control)"
# The helper itself (every credential shape, the cut, the locale) is unit-tested in tests/release/test_redact_cut.sh.
# C24 (class census, static) no external-command output is cut outside the helper: every `head -c` in the
# release scripts is the helper's own line
cnt="$(grep -vE '^[[:space:]]*#' "$S" "$ROOT/scripts/release/derive_release_facts.sh" "$ROOT/scripts/release_publish_gitea.sh" | grep -c 'head -c')"
chk "C24 no head -c in the three scripts (only rc_redact_cut cuts)" "$cnt" 0
grep -c '^rc_redact_cut()' "$ROOT/scripts/release/redact_cut.sh" | grep -q '^1$' && ok "C24 the helper defines the one cutter (control needle)" || bad "C24 the helper defines the one cutter (control needle)"
cnt="$(grep -vE '^[[:space:]]*#' "$S" "$ROOT/scripts/release/derive_release_facts.sh" "$ROOT/scripts/release_publish_gitea.sh" | grep -c 'mktemp "')"
chk "C24b no temp FILE outside a private run directory in the three scripts (mktemp -d only)" "$cnt" 0

# ---- round 4 (CON-234 class closed by construction): the real git binary and the real script ----
# C25 (H1) real git 2.53, no double: a password holding a raw "/" and a query-string token are printed by
# git verbatim; the script must print neither. host.invalid never resolves, so no network is reached.
mk c25; git -C "$D/w" remote set-url r1 'https://u:ab/ZZSLASHSECRET@host.invalid/r'; run
chk "C25 real git, raw '/' in the password: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1' && ok "C25 fetch abort (control)" || bad "C25 fetch abort (control)"
printf '%s\n' "$OUT" | grep -q 'ZZSLASHSECRET' && bad "C25 raw '/' password not printed" || ok "C25 raw '/' password not printed"
printf '%s\n' "$OUT" | grep -q 'reason class: url-invalid' && ok "C25 the class of git's message is printed (positive needle)" || bad "C25 the class of git's message is printed (positive needle)"
printf '%s\n' "$OUT" | grep -q 'URL rejected\|host.invalid' && bad "C25 no byte of git's message is printed" || ok "C25 no byte of git's message is printed"
mk c25b; git -C "$D/w" remote set-url r1 'https://host.invalid/r?access_token=ZZQUERYSECRET&x=1'; run
chk "C25b real git, query token: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZQUERYSECRET' && bad "C25b query token not printed" || ok "C25b query token not printed"
printf '%s\n' "$OUT" | grep -q 'reason class: network-unreachable' && ok "C25b the class is printed (positive needle)" || bad "C25b the class is printed (positive needle)"
printf '%s\n' "$OUT" | grep -q 'access_token' && bad "C25b the parameter name is not printed either" || ok "C25b the parameter name is not printed either"
# C26 (H2/H3, Q3 Q7 Q8 Q9) nothing is left in TMPDIR after a success, a fetch failure, a push failure,
# a failed fallback push and every gitea rc. Control needle: a git double records what TMPDIR holds while
# the script runs (the run directory must be seen there, else the census would be blind).
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { ls -A "$TMPDIR" >>"$SEEN"; echo "redact=$GIT_TRACE_REDACT" >>"$SEEN"; echo "prompt=$GIT_TERMINAL_PROMPT" >>"$SEEN"; for d in "$TMPDIR"/tar_run.*; do [ -d "$d" ] && echo "mode=$(stat -c %%a "$d")" >>"$SEEN"; done; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
lrun() { TMPDIR="$D/tmp" SEEN="$D/seen" GIT_TRACE_REDACT=0 PATH="$W/gitbin:$PATH" run; }
left() { find "$D/tmp" -mindepth 1 | wc -l | tr -d ' '; }
mk c26; mkdir -p "$D/tmp"; : >"$D/seen"; lrun
chk "C26 success: exit 0" "$RC" 0; chk "C26 success: nothing left in TMPDIR" "$(left)" 0
grep -q '^tar_run\.' "$D/seen" && ok "C26 the run directory is created under TMPDIR (control needle)" || bad "C26 the run directory is created under TMPDIR (control needle)"
grep -qx 'redact=1' "$D/seen" && ok "C26 git runs with GIT_TRACE_REDACT=1 even when the caller set 0" || bad "C26 git runs with GIT_TRACE_REDACT=1 even when the caller set 0"
grep -qx 'prompt=0' "$D/seen" && ok "C34 git runs with GIT_TERMINAL_PROMPT=0" || bad "C34 git runs with GIT_TERMINAL_PROMPT=0"
grep -q '^mode=' "$D/seen" && ok "C33 the run directory mode is read during the run (control needle)" || bad "C33 the run directory mode is read during the run (control needle)"
grep '^mode=' "$D/seen" | grep -vqx 'mode=700' && bad "C33 the run directory is mode 700 (V13)" || ok "C33 the run directory is mode 700 (V13)"
mk c26f; mkdir -p "$D/tmp"; git -C "$D/w" remote set-url r2 "$D/missing.git"; lrun
chk "C26 fetch failure: exit 1" "$RC" 1; chk "C26 fetch failure: nothing left in TMPDIR" "$(left)" 0
mk c26p; mkdir -p "$D/tmp"; reject_main "$D/r2.git"; lrun
chk "C26 push failure: exit 1" "$RC" 1; chk "C26 push failure: nothing left in TMPDIR" "$(left)" 0
mk c26n; mkdir -p "$D/tmp"; git --git-dir="$D/r2.git" config receive.advertiseAtomic false; reject_main "$D/r2.git"; lrun
chk "C26 fallback push failure: exit 1" "$RC" 1; chk "C26 fallback push failure: nothing left in TMPDIR" "$(left)" 0
mkg c26g; mkdir -p "$D/tmp"
for m in ok notoken config api; do TMPDIR="$D/tmp" GITEA_MODE=$m run --release "$GSPEC"; done
chk "C26 gitea legs (all rcs): nothing left in TMPDIR" "$(left)" 0
# C27 (H2) a SIGTERM or SIGHUP while git is writing a credential to stderr leaves nothing behind and
# prints nothing unredacted. The git double writes the secret, then sleeps; the signal goes to the script.
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: '"'"'https://u:ZZSIGSECRET@h.invalid/r'"'"'" >&2; : >"${READY:-/dev/null}"; sleep 3; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
waitf() { local i=0; while [ ! -e "$1" ] && [ "$i" -lt 200 ]; do sleep 0.1; i=$((i+1)); done; }
for sg in TERM HUP; do
  if [ "${sg%:*}" = HUP ] && hup_ignored; then skp "C27 HUP: $HUPWHY"; continue; fi
  mk "c27$sg"; mkdir -p "$D/tmp"
  ( cd "$D/w" && READY="$D/ready" TMPDIR="$D/tmp" PATH="$W/gitbin:$PATH" exec bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check ) >"$D/sig.out" 2>&1 &
  sp=$!; waitf "$D/ready"; kill -s "$sg" "$sp"; wait "$sp"; src=$?
  [ "$src" -ne 0 ] && ok "C27 $sg: the run ends non-zero (rc $src)" || bad "C27 $sg: the run ends non-zero (rc $src)"
  chk "C27 $sg: nothing left in TMPDIR" "$(left)" 0
  grep -q 'ZZSIGSECRET' "$D/sig.out" && bad "C27 $sg: no secret printed" || ok "C27 $sg: no secret printed"
  grep -q '^== .* start' "$D/sig.out" && ok "C27 $sg: the script had started (control)" || bad "C27 $sg: the script had started (control)"
done
# C28 (I-1) the reason of a failed non-atomic fallback push is printed, redacted
mk c28; git --git-dir="$D/r2.git" config receive.advertiseAtomic false
printf '#!/bin/sh\n[ "$1" = refs/heads/main ] && { echo "rejected by test hook https://u:ZZHOOKSECRET@h.invalid/x" >&2; exit 1; }\nexit 0\n' >"$D/r2.git/hooks/update"; chmod +x "$D/r2.git/hooks/update"; run
chk "C28 exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^PUSH r2 main push failed; tag NOT pushed (git exit 1, reason class: remote-rejected' && ok "C28 the fallback push failure carries git's reason class" || bad "C28 the fallback push failure carries git's reason class"
printf '%s\n' "$OUT" | grep -q 'rejected by test hook' && bad "C28 no byte of the hook's message is printed" || ok "C28 no byte of the hook's message is printed"
printf '%s\n' "$OUT" | grep -q 'ZZHOOKSECRET' && bad "C28 the reason is redacted" || ok "C28 the reason is redacted"
# C29 (I-3) the exit-time flush says when it was cut
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = merge-base ] && { printf "w%%.0s" $(seq 1 3000) >&2; echo >&2; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c29; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "C29 dry-run exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q '^(truncated: [0-9]* more bytes not shown)$' && ok "C29 the cut flush ends with a truncation marker" || bad "C29 the cut flush ends with a truncation marker"
# C30 (census, xtrace) the script run under bash -x prints no credential either
mk c30; git -C "$D/w" remote set-url r1 'https://u:ab/ZZXTRACESECRET@host.invalid/r'
OUT="$(cd "$D/w" && bash -x "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C30 bash -x run: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZXTRACESECRET' && bad "C30 bash -x run: no secret printed" || ok "C30 bash -x run: no secret printed"
printf '%s\n' "$OUT" | grep -q 'reason class: url-invalid' && ok "C30 bash -x run: the class of git's message is printed (positive needle)" || bad "C30 bash -x run: the class of git's message is printed (positive needle)"

# ---- round 5 (structural, CON-234 class): network-command output is never printed; caller values validated ----
# C31 (J1 end to end, real git 2.53) a password holding "token:" no longer reaches the output
mk c31; git -C "$D/w" remote set-url r1 'https://user:SECab/cdtoken:LEAKPARTRET@127.0.0.1:1/r.git'; run
chk "C31 real git, 'token:' inside the password: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'SECab\|cdtoken\|LEAKPART' && bad "C31 no part of the password is printed (J1)" || ok "C31 no part of the password is printed (J1)"
printf '%s\n' "$OUT" | grep -q 'reason class: url-invalid' && ok "C31 the class is printed (positive needle)" || bad "C31 the class is printed (positive needle)"
# C32 (V8) only the publisher's OWN message lines are printed from its stderr, on every failure branch
mkg c32; GITEA_MODE=rawapi run --release "$GSPEC"
chk "C32 publisher rc 4: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC failed rc=4: release_publish_gitea: API failure" && ok "C32 the publisher's own line is printed (positive needle)" || bad "C32 the publisher's own line is printed (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZGITEARAW\|ZZGRAWPW' && bad "C32 a line that is not the publisher's own is not printed (rc 4)" || ok "C32 a line that is not the publisher's own is not printed (rc 4)"
mkg c32b; GITEA_MODE=rawcfg run --release "$GSPEC"
printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC REFUSED rc=3 (configuration or precondition: release_publish_gitea: jq is required" && ok "C32 rc 3: the publisher's own line is printed (positive needle)" || bad "C32 rc 3: the publisher's own line is printed (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZGITEARAW3\|ZZGRAWPW3' && bad "C32 rc 3: a line that is not the publisher's own is not printed" || ok "C32 rc 3: a line that is not the publisher's own is not printed"
# C32c the publisher's own line is redacted before it is printed (defence in depth)
mkg c32c; GITEA_MODE=owncred run --release "$GSPEC"
printf '%s\n' "$OUT" | grep -q 'release_publish_gitea: create failed https://<redacted>@h/x' && ok "C32c the publisher's own line is printed redacted (positive needle)" || bad "C32c the publisher's own line is printed redacted (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZOWNPW' && bad "C32c no credential of the publisher's own line is printed" || ok "C32c no credential of the publisher's own line is printed"
# C34 (rc_git_env) the caller's trace switches are removed: no trace on the output, no trace file written.
# Control: the same switch outside the script does write the trace file (the instrument can see it).
mk c34; git -C "$D/w" remote set-url r1 'https://host.invalid/r'
( cd "$D/w" && GIT_TRACE_CURL="$D/ctrace.control" git ls-remote r1 >/dev/null 2>&1 ); [ -s "$D/ctrace.control" ] && ok "C34 control: GIT_TRACE_CURL writes a file outside the script" || bad "C34 control: GIT_TRACE_CURL writes a file outside the script"
OUT="$(cd "$D/w" && GIT_TRACE=1 GIT_TRACE_PACKET=1 GIT_TRACE_CURL="$D/ctrace" GIT_CURL_VERBOSE=1 bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C34 exit 1 (host does not resolve)" "$RC" 1
[ -e "$D/ctrace" ] && bad "C34 no GIT_TRACE_CURL file is written by the script" || ok "C34 no GIT_TRACE_CURL file is written by the script"
printf '%s\n' "$OUT" | grep -q 'trace: \|packet: \|run_command' && bad "C34 no git trace line on the output" || ok "C34 no git trace line on the output"
# C35 (J5) a network git call that hangs is bounded by RELEASE_NET_TIMEOUT; a TERM during the hang is acted on
# within that bound (the git double replaces itself with sleep, so timeout(1) ends exactly that process)
printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do [ "$a" = fetch ] && { : >"${READY:-/dev/null}"; exec sleep 30; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c35; t0="$(date +%s)"
OUT="$(cd "$D/w" && RELEASE_NET_TIMEOUT=2 PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?; dt=$(( $(date +%s) - t0 ))
chk "C35 a hung fetch: exit 1" "$RC" 1
[ "$dt" -lt 20 ] && ok "C35 a hung fetch ends within the bound (${dt}s)" || bad "C35 a hung fetch ends within the bound (${dt}s)"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1 main failed (git exit 124, reason class: timeout' && ok "C35 the abort says timeout (positive needle)" || bad "C35 the abort says timeout (positive needle)"
OUT="$(cd "$D/w" && RELEASE_NET_TIMEOUT=0 bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C35 RELEASE_NET_TIMEOUT must be a positive number (usage)" "$RC" 2
# C39 (S11) the signal traps end the run through the script's own exit path: exit status 143 / 129, not
# "killed by the signal" (python reads the exact status; bash's wait cannot tell the two apart)
sigrc() { # sigrc SIGNAL DIR : run the tag script in DIR with the hanging-fetch double, signal it once the double is running
  python3 -I - "$1" "$2" "$D/ready" "$S" "$W/gitbin" "$TAG" "$REL" <<'PYS'
import os, signal, subprocess, sys, time
sig, d, ready, s, gb, tag, rel = sys.argv[1:8]
env = dict(os.environ, PATH=gb + ":" + os.environ["PATH"], READY=ready, RELEASE_NET_TIMEOUT="4", TMPDIR=d + "/tmp")
p = subprocess.Popen(["bash", s, "--tag", tag, "--sha", rel, "--remotes", "r1 r2", "--no-badge-check"], cwd=d + "/w", env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for _ in range(200):
    if os.path.exists(ready): break
    time.sleep(0.1)
p.send_signal(getattr(signal, "SIG" + sig))
print(p.wait(timeout=60))
PYS
}
for sg in TERM:143 HUP:129; do
  if [ "${sg%:*}" = HUP ] && hup_ignored; then skp "C39 HUP: $HUPWHY"; continue; fi
  mk "c39${sg%%:*}"; mkdir -p "$D/tmp"; rm -f -- "$D/ready"
  chk "C39 ${sg%%:*} during a hung fetch: the script exits ${sg#*:} through its trap" "$(sigrc "${sg%%:*}" "$D")" "${sg#*:}"
  chk "C39 ${sg%%:*}: nothing left in TMPDIR" "$(left)" 0
done
# C36 caller values that can hold a credential are validated and never echoed when invalid
mk c36
for bad_spec in 'gitea:r1:https://u:ZZSPEC1@h:o/r' 'github:r1:https://ZZSPEC2@h/x' 'gitlab:r1:u:ZZSPEC3@h/x' 'gitea:r1:https://h/ZZSPEC4:o/r'; do
  run --release "$bad_spec" --dry-run
  chk "C36 bad --release spec is a usage error: ${bad_spec%%:*}" "$RC" 2
  printf '%s\n' "$OUT" | grep -q 'ZZSPEC' && bad "C36 the bad spec is not echoed (${bad_spec%%:*})" || ok "C36 the bad spec is not echoed (${bad_spec%%:*})"
done
printf '%s\n' "$OUT" | grep -q 'bad --release spec number 1' && ok "C36 the refusal names the spec by number (positive needle)" || bad "C36 the refusal names the spec by number (positive needle)"
run --release gitlab:r1:grp/sub/repo --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
chk "C36 control: a nested GitLab path and a loopback gitea URL are accepted (no usage error; the dry-run probe of the gitea leg without a token is a would-gap, exit 5)" "$RC" 5
run --frobnicate; printf '%s\n' "$OUT" | grep -q 'unknown argument: --frobnicate' && ok "C36 an option-shaped unknown argument is named (control)" || bad "C36 an option-shaped unknown argument is named (control)"
run '--https://u:ZZARG@h/x'; chk "C36 credential-shaped unknown argument: usage" "$RC" 2
printf '%s\n' "$OUT" | grep -q 'ZZARG' && bad "C36 a credential-shaped unknown argument is not echoed" || ok "C36 a credential-shaped unknown argument is not echoed"
OUT="$(cd "$D/w" && bash "$S" --tag "$TAG" --sha "$REL" --remotes 'r1 https://ZZREM@h/x' --no-badge-check 2>&1)"; RC=$?
chk "C36 a URL as remote name: usage" "$RC" 2
printf '%s\n' "$OUT" | grep -q 'ZZREM' && bad "C36 the unsafe remote name is not echoed" || ok "C36 the unsafe remote name is not echoed"
OUT="$(cd "$D/w" && bash "$S" --tag "$TAG" --sha 'https://ZZSHA@h/x' --remotes 'r1 r2' --no-badge-check 2>&1)"; RC=$?
chk "C36 a non-hex --sha: usage" "$RC" 2
printf '%s\n' "$OUT" | grep -q 'ZZSHA' && bad "C36 the bad --sha is not echoed (not even on the start line)" || ok "C36 the bad --sha is not echoed (not even on the start line)"
# C37 values read back from a server are object ids before they are printed
printf '#!/bin/sh\ncase " $* " in *" ls-remote "*" refs/heads/main "*) printf "ZZLSREMOTE1\\trefs/heads/main\\nZZLSREMOTE2\\trefs/tags/%s\\n" "%s"; exit 0 ;; esac\nexec "%s" "$@"\n' "$TAG" "$TAG" "$REALGIT" >"$W/gitbin/git"
mk c37; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C37 a server answering non-object ids: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^FAIL VERIFY r1 MISMATCH' && ok "C37 MISMATCH reported (positive needle)" || bad "C37 MISMATCH reported (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZLSREMOTE' && bad "C37 the server's non-object-id text is not printed" || ok "C37 the server's non-object-id text is not printed"
printf '#!/bin/sh\ncase " $* " in *" ls-remote "*) case " $* " in *" refs/heads/main "*) ;; *) printf "ZZRTAG https://u:ZZRTAGPW@h\\trefs/tags/%s\\n" "%s"; exit 0 ;; esac ;; esac\nexec "%s" "$@"\n' "$TAG" "$TAG" "$REALGIT" >"$W/gitbin/git"
mk c37b; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C37b a remote tag answer that is not an object id aborts" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^ABORT r1 answered a tag object id that is not an object id' && ok "C37b the abort says so (positive needle)" || bad "C37b the abort says so (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZRTAG' && bad "C37b the answer is not printed" || ok "C37b the answer is not printed"
# C38 a GitHub repository id that is not a number is a GAP and is not printed
mk c38; run --release github:r1:acc/evil
chk "C38 non-numeric repository id: GAPS exit 5" "$RC" 5
printf '%s\n' "$OUT" | grep -q '^GAP RELEASE github:r1:acc/evil NOT-ACCESSIBLE' && ok "C38 the gap is named (positive needle)" || bad "C38 the gap is named (positive needle)"
printf '%s\n' "$OUT" | grep -q 'ZZGHID\|ZZGHPW' && bad "C38 the non-numeric id is not printed" || ok "C38 the non-numeric id is not printed"
# C40 (census, static) a captured external output (variables x_*) is only ever classified, matched or
# filtered to the publisher's own lines; it is never printed or written directly
xl="$(grep -vE '^[[:space:]]*#' "$S" | grep -E '\$\{?x_')"
[ -n "$xl" ] && ok "C40 captured-output variables found (control needle)" || bad "C40 captured-output variables found (control needle)"
badl="$(printf '%s\n' "$xl" | grep -vE '^[[:space:]]*x_[a-z]+="\$\((net|nt) ' | grep -vE 'xcls "\$x_[a-z]+" "\$[a-z]+"' | grep -vE 'case "\$x_[a-z]+" in' | grep -vE 'own1 "\$x_[a-z]+" [0-9]+' | grep -vE "printf '%s\\\\n' \"\\\$x_[a-z]+\" \\| grep -q '\\^SKIPPED-NO-TOKEN:'")"
[ -z "$badl" ] && ok "C40 every use of a captured output is a classification, a decision or the own-line filter" || bad "C40 a captured output is used another way: $badl"

# ---- round 6 (structural: secrets through channels other than printed output, K1-K3, X7, X15, X17) ----
NP="$HERE/net_probe.py"
# jq-free reader of the probe's JSON: npq FILE EXPR (a python expression over d)
npq() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }
# C41 (K2) REAL git against a local listener that accepts and never answers, http and https: the run ends at
# the deadline (RELEASE_NET_TIMEOUT=3) with the class "timeout", and no git process of this run is left behind.
# Control needles: the probe saw a git transport helper (git-remote-http/https or "git remote-http") while
# the run was hanging. RED on the round-5 script: about 60 s (http) and 300 s (https), helpers left running.
for sch in http https; do
  mk "c41$sch"; MK41="zzhang41$sch$$"
  git -C "$D/w" remote set-url r1 "$sch://127.0.0.1:@PORT@/$MK41.git"
  # the remote URL holds the port only at run time; the probe replaces @PORT@ in the argv, so a wrapper sets it
  printf '#!/bin/sh\ngit -C "$1" remote set-url r1 "%s://127.0.0.1:$PROBE_PORT/%s.git" && cd "$1" && exec bash "$2" --tag "$3" --sha "$4" --remotes "r1 r2" --no-badge-check --dry-run\n' "$sch" "$MK41" >"$D/run41.sh"
  RELEASE_NET_TIMEOUT=3 python3 -I "$NP" drive hang "$MK41" "$D/p41.json" -- sh "$D/run41.sh" "$D/w" "$S" "$TAG" "$REL" >/dev/null 2>&1
  r41="$(npq "$D/p41.json" 'd["rc"]')"; e41="$(npq "$D/p41.json" 'int(d["elapsed"])')"
  h41="$(npq "$D/p41.json" 'sum(1 for s in d["samples"] if any("remote-http" in a or a in ("remote-https","remote-http") for a in s["argv"][:3]))')"
  chk "C41 $sch: a hung fetch through real git: exit 1" "$r41" 1
  [ "$h41" -ge 1 ] && ok "C41 $sch: a git transport helper was running during the hang (control needle)" || bad "C41 $sch: a git transport helper was running during the hang (control needle)"
  [ "$e41" -lt 10 ] && ok "C41 $sch: the run ends within the deadline + 7 s (${e41}s)" || bad "C41 $sch: the run ends within the deadline + 7 s (${e41}s)"
  npq "$D/p41.json" 'd["output"]' | grep -q '^ABORT fetch of r1 main failed (git exit 124, reason class: timeout' && ok "C41 $sch: the abort says timeout (positive needle)" || bad "C41 $sch: the abort says timeout (positive needle)"
  chk "C41 $sch: no git process of the run is left (the whole process group got the signal)" "$(npq "$D/p41.json" 'len(d["leftover"])')" 0
done
# C42 (K1) a remote URL with a user name or password is refused before any network command; the URL is not shown
mk c42; mkdir -p "$W/netbin"; printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do case "$a" in fetch|push|ls-remote) echo net >>"$NETLOG";; esac; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/netbin/git"
chmod +x "$W/netbin/git"; NETLOG="$D/net.log"
for u in 'https://u:ZZK1a@h.invalid/r.git' 'https://ZZK1b@h.invalid/r.git' 'http://u:ZZK1c@127.0.0.1:1/r.git' 'ssh://u:ZZK1d@h.invalid/r.git' 'u:ZZK1e@h.invalid:r.git' 'HTTPS://ZZK1f@h.invalid/r' 'ssh://u%3AZZK1g@h.invalid/r'; do
  git -C "$D/w" remote set-url r1 "$u"; : >"$NETLOG"
  OUT="$(cd "$D/w" && NETLOG="$NETLOG" RELEASE_ENV_KEEP="NETLOG" PATH="$W/netbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
  chk "C42 userinfo URL refused: exit 1 (${u%%:*})" "$RC" 1
  printf '%s\n' "$OUT" | grep -q '^ABORT remote r1 has a URL with a user name or password in it' && ok "C42 the refusal names the remote (positive needle, ${u%%:*})" || bad "C42 the refusal names the remote (positive needle, ${u%%:*}): $OUT"
  printf '%s\n' "$OUT" | grep -q 'ZZK1' && bad "C42 the URL is not shown (${u%%:*})" || ok "C42 the URL is not shown (${u%%:*})"
  [ -s "$NETLOG" ] && bad "C42 no network command ran (${u%%:*})" || ok "C42 no network command ran (${u%%:*})"
done
git -C "$D/w" remote set-url r1 "$D/r1.git"; git -C "$D/w" remote set-url --push r1 'https://u:ZZK1h@h.invalid/r.git'
run --dry-run; chk "C42 a push URL with userinfo is refused too" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZK1h' && bad "C42 the push URL is not shown" || ok "C42 the push URL is not shown"
git -C "$D/w" remote set-url --delete --push r1 'https://u:ZZK1h@h.invalid/r.git'; git -C "$D/w" config "url.https://u:ZZK1i@h.invalid/.insteadOf" "zzalias:"
git -C "$D/w" remote set-url r1 zzalias:r.git; run --dry-run; chk "C42 an insteadOf rewrite that adds userinfo is refused" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZK1i' && bad "C42 the rewritten URL is not shown" || ok "C42 the rewritten URL is not shown"
git -C "$D/w" config --unset "url.https://u:ZZK1i@h.invalid/.insteadOf"
for u in 'ssh://git@h.invalid/r.git' 'git@h.invalid:r.git'; do
  git -C "$D/w" remote set-url r1 "$u"; RELEASE_NET_TIMEOUT=20 run --dry-run
  printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1 main failed' && ok "C42 control: a user name without a password is accepted ($u reaches the fetch)" || bad "C42 control: $u should reach the fetch: $OUT"
done
# C43 (K1, K3) REAL git with a credential helper against a listener that asks for Basic auth and then hangs: no
# descendant process holds the password in its argv, and no descendant holds a caller token in its environment.
# Control needles: the listener received the Basic header built from the helper's password (the route works),
# and a transport helper was among the samples.
mk c43; MK43="zzauth43$$"; HELPER="$D/cred_helper.sh"
printf '#!/bin/sh\n[ "$1" = get ] || exit 0\ncat "%s"\n' "$D/cred.txt" >"$HELPER"; chmod +x "$HELPER"; printf 'username=u43\npassword=ZZCREDPW43\n' >"$D/cred.txt"
git -C "$D/w" config credential.helper "$HELPER"
# round 14 (F2 of the round-13 review): the caller environment is ONE array; the wrapper's own "git remote set-url"
# runs in a subshell that unsets every one of those names first. Before round 14 that git was a child of the
# wrapper holding the caller tokens, not excluded by the filter below, and it was sampled only when it lived longer
# than one 50 ms sampling pass (host load): C43 then counted its 6 caller names (got '6', want '0') although no
# child of the tag script held any. Measured: docs/qa/con227_234_2026_11_11/round14/c43/ (a 0.6 s git shim makes
# that git visible in every run: FAIL with the old wrapper, PASS with this one).
ENV43=(M3W_GITEA_TOKEN=ZZM3W43ENV XYZ_TOKEN=ZZXYZ43ENV GH_TOKEN=ZZGH43ENV GITLAB_TOKEN=ZZGL43ENV _rpg_tok=ZZRPG43ENV GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader 'GIT_CONFIG_VALUE_0=X-Zz: ZZXH43ENV')
N43=""; for e in "${ENV43[@]}"; do N43="$N43 ${e%%=*}"; done
printf '#!/bin/sh\nsleep 1.43; (unset%s; exec git -C "$1" remote set-url r1 "http://127.0.0.1:$PROBE_PORT/%s.git") && cd "$1" && exec bash "$2" --tag "$3" --sha "$4" --remotes "r1 r2" --no-badge-check --dry-run\n' "$N43" "$MK43" >"$D/run43.sh"   # round 7: "sleep 1.43" is a child of the wrapper with the caller environment (the positive needle; the tag script re-executes itself with an empty environment)
env "${ENV43[@]}" RELEASE_NET_TIMEOUT=4 python3 -I "$NP" drive auth "$MK43" "$D/p43.json" -- sh "$D/run43.sh" "$D/w" "$S" "$TAG" "$REL" >/dev/null 2>&1
chk "C43 the listener got the Basic header of the credential helper (control needle)" "$(npq "$D/p43.json" 'd["auth_header"]')" "$(python3 -I "$NP" basic u43 ZZCREDPW43)"
[ "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if any("remote-http" in a for a in s["argv"][:3]))')" -ge 1 ] && ok "C43 a transport helper was sampled (control needle)" || bad "C43 a transport helper was sampled (control needle)"
[ "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if s["env"] is not None)')" -ge 3 ] && ok "C43 the environments of the descendants were read (control needle)" || bad "C43 the environments of the descendants were read (control needle)"
chk "C43 no descendant argv holds the password" "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if "ZZCREDPW43" in " ".join(s["argv"]))')" 0
# /proc/PID/environ is the environment a process was STARTED with: the wrapper sh, the tag script and its forked
# subshells (same argv as the script) were started by the caller with these values, so they are not children the
# script gave a token to; every other descendant (timeout, git, git-remote-http, ...) is checked
c43n="$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if not ("run43.sh" in " ".join(s["argv"]) or s["argv"] == ["sleep", "1.43"] or any(a.endswith("tag_and_release.sh") for a in s["argv"][:2])) for e in (s["env"] or []) if any(z in e for z in ("ZZM3W43","ZZXYZ43","ZZGH43","ZZGL43","ZZRPG43","ZZXH43","ZZCREDPW43")))')"
chk "C43 no child the script started holds a caller token or header value in its environment" "$c43n" 0
# round 14: on a failure, name each offending process (ppid, first 4 argv words, variable NAMES; never a value)
[ "$c43n" = 0 ] || npq "$D/p43.json" '"\n".join("C43 offender ppid=%s argv=%s names=%s" % (s["ppid"], s["argv"][:4], sorted(e.split("=", 1)[0] for e in (s["env"] or []) if any(z in e for z in ("ZZM3W43","ZZXYZ43","ZZGH43","ZZGL43","ZZRPG43","ZZXH43","ZZCREDPW43")))) for s in d["samples"] if not ("run43.sh" in " ".join(s["argv"]) or s["argv"] == ["sleep", "1.43"] or any(a.endswith("tag_and_release.sh") for a in s["argv"][:2])) and any(any(z in e for z in ("ZZM3W43","ZZXYZ43","ZZGH43","ZZGL43","ZZRPG43","ZZXH43","ZZCREDPW43")) for e in (s["env"] or [])))'
[ "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if not ("run43.sh" in " ".join(s["argv"]) or s["argv"] == ["sleep", "1.43"] or any(a.endswith("tag_and_release.sh") for a in s["argv"][:2])) and s["env"] is not None)')" -ge 2 ] && ok "C43 children of the script were checked (control needle)" || bad "C43 children of the script were checked (control needle)"
[ "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if s["argv"] == ["sleep", "1.43"] and any("ZZM3W43ENV" in e for e in (s["env"] or [])))')" -ge 1 ] && ok "C43 the instrument sees a token in an environment (positive needle: the "sleep 1.43" child of the wrapper)" || bad "C43 the instrument sees a token in an environment (positive needle)"
# round 7 (L1 L2): the tag script re-executes itself with an empty environment (argv[0] rc-clean-env)
[ "$(npq "$D/p43.json" 'sum(1 for s in d["samples"] if s["argv"][:1] == ["rc-clean-env"] and s["env"] is not None)')" -ge 1 ] && ok "C43 the re-executed tag script was sampled (control needle)" || bad "C43 the re-executed tag script was sampled (control needle)"
chk "C43 the re-executed tag script has an empty environment" "$(npq "$D/p43.json" 'sum(len(s["env"]) for s in d["samples"] if s["argv"][:1] == ["rc-clean-env"] and s["env"] is not None)')" 0
chk "C43 the hung authenticated fetch ends at the deadline: exit 1" "$(npq "$D/p43.json" 'd["rc"]')" 1
chk "C43 no git process of the run is left" "$(npq "$D/p43.json" 'len(d["leftover"])')" 0
# round 14 (F2): the same run with a "git" shim first on the caller PATH that lives 0.6 s before it runs the real
# git, so every git the caller environment starts is sampled in every run (12 passes of 50 ms), not only under load.
# With the round-13 wrapper this run failed 3 of 3 (C43b got '12'/'18', want '0'); the control needle shows the shim
# was sampled, so a pass here is not a blind instrument.
mkdir -p "$D/shim43"; printf '#!/bin/sh\nsleep 0.6\nexec %s "$@"\n' "$(command -v git)" >"$D/shim43/git"; chmod +x "$D/shim43/git"
env "${ENV43[@]}" PATH="$D/shim43:$PATH" RELEASE_NET_TIMEOUT=4 python3 -I "$NP" drive auth "$MK43" "$D/p43b.json" -- sh "$D/run43.sh" "$D/w" "$S" "$TAG" "$REL" >/dev/null 2>&1
[ "$(npq "$D/p43b.json" 'sum(1 for s in d["samples"] if any(a.endswith("/shim43/git") for a in s["argv"][:2]))')" -ge 1 ] && ok "C43b the slowed wrapper git was sampled (control needle)" || bad "C43b the slowed wrapper git was sampled (control needle)"
c43b="$(npq "$D/p43b.json" 'sum(1 for s in d["samples"] if not ("run43.sh" in " ".join(s["argv"]) or s["argv"] == ["sleep", "1.43"] or any(a.endswith("tag_and_release.sh") for a in s["argv"][:2])) for e in (s["env"] or []) if any(z in e for z in ("ZZM3W43","ZZXYZ43","ZZGH43","ZZGL43","ZZRPG43","ZZXH43","ZZCREDPW43")))')"
chk "C43b no child holds a caller token or header value, every caller-started git visible" "$c43b" 0
[ "$c43b" = 0 ] || npq "$D/p43b.json" '"\n".join("C43b offender ppid=%s argv=%s" % (s["ppid"], s["argv"][:4]) for s in d["samples"] if not ("run43.sh" in " ".join(s["argv"]) or s["argv"] == ["sleep", "1.43"] or any(a.endswith("tag_and_release.sh") for a in s["argv"][:2])) and any(any(z in e for z in ("ZZM3W43","ZZXYZ43","ZZGH43","ZZGL43","ZZRPG43","ZZXH43","ZZCREDPW43")) for e in (s["env"] or [])))'
chk "C43b no git process of the run is left" "$(npq "$D/p43b.json" 'len(d["leftover"])')" 0
git -C "$D/w" config --unset credential.helper
# C44 (K3) the environment of timeout, git, gh, glab and the gitea publisher: a caller's M3W_GITEA_TOKEN reaches
# the publisher only; GH_TOKEN, GITLAB_TOKEN, any other *_TOKEN and _rpg_tok reach nothing. Recorders on PATH write
# each child's environment and then exec the real command (or the unit-class gh/glab/publisher doubles).
mkg c44; mkdir -p "$W/envbin"
for c in git timeout; do printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nenv >>"$ENVLOG.%s"\nexec "%s" "$@"\n' "$c" "$(command -v "$c")" >"$W/envbin/$c"; done
for c in gh glab; do printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nenv >>"$ENVLOG.%s"\nexec "%s" "$@"\n' "$c" "$W/bin/$c" >"$W/envbin/$c"; done
chmod +x "$W/envbin/"*
sed -i '2i env >>"$ENVLOG.pub"' "$D/w/scripts/release_publish_gitea.sh"; ( cd "$D/w" && "${G[@]}" commit -q -am envrec ); REL="$(git -C "$D/w" rev-parse HEAD)"
OUT="$(cd "$D/w" && ENVLOG="$D/env" STUB_LOG="$D/stub.log" STUB_STATE="$D/stub.state" RELEASE_ENV_KEEP="ENVLOG STUB_LOG STUB_STATE" PATH="$W/envbin:$PATH" \
  M3W_GITEA_TOKEN=ZZM3W44ENV GH_TOKEN=ZZGH44ENV GITLAB_TOKEN=ZZGL44ENV XYZ_TOKEN=ZZXYZ44ENV _rpg_tok=ZZRPG44ENV \
  bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --release github:r1:acc/one --release gitlab:r2:grp/two --release "$GSPEC" 2>&1)"; RC=$?
chk "C44 run with every kind of release: exit 0" "$RC" 0
for c in git timeout gh glab pub; do [ -s "$D/env.$c" ] && ok "C44 the environment of $c was recorded (control needle)" || bad "C44 the environment of $c was recorded (control needle)"; done
grep -q '^M3W_GITEA_TOKEN=ZZM3W44ENV$' "$D/env.pub" && ok "C44 the publisher receives M3W_GITEA_TOKEN (the intended child)" || bad "C44 the publisher receives M3W_GITEA_TOKEN (the intended child)"
for c in git timeout gh glab; do grep -q 'ZZM3W44\|ZZGH44\|ZZGL44\|ZZXYZ44\|ZZRPG44' "$D/env.$c" && bad "C44 no caller token in the environment of $c" || ok "C44 no caller token in the environment of $c"; done
grep -q 'ZZGH44\|ZZGL44\|ZZXYZ44\|ZZRPG44' "$D/env.pub" && bad "C44 the publisher receives no other caller token" || ok "C44 the publisher receives no other caller token"
# C45 (X15) the tag script switches an inherited xtrace off at once: under bash -x, and with SHELLOPTS=xtrace
# exported, at most the one "+ set +x" trace line appears. Control: bash -x of a two-line script does trace.
printf 'true\ntrue\n' >"$D/two.sh"; [ "$(bash -x "$D/two.sh" 2>&1 | grep -c '^+')" -ge 2 ] && ok "C45 control: bash -x traces (instrument sees trace lines)" || bad "C45 control: bash -x traces"
mk c45; OUT="$(cd "$D/w" && bash -x "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "C45 bash -x dry run: exit 0" "$RC" 0
[ "$(printf '%s\n' "$OUT" | grep -c '^+')" -le 1 ] && ok "C45 bash -x: at most one trace line" || bad "C45 bash -x: $(printf '%s\n' "$OUT" | grep -c '^+') trace lines"
OUT="$(cd "$D/w" && env SHELLOPTS=xtrace bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"
[ "$(printf '%s\n' "$OUT" | grep -c '^+')" -le 1 ] && ok "C45 SHELLOPTS=xtrace: at most one trace line" || bad "C45 SHELLOPTS=xtrace: $(printf '%s\n' "$OUT" | grep -c '^+') trace lines"
# C46 (X17) only a line that STARTS with "release_publish_gitea: " is the publisher's own; the same text inside
# another line (curl, git) is not printed
mkg c46; sed -i 's/^  owncred) /  notown) echo "curl: ZZNOTOWN46 release_publish_gitea: ZZPAYLOAD46" >\&2; echo "release_publish_gitea: API failure" >\&2; exit 4 ;;\n  owncred) /' "$D/w/scripts/release_publish_gitea.sh"
( cd "$D/w" && "${G[@]}" commit -q -am notown ); REL="$(git -C "$D/w" rev-parse HEAD)"
GITEA_MODE=notown run --release "$GSPEC"
printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC failed rc=4: release_publish_gitea: API failure" && ok "C46 the own line is printed (positive needle)" || bad "C46 the own line is printed (positive needle): $OUT"
printf '%s\n' "$OUT" | grep -q 'ZZPAYLOAD46\|ZZNOTOWN46' && bad "C46 a line that only contains the prefix is not printed" || ok "C46 a line that only contains the prefix is not printed"
# C47 (X7) every network git command carries the low-speed bound (http.lowSpeedLimit=1000, http.lowSpeedTime=60)
mk c47; printf '#!/bin/sh\n[ -r "${0%%/*}/../.stubenv" ] && . "${0%%/*}/../.stubenv"\nfor a in "$@"; do case "$a" in fetch|push|ls-remote) printf "%%s\\n" "$*" >>"$NETLOG"; break;; esac; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/netbin/git"; chmod +x "$W/netbin/git"
: >"$D/net.log"; OUT="$(cd "$D/w" && RELEASE_ENV_KEEP=NETLOG PATH="$W/netbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C47 run: exit 0" "$RC" 0
[ "$(grep -c . "$D/net.log")" -ge 6 ] && ok "C47 network git commands were recorded (control needle)" || bad "C47 network git commands were recorded (control needle)"
chk "C47 every network git command has both low-speed settings" "$(grep -vc -- '-c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 ' "$D/net.log")" 0
# C48 (round 7, L1 L2) the environment of EVERY child is built from the allow-list, whatever the caller exports:
# entries whose names are not shell identifiers (bash cannot un-export them), an inherited allexport
# (SHELLOPTS=allexport, bash -a) and caller token variables. Recorders (tests/release/env_census.py) read each
# child's /proc/$$/environ, which lists every entry, and the parent's command line. A child of the tag script, of
# its re-execution "rc-clean-env" and of timeout is checked; the publisher call (bash) may have M3W_GITEA_TOKEN.
# Control needle: a plain bash child of an env -i shell with the dirty entries is a finding for each of them.
mkg c48; R48="$W/rec48"; mkdir -p "$R48"; E48="$D/env48"
PATH="$W/bin:$PATH" python3 -I "$HERE/env_census.py" mk "$R48" "$E48" git timeout gh glab bash sed awk grep date mktemp cat tr sort head rm >/dev/null
TOB="$(command -v timeout)"; BASHB="$(command -v bash)"   # absolute: the suite's own timeout and bash are not recorded
: >"$E48"; env -i "${ENV_DIRTY[@]}" PATH="$R48:$PATH" "$BASHB" -c 'git --version >/dev/null; :' </dev/null >/dev/null 2>&1 7</dev/null
o48="$(python3 -I "$HERE/env_census.py" check "$E48" --parent bash --allow PATH PWD SHLVL _ --marker $ENV_MARKERS)"
case "$o48" in *"'BAD-NAME'"*"'npm_config_"*) ok "C48 control: the census sees names that are not identifiers" ;; *) bad "C48 control: census blind: $o48" ;; esac
case "$o48" in *"'LC_ZZTOKEN' is not on the allow-list"*) ok "C48 control (N1): LC_ZZTOKEN is a finding (no name prefix)" ;; *) bad "C48 control (N1): LC_ZZTOKEN not seen" ;; esac
case "$o48" in *"file descriptor 7 is inherited"*) ok "C48 control (N3): an inherited descriptor is a finding" ;; *) bad "C48 control (N3): the descriptor census is blind" ;; esac
for how in shellopts dasha; do
  : >"$E48"; rm -f "$D/stub.state"
  if [ "$how" = shellopts ]; then set -- env "${ENV_DIRTY[@]}" SHELLOPTS=allexport "$TOB" 60 "$BASHB" "$S"; else set -- env "${ENV_DIRTY[@]}" "$TOB" 60 "$BASHB" -a "$S"; fi
  OUT="$(cd "$D/w" && PATH="$R48:$PATH" STUB_LOG="$D/stub.log" STUB_STATE="$D/stub.state" M3W_GITEA_TOKEN=ZZM3W48ENV XYZ_TOKEN=ZZXYZ48ENV _rpg_tok=ZZRPG48ENV \
    "$@" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --release github:r1:acc/one --release gitlab:r2:grp/two --release "$GSPEC" </dev/null 2>&1 7</dev/null)"; RC=$?
  set --
  chk "C48 $how: run with every kind of release: exit 0" "$RC" 0
  for c in git timeout gh glab bash; do grep -qx "== $c" "$E48" && ok "C48 $how: $c was recorded (control needle)" || bad "C48 $how: $c was recorded (control needle)"; done
  o48="$(python3 -I "$HERE/env_census.py" check "$E48" --allow $ENV_ALLOW $RELEASE_ENV_KEEP --allow-fd 3 --extra bash=M3W_GITEA_TOKEN --marker ZZM3W48 ZZXYZ48 ZZRPG48 $ENV_MARKERS --min 8)"; r48=$?
  [ "$r48" -eq 0 ] && ok "C48 $how: no child has a name outside the allow-list or a marker ($(printf '%s\n' "$o48" | tail -n 1))" || bad "C48 $how: $(printf '%s\n' "$o48" | head -n 4 | tr '\n' ' ')"
  # round 11 (rc_net): the network children (git, timeout, gh, glab) have only the names of the network allow-list
  # (NET_ALLOW, the test's own copy): no RELEASE_ENV_KEEP name (STUB_LOG, STUB_STATE), no locale, USER or TERM
  o48="$(python3 -I "$HERE/env_census.py" check "$E48" --cmd git timeout gh glab --allow $NET_ALLOW --allow-fd 3 --marker ZZM3W48 ZZXYZ48 ZZRPG48 $ENV_MARKERS --min 4)"; r48=$?
  [ "$r48" -eq 0 ] && ok "C48 $how: every network child has only the network allow-list ($(printf '%s\n' "$o48" | tail -n 1))" || bad "C48 $how net: $(printf '%s\n' "$o48" | head -n 4 | tr '\n' ' ')"
done
# C52 (round 11): the badge computer runs git, so the tag script starts it through rc_net too. A badge-computer
# double committed at the release commit records its start environment (/proc/$$/environ: every entry, nothing the
# double's own shell adds) into a file named in the double itself (it gets no RELEASE_ENV_KEEP name). Control
# needle: the double ran (the record exists) and it has LC_ALL=C (the rc_net constant).
mk c52; mkdir -p "$D/w/scripts/badges"
printf '#!/usr/bin/env bash
tr "\\0" "\\n" </proc/$$/environ >"%s"
exit 0
' "$D/badge.env" >"$D/w/scripts/badges/compute_badges.sh"
( cd "$D/w" && "${G[@]}" add scripts/badges && "${G[@]}" commit -q -m badges ); REL="$(git -C "$D/w" rev-parse HEAD)"
OUT="$(cd "$D/w" && LANG=C.UTF-8 USER=zzc52 TERM=xterm KEEPME=ZZFAKE-keep52 RELEASE_ENV_KEEP="STUB_LOG STUB_STATE KEEPME" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --dry-run 2>&1)"; RC=$?
chk "C52 dry run with the badge check: exit 0" "$RC" 0
[ -s "$D/badge.env" ] && ok "C52 the badge computer ran (control needle)" || bad "C52 the badge computer ran (control needle): $(printf '%s\n' "$OUT" | tail -n 2 | tr '\n' ' ')"
grep -qx 'LC_ALL=C' "$D/badge.env" && ok "C52 the badge computer has LC_ALL=C (rc_net)" || bad "C52 the badge computer has no LC_ALL=C"
x52=""; for n in $(cut -d= -f1 "$D/badge.env" 2>/dev/null); do case " $NET_ALLOW " in *" $n "*) ;; *) x52="$x52 $n" ;; esac; done
chk "C52 every name of the badge computer is on NET_ALLOW" "${x52:-none}" none
grep -q 'ZZFAKE-keep52\|zzc52' "$D/badge.env" && bad "C52 a caller value reaches the badge computer" || ok "C52 no caller value reaches the badge computer"
# C50 (round 9, F1 F2 of the round-8 review): inherited descriptors of 3, 5 and 6 digits (300, 12345, 100000) reach
# no child of the tag script (round 8 closed only numbers of at most four digits). Control needle: the census lists
# all of them for a plain bash child.
if nofile_room; then
  : >"$E48"; env -i PATH="$R48:$PATH" "$BASHB" -c 'git --version >/dev/null; :' </dev/null >/dev/null 2>&1 7</dev/null 300</dev/null 12345</dev/null 100000</dev/null
  o48="$(python3 -I "$HERE/env_census.py" check "$E48" --parent bash --allow PATH PWD SHLVL _)"
  for d in 7 300 12345 100000; do case "$o48" in *"file descriptor $d is inherited"*) ok "C50 control: descriptor $d is a finding for a plain child" ;; *) bad "C50 control: descriptor $d not seen by the census" ;; esac; done
  mkg c50; : >"$E48"; rm -f "$D/stub.state"
  OUT="$(cd "$D/w" && PATH="$R48:$PATH" STUB_LOG="$D/stub.log" STUB_STATE="$D/stub.state" M3W_GITEA_TOKEN=ZZM3W50ENV "$TOB" 60 "$BASHB" "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check \
    --release github:r1:acc/one --release gitlab:r2:grp/two --release "$GSPEC" </dev/null 2>&1 7</dev/null 300</dev/null 12345</dev/null 100000</dev/null)"; RC=$?
  chk "C50 run with descriptors 7 300 12345 100000: exit 0" "$RC" 0
  for c in git gh glab; do grep -qx "== $c" "$E48" && ok "C50 $c was recorded (control needle)" || bad "C50 $c was recorded (control needle)"; done
  o48="$(python3 -I "$HERE/env_census.py" check "$E48" --allow $ENV_ALLOW $RELEASE_ENV_KEEP --allow-fd 3 --extra bash=M3W_GITEA_TOKEN --min 8)"; r48=$?
  [ "$r48" -eq 0 ] && ok "C50 no child of the tag script inherits a descriptor of 1, 3, 5 or 6 digits ($(printf '%s\n' "$o48" | tail -n 1))" || bad "C50 F1: $(printf '%s\n' "$o48" | grep FINDING | sort -u | head -n 4 | tr '\n' ' ')"
else skp "C50 descriptors of 5 and 6 digits: $NOFILE_WHY"; fi


# C49 (round 7, L3) a network git that IGNORES SIGTERM (a unit-class double: the sh loop and its sleep inherit
# the ignored disposition) still ends: timeout(1) sends TERM at RELEASE_NET_TIMEOUT=2 and KILL 10 s later (-k 10),
# the abort carries git exit 137 with the reason class "timeout", and no process of the double is left. RED with
# "-k 10" removed (the run hangs until the test's outer bound of 45 s) and with 137 not classed as timeout.
# The output goes to a FILE, not to $(...): a surviving double would hold the write end of a command
# substitution's pipe and block the suite until it ends (§11.4.201(12), the fifth footgun); with a file the
# suite goes on, measures the time and kills the leftovers below.
mk c49; H49="$D/hang49"; mkdir -p "$H49"
printf '#!/bin/sh
for a in "$@"; do case "$a" in fetch|ls-remote|push) trap "" TERM; while :; do sleep 1; done ;; esac; done
exec "%s" "$@"
' "$REALGIT" >"$H49/git"; chmod +x "$H49/git"
t49=$SECONDS
(cd "$D/w" && RELEASE_NET_TIMEOUT=2 PATH="$H49:$PATH" timeout -k 5 45 bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run) >"$D/o49" 2>&1 </dev/null; RC=$?
OUT="$(cat "$D/o49")"
e49=$((SECONDS - t49))
l49=""; for q in /proc/[0-9]*; do q="${q#/proc/}"; [ "$q" -gt 1 ] 2>/dev/null || continue; tr '\0' ' ' <"/proc/$q/cmdline" 2>/dev/null | grep -qF -- "$H49/git" && l49="$l49 $q"; done
chk "C49 a TERM-ignoring network git: exit 1" "$RC" 1
[ "$e49" -lt 30 ] && ok "C49 the run ends within the deadline + the kill delay + 16 s (${e49}s)" || bad "C49 the run ends within the deadline + the kill delay + 16 s (${e49}s)"
[ "$e49" -ge 10 ] && ok "C49 the double outlived the TERM (control: ${e49}s >= 10 s)" || bad "C49 the double outlived the TERM (control: ${e49}s)"
printf '%s\n' "$OUT" | grep -q '^ABORT .*(git exit 137, reason class: timeout' && ok "C49 the abort says git exit 137, reason class timeout" || bad "C49 the abort says git exit 137, reason class timeout: $(printf '%s\n' "$OUT" | grep '^ABORT' | head -c 200)"
chk "C49 no process of the double is left" "${l49:-none}" none
for q in $l49; do [ "$q" -gt 1 ] && kill -KILL "$q" 2>/dev/null; done   # own leftovers only (pids whose argv holds this case's double)

# ---- CON-416: the GitLab leg of --prerelease (GitLab and glab 1.129.0 have no pre-release flag; review of
# bundle ed50c71e, findings F1-F9 and survivors M03 M06 M11 M13 M15 M18 M20; re-applied on the fix227 tooling) ----
GLMARK='**PROVISIONAL pre-release.** GitLab has no pre-release flag: this line, the release title and, with an upcoming date, the Upcoming Release badge are its only marking. It is not a final release.'
FUT="$(date -u -d '+30 days' +%Y-%m-%dT%H:%M:%SZ)"; FUTOFF="$(date -u -d '+31 days' +%Y-%m-%dT%H:%M:%S)+02:00"
glst() { cat "$D/stub.state.$1" 2>/dev/null; }
outhas() { if printf '%s\n' "$OUT" | grep -qE -- "$2"; then ok "$1"; else bad "$1 (no line matching /$2/: $(printf '%s\n' "$OUT" | grep -E '^(FAIL|GAP|PRERELEASE|RESULT)' | head -n 4 | tr '\n' '|' | head -c 300))"; fi; }
# GL1 --prerelease on GitLab: name prefixed, description starts with the fixed mark, --no-update, read back MARKED, exit 0
mk gl1; run --prerelease --release gitlab:r1:grp/one
chk "GL1 exit 0" "$RC" 0
chk "GL1 name prefixed PROVISIONAL" "$(glst glname)" "PROVISIONAL pre-release: $TAG"
chk "GL1 notes start with the mark" "$(glst glfirst)" "$GLMARK"
grep -q "glab release create $TAG -R grp/one --ref $REL .*--no-update" "$D/stub.log" && ok "GL1 glab create gets --no-update" || bad "GL1 glab create gets --no-update"
grep -q -- '--released-at' "$D/stub.log" && bad "GL1 no --released-at without --gitlab-released-at" || ok "GL1 no --released-at without --gitlab-released-at"
grep -q "glab api --hostname gitlab.com projects/grp%2Fone/releases/$TAG" "$D/stub.log" && ok "GL1 read back through glab api on the pinned host" || bad "GL1 read back through glab api on the pinned host"
outhas "GL1 PRERELEASE MARKED line" '^PRERELEASE gitlab:r1:grp/one MARKED title\+description'
printf '%s\n' "$OUT" | grep -q 'is not empty and was kept' && bad "GL1 the run directory (with the marked notes copy) is removed at exit" || ok "GL1 the run directory (with the marked notes copy) is removed at exit"
# GL2 a title that already says PROVISIONAL is not prefixed twice (survivor M06)
mk gl2; run --prerelease --title "$TAG PROVISIONAL pre-release" --release gitlab:r1:grp/one
chk "GL2 exit 0" "$RC" 0; chk "GL2 title kept, no double prefix" "$(glst glname)" "$TAG PROVISIONAL pre-release"
# GL3 a final release: no mark, no date, no read-back, --no-update still given
mk gl3; run --release gitlab:r1:grp/one
chk "GL3 exit 0" "$RC" 0; chk "GL3 name is the title" "$(glst glname)" "$TAG"
chk "GL3 notes are the changelog section" "$(glst glfirst)" "## $TAG — 2026-01-01 — PROVISIONAL pre-release"
grep -q 'glab api' "$D/stub.log" && bad "GL3 no read-back for a final release" || ok "GL3 no read-back for a final release"
grep -q 'glab release create.*--no-update' "$D/stub.log" && ok "GL3 --no-update on a final release" || bad "GL3 --no-update on a final release"
# GL4 an upcoming date (Z form): passed as --released-at, read back upcoming_release=true and the same time
mk gl4; run --prerelease --gitlab-released-at "$FUT" --release gitlab:r1:grp/one
chk "GL4 exit 0" "$RC" 0; chk "GL4 --released-at passed" "$(glst glat)" "$FUT"
outhas "GL4 upcoming read back" "^PRERELEASE gitlab:r1:grp/one upcoming_release=true released_at=${FUT%Z}\\.000Z "
# GL5 the offset form is accepted and compared as the same instant (survivor M03)
mk gl5; run --prerelease --gitlab-released-at "$FUTOFF" --release gitlab:r1:grp/one
chk "GL5 offset form exit 0" "$RC" 0; chk "GL5 offset form passed verbatim" "$(glst glat)" "$FUTOFF"
outhas "GL5 offset form read back as the same instant" '^PRERELEASE gitlab:r1:grp/one upcoming_release=true '
# GL6 usage errors: exit 2 before any write (no local tag, no glab call)
for a in "--gitlab-released-at $FUT --release gitlab:r1:grp/one" \
         "--prerelease --gitlab-released-at 2026-12-31 --release gitlab:r1:grp/one" \
         "--prerelease --gitlab-released-at 2026-02-30T00:00:00Z --release gitlab:r1:grp/one" \
         "--prerelease --gitlab-released-at 2020-01-01T00:00:00Z --release gitlab:r1:grp/one" \
         "--prerelease --gitlab-released-at $FUT --release github:r1:acc/one" \
         "--prerelease --gitlab-released-at $FUT"; do
  mk gl6; read -r -a av <<<"$a"; run "${av[@]}"
  chk "GL6 usage exit 2: $a" "$RC" 2; chk "GL6 no tag: $a" "$(ltag)" no
  [ -s "$D/stub.log" ] && bad "GL6 no glab or gh call: $a" || ok "GL6 no glab or gh call: $a"
done
mk gl6b; run --prerelease --gitlab-released-at "2026-12-31Tzz https://u:ZZGLPW@h/" --release gitlab:r1:grp/one
chk "GL6b bad value exit 2" "$RC" 2; printf '%s\n' "$OUT" | grep -q ZZGLPW && bad "GL6b a bad value is not echoed" || ok "GL6b a bad value is not echoed"
# GL7 the read-back fails: a GAP (exit 5), never MARKED (survivor M11)
mk gl7; echo 'GLAPI_MODE=fail' >>"$W/.stubenv"; run --prerelease --release gitlab:r1:grp/one
chk "GL7 api failure exit 5" "$RC" 5; outhas "GL7 GAP readback unconfirmed" '^GAP RELEASE gitlab:r1:grp/one PRERELEASE-READBACK UNCONFIRMED'
printf '%s\n' "$OUT" | grep -q '^PRERELEASE .*MARKED' && bad "GL7 not reported MARKED" || ok "GL7 not reported MARKED"
# GL8 the read-back is not JSON: a FAIL (survivor M18)
mk gl8; echo 'GLAPI_MODE=junk' >>"$W/.stubenv"; run --prerelease --release gitlab:r1:grp/one
chk "GL8 unparsable exit 1" "$RC" 1; outhas "GL8 FAIL unparsable" '^FAIL RELEASE gitlab:r1:grp/one PRERELEASE-READBACK UNPARSABLE'
# GL9 the name or the first description line lost the mark: a FAIL
mk gl9; echo 'GLAPI_MODE=strip-name' >>"$W/.stubenv"; run --prerelease --release gitlab:r1:grp/one
chk "GL9 name without PROVISIONAL exit 1" "$RC" 1; outhas "GL9 FAIL mark missing" '^FAIL RELEASE gitlab:r1:grp/one PRERELEASE-MARK MISSING'
mk gl9b; echo 'GLAPI_MODE=strip-desc' >>"$W/.stubenv"; run --prerelease --release gitlab:r1:grp/one
chk "GL9b first line without the mark exit 1" "$RC" 1; outhas "GL9b FAIL mark missing" '^FAIL RELEASE gitlab:r1:grp/one PRERELEASE-MARK MISSING'
# GL10 an upcoming date not read back as upcoming, or read back as another time: a GAP
mk gl10; echo 'GLAPI_MODE=upcoming-false' >>"$W/.stubenv"; run --prerelease --gitlab-released-at "$FUT" --release gitlab:r1:grp/one
chk "GL10 upcoming false exit 5" "$RC" 5; outhas "GL10 GAP upcoming unconfirmed" '^GAP RELEASE gitlab:r1:grp/one UPCOMING UNCONFIRMED'
mk gl10b; echo 'GLAPI_MODE=wrong-date' >>"$W/.stubenv"; run --prerelease --gitlab-released-at "$FUT" --release gitlab:r1:grp/one
chk "GL10b other time exit 5" "$RC" 5; outhas "GL10b GAP date differs" '^GAP RELEASE gitlab:r1:grp/one UPCOMING DATE DIFFERS .*released_at=2099-01-01T00:00:00.000Z'
# GL11 a server value that is not an ISO time is never printed raw (S4 of the review)
mk gl11; echo 'GLAPI_MODE=inject-date' >>"$W/.stubenv"; run --prerelease --gitlab-released-at "$FUT" --release gitlab:r1:grp/one
chk "GL11 injected released_at exit 5" "$RC" 5; printf '%s\n' "$OUT" | grep -q 'ZZINJECTED' && bad "GL11 server text not printed" || ok "GL11 server text not printed"
outhas "GL11 NOT-AN-ISO-TIME printed instead" 'released_at=NOT-AN-ISO-TIME'
# GL12 a kept release is read back on a --prerelease re-run (an unmarked kept release is a FAIL)
mk gl12; run --release gitlab:r1:grp/one; : >"$D/stub.log"; run --prerelease --release gitlab:r1:grp/one
chk "GL12 kept unmarked release exit 1" "$RC" 1; outhas "GL12 kept" '^RELEASE gitlab:r1:grp/one already exists \(kept\)'
outhas "GL12 FAIL mark missing on the kept release" '^FAIL RELEASE gitlab:r1:grp/one PRERELEASE-MARK MISSING'
grep -q 'glab release create' "$D/stub.log" && bad "GL12 the kept release is not re-created" || ok "GL12 the kept release is not re-created"
# GL13 dry run: only READ-ONLY glab and gh calls (the rehearsal D3 probes: auth status, api, release view; no create,
# no edit, no delete); the marking plan line only on the GitLab spec (survivors M13, M15); the GitHub plan line states
# the pre-release flag (rehearsal D4)
mk gl13; run --prerelease --gitlab-released-at "$FUT" --release gitlab:r1:grp/one --release github:r1:acc/one --dry-run
chk "GL13 dry run exit 0" "$RC" 0
[ -s "$D/stub.log" ] && ok "GL13 the dry run probes the platforms (positive needle: the doubles were called)" || bad "GL13 the dry run probes the platforms (no call recorded)"
gl13w="$(grep -vE '^(gh|glab) (auth status|api (--hostname [^ ]+ )?[^ ]+( --jq \.id)?|release view [^ ]+ -R [^ ]+)$' "$D/stub.log")"
[ -z "$gl13w" ] && ok "GL13 dry run calls only read-only glab and gh subcommands" || bad "GL13 dry run calls only read-only glab and gh subcommands (got: ${gl13w:0:200})"
outhas "GL13 gitlab plan line names the marking" "^PLAN release gitlab:r1:grp/one prerelease=marked-by-title-and-description upcoming=$FUT\$"
outhas "GL13 github plan line states the pre-release flag" '^PLAN release github:r1:acc/one prerelease=flag$'
# GL14 glab not authenticated: SKIPPED-NO-TOKEN gap, no create (survivor M20)
mk gl14; echo 'GLAB_AUTH=fail' >>"$W/.stubenv"; run --prerelease --release gitlab:r1:grp/one
chk "GL14 no auth exit 5" "$RC" 5; outhas "GL14 GAP skipped no token" '^GAP RELEASE gitlab:r1:grp/one SKIPPED-NO-TOKEN'
grep -q 'glab release create' "$D/stub.log" && bad "GL14 no create without auth" || ok "GL14 no create without auth"
# GL15 the read-back is bounded by RELEASE_NET_TIMEOUT through nt (S2 of the review): a hang is a GAP, class timeout
mk gl15; echo 'GLAPI_MODE=hang' >>"$W/.stubenv"; t0=$SECONDS; RELEASE_NET_TIMEOUT=3 run --prerelease --release gitlab:r1:grp/one
chk "GL15 hang exit 5" "$RC" 5; outhas "GL15 GAP with reason class timeout" '^GAP RELEASE gitlab:r1:grp/one PRERELEASE-READBACK UNCONFIRMED .*reason class: timeout'
[ $((SECONDS - t0)) -lt 25 ] && ok "GL15 bounded (well under the 30 s hang)" || bad "GL15 bounded ($((SECONDS - t0)) s)"
# GL16 every glab call site of the script goes through nt (the timeout wrapper): the sites of the network-spawn gate
# (channel_census.py netgate --sites, the parser of C53, so a glab inside a message string is no site); control needle:
# the number of glab sites
g16py="$(command -v python3)"
o16="$(env -i PATH=/nonexistent LANG=C.UTF-8 "$g16py" -I "$HERE/channel_census.py" netgate --pin "$HERE/netgate_pin.tsv" --analyser-only --sites "$S" "$(dirname "$S")/redact_cut.sh" 2>&1)"
gl16n="$(printf '%s\n' "$o16" | awk -F '\t' '$1=="SITE" && $4=="glab"' | wc -l | tr -d ' ')"
gl16="$(printf '%s\n' "$o16" | awk -F '\t' '$1=="SITE" && $4=="glab" && $5!="nt"' | wc -l | tr -d ' ')"
chk "GL16 no glab call site outside nt" "$gl16" 0; [ "$gl16n" -ge 5 ] && ok "GL16 $gl16n glab call sites, all through nt (control: at least 5)" || bad "GL16 glab call sites ($gl16n)"
# GL17 the notes copy lives in the run directory (no second temp file, no second EXIT trap; S1 of the review)
grep -vE '^[[:space:]]*#' "$S" | grep -c 'trap .* EXIT' | grep -qx 1 && ok "GL17 one EXIT trap" || bad "GL17 one EXIT trap"
grep -q 'GL_NOTES="$RUNDIR/glnotes"' "$S" && ok "GL17 marked notes in the run directory" || bad "GL17 marked notes in the run directory"

# ---- CON-423 (rehearsal of the v73.4 cut, 2026-11-16, REHEARSAL_REPORT.md D3 D4 D10): the dry run probes every release
# leg read-only and prints its would-be status; the GitHub plan line states the pre-release flag; --remotes names one
# remote per distinct repository (URL identity of the push URLs, and the GitHub repository id for github.com URLs) ----
nolog() { [ -z "$(grep -E 'release (create|edit|delete|upload)|repo (create|edit|delete)' "$D/stub.log")" ]; }
# RH1 (D4) the plan line of every forge states the pre-release handling, with and without --prerelease
mk rh1; run --release github:r1:acc/one --release gitlab:r1:grp/one --dry-run
chk "RH1 no --prerelease: exit 0" "$RC" 0
outhas "RH1 github plan line: prerelease=none" '^PLAN release github:r1:acc/one prerelease=none$'
outhas "RH1 gitlab plan line: prerelease=none" '^PLAN release gitlab:r1:grp/one prerelease=none$'
mk rh1b; GITEA_LOOPBACK_TEST_TOKEN=ZZRH1TOK run --prerelease --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --release github:r1:acc/one --dry-run
outhas "RH1 gitea plan line: prerelease=flag" '^PLAN release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN prerelease=flag$'
outhas "RH1 github plan line: prerelease=flag" '^PLAN release github:r1:acc/one prerelease=flag$'
# RH2 (D3) all legs reachable: a would-create line per leg, exit 0, the unchanged OK result line, nothing written
mk rh2; run --prerelease --release github:r1:acc/one --release gitlab:r1:grp/one --dry-run
chk "RH2 exit 0" "$RC" 0; chk "RH2 RESULT OK" "$(last)" "RESULT: OK"
outhas "RH2 github probe: would create, repository id read" '^PROBE release github:r1:acc/one OK would-create \(gh auth status exit 0; repository id 42\)$'
outhas "RH2 gitlab probe: would create" '^PROBE release gitlab:r1:grp/one OK would-create \(glab auth status exit 0; project readable\)$'
grep -qx 'glab api --hostname gitlab.com projects/grp%2Fone' "$D/stub.log" && ok "RH2 the gitlab project is read on the pinned host" || bad "RH2 the gitlab project is read on the pinned host"
nolog && ok "RH2 no write call to any platform" || bad "RH2 no write call to any platform"
chk "RH2 no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -; chk "RH2 r1 untouched" "$(rmain r1)" "$BASE"
# RH3 (D3) gh not authenticated: a would-gap SKIPPED-NO-TOKEN with the exit code only; exit 5, RESULT GAPS dry-run
mk rh3; echo 'GH_AUTH=fail' >>"$W/.stubenv"; run --release github:r1:acc/one --dry-run
chk "RH3 exit 5" "$RC" 5; outhas "RH3 RESULT GAPS dry-run" '^RESULT: GAPS dry-run \(no tag created, nothing pushed; would-fail=0 would-gap=1\)$'
outhas "RH3 would-gap SKIPPED-NO-TOKEN with the exit code" '^PROBE release github:r1:acc/one WOULD-GAP SKIPPED-NO-TOKEN \(gh auth status exit 1\)$'
grep -q 'gh api' "$D/stub.log" && bad "RH3 no api call without authentication" || ok "RH3 no api call without authentication"
# RH4 (D3) a repository gh cannot read: a would-gap NOT-ACCESSIBLE
mk rh4; run --release github:r1:acc/none --dry-run
chk "RH4 exit 5" "$RC" 5; outhas "RH4 would-gap NOT-ACCESSIBLE" '^PROBE release github:r1:acc/none WOULD-GAP NOT-ACCESSIBLE '
# RH5 (D3) two GitHub specs of one repository id: the second would be deduplicated (no gap); an existing release is kept
mk rh5; echo "ghrel acc/one" >>"$D/stub.state"; run --release github:r1:acc/one --release github:r2:acc/alias --dry-run
chk "RH5 exit 0" "$RC" 0
outhas "RH5 existing release would be kept" '^PROBE release github:r1:acc/one OK would-keep \(release exists; repository id 42\)$'
outhas "RH5 same repository id: would be deduplicated" '^PROBE release github:r2:acc/alias OK would-deduplicate \(same repository id 42 as acc/one\)$'
# RH6 (D3) glab not authenticated: would-gap; a project glab cannot read: would-fail, exit 1, RESULT FAIL dry-run
mk rh6; echo 'GLAB_AUTH=fail' >>"$W/.stubenv"; run --release gitlab:r1:grp/one --dry-run
chk "RH6 glab no auth exit 5" "$RC" 5; outhas "RH6 would-gap SKIPPED-NO-TOKEN" '^PROBE release gitlab:r1:grp/one WOULD-GAP SKIPPED-NO-TOKEN \(glab auth status exit 1\)$'
mk rh6b; echo 'GLAPI_MODE=fail' >>"$W/.stubenv"; run --release gitlab:r1:grp/one --dry-run
chk "RH6 unreadable project exit 1" "$RC" 1; outhas "RH6 RESULT FAIL dry-run" '^RESULT: FAIL dry-run \(no tag created, nothing pushed; would-fail=1 would-gap=0\)$'
outhas "RH6 would-fail NOT-ACCESSIBLE" '^PROBE release gitlab:r1:grp/one WOULD-FAIL NOT-ACCESSIBLE '
mk rh6c; echo 'GLAPI_MODE=junk' >>"$W/.stubenv"; run --release gitlab:r1:grp/one --dry-run
chk "RH6 a project answer that is not a JSON object: exit 1" "$RC" 1; outhas "RH6 junk answer: would-fail" '^PROBE release gitlab:r1:grp/one WOULD-FAIL NOT-ACCESSIBLE '
# RH7 (D3) gitea: token presence only (never the value); its repository access cannot be probed (UNCONFIRMED, a would-gap)
mk rh7; GITEA_LOOPBACK_TEST_TOKEN= run --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run   # an empty value counts as not set (as in the publisher)
chk "RH7 no token exit 5" "$RC" 5; outhas "RH7 would-gap SKIPPED-NO-TOKEN" '^PROBE release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN WOULD-GAP SKIPPED-NO-TOKEN \(gitea token variable not set\)$'
mk rh7b; GITEA_LOOPBACK_TEST_TOKEN=ZZRH7GITEATOKEN run --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
chk "RH7 token set exit 5 (access unconfirmed)" "$RC" 5; outhas "RH7 token set: ACCESS UNCONFIRMED" '^PROBE release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN WOULD-GAP ACCESS-UNCONFIRMED \(token variable set'
# RH10 (D3) no token text reaches the output: the doubles print token-shaped text on auth status (control: it is in their stdout)
mk rh10; GH_TOKEN=ZZRH10GH GITLAB_TOKEN=ZZRH10GL GITEA_LOOPBACK_TEST_TOKEN=ZZRH10GT run --release github:r1:acc/one --release gitlab:r1:grp/one --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
printf '%s\n' "$OUT" | grep -qE 'ZZSTUB|ZZRH10' && bad "RH10 no token text in the output" || ok "RH10 no token text in the output (gh, glab, gitea legs probed)"
"$W/bin/gh" auth status 2>/dev/null | grep -q ZZSTUBGHTOKEN && ok "RH10 control: the gh double does print token text" || bad "RH10 control: the gh double does print token text"
# RH11 (D10) two remotes that push to one repository: refused before any write, the URL not shown (trailing slash and
# .git suffix do not make a second repository)
mk rh11; git -C "$D/w" config remote.r2.pushurl "${D}/r1.git/"; run --dry-run
chk "RH11 same repository by URL: exit 1" "$RC" 1
outhas "RH11 ABORT names both remotes" '^ABORT remotes r1 and r2 push to the same repository '
chk "RH11 no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -
mk rh11b; git -C "$D/w" config remote.r1.pushurl 'git@github.com:Acc/ZZURLMARK.git'; git -C "$D/w" config remote.r2.pushurl 'ssh://git@github.com:22/acc/zzurlmark'; run
chk "RH11 scp-style and ssh:// forms of one GitHub repository (case-folded): exit 1" "$RC" 1
outhas "RH11 real run aborts too" '^ABORT remotes r1 and r2 push to the same repository '
printf '%s\n' "$OUT" | grep -qi 'zzurlmark' && bad "RH11 the push URL is not shown" || ok "RH11 the push URL is not shown"
chk "RH11 r1 untouched by the aborted real run" "$(rmain r1)" "$BASE"
# RH12 (D10) a remote name listed twice is a usage error
mk rh12; OUT="$(cd "$D/w" && PATH="$W/bin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2 r1" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "RH12 repeated remote name: usage" "$RC" 2; outhas "RH12 names the repeated position" 'remote name number 3 in --remotes repeats an earlier name'
# RH13 (D10) a renamed GitHub repository: two URLs, one repository id: refused; control: two ids pass
mk rh13; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/alias.git'; run --dry-run
chk "RH13 one GitHub repository id behind two URLs: exit 1" "$RC" 1
outhas "RH13 ABORT names both remotes and the id" '^ABORT remotes r1 and r2 push to the same GitHub repository \(id 42;'
mk rh13b; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/two.git'; run --dry-run
chk "RH13 control: two GitHub repository ids: exit 0" "$RC" 0
# RH14 (D10) gh not authenticated: the id check is UNCONFIRMED (said so), the URL check still applies, the run goes on
mk rh14; echo 'GH_AUTH=fail' >>"$W/.stubenv"; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/alias.git'; run --dry-run
chk "RH14 exit 0" "$RC" 0; outhas "RH14 id check UNCONFIRMED" '^INFO GitHub remote identity by repository id UNCONFIRMED '
# RH15 (D10) a GitHub id that cannot be read for one remote is UNCONFIRMED for that remote, never a pass of the check
mk rh15; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/none.git'; run --dry-run
chk "RH15 exit 0" "$RC" 0; outhas "RH15 per-remote UNCONFIRMED" '^INFO remote r1: GitHub repository id UNCONFIRMED '
# RH16 (CON-423 review r1, M3) repo_key of the script under test, read out of it: an upper-case .GIT and a doubled
# slash are the same hosted repository; a LOCAL path keeps its .git and its case (/srv/repo.git and /srv/repo are two
# directories: folding them would be a false refusal), only its doubled and trailing slashes fold
rk_lib="$W/repo_key_fn.sh"
awk '/^repo_key\(\) \{/{f=1} f{print} f&&/^\}/{exit}' "$S" >"$rk_lib"
if grep -q '^repo_key() {' "$rk_lib" && grep -q '^}' "$rk_lib"; then
  rk() { ( . "$rk_lib"; repo_key "$1" ); }
  same() { [ "$(rk "$2")" = "$(rk "$3")" ] && ok "RH16 $1" || bad "RH16 $1 ($(rk "$2") vs $(rk "$3"))"; }
  differ() { [ "$(rk "$2")" != "$(rk "$3")" ] && ok "RH16 $1" || bad "RH16 $1 (both $(rk "$2"))"; }
  same "control: scp-style and https forms of one repository" 'git@github.com:acc/one.git' 'https://github.com/acc/one'
  same "upper-case .GIT suffix" 'ssh://git@GitHub.com:22/Acc/One.GIT' 'git@github.com:acc/one'
  same "doubled slash in the path" 'https://github.com//acc//one' 'https://github.com/acc/one'
  same "local doubled and trailing slashes" '/srv//repo.git/' '/srv/repo.git'
  same "file:// URL and the local path" 'file:///srv/repo.git' '/srv/repo.git'
  differ "local /srv/repo.git and /srv/repo are two directories" '/srv/repo.git' '/srv/repo'
  differ "local paths keep their case" '/srv/Repo' '/srv/repo'
  differ "control: two hosted repositories" 'git@github.com:acc/one.git' 'git@github.com:acc/two.git'
else
  bad "RH16 repo_key could not be read out of $S"
fi
# RH17 (CON-423 review r1, M8) the gitea token shape has ONE definition (rc_gitea_token_shape_ok in redact_cut.sh):
# a token outside it is TOKEN-SHAPE in the dry run (exit 1, value not shown), one inside it is ACCESS-UNCONFIRMED,
# and neither the script under test nor the publisher carries a copy of the charset
mk rh17; GITEA_LOOPBACK_TEST_TOKEN='ZZRH17 bad!' run --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
chk "RH17 a token outside the shape: exit 1" "$RC" 1
outhas "RH17 a token outside the shape is TOKEN-SHAPE" 'TOKEN-SHAPE'
printf '%s\n' "$OUT" | grep -q ZZRH17 && bad "RH17 the bad token value is not shown" || ok "RH17 the bad token value is not shown"
mk rh17b; GITEA_LOOPBACK_TEST_TOKEN='ZZRH17goodtoken' run --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
printf '%s\n' "$OUT" | grep -q 'ACCESS-UNCONFIRMED (token variable set' && ok "RH17 a token inside the shape is ACCESS-UNCONFIRMED" || bad "RH17 a token inside the shape is ACCESS-UNCONFIRMED ($RC: $(printf '%s' "$OUT" | tail -n 3))"
for f in "$S" "$ROOT/scripts/release_publish_gitea.sh"; do
  if grep -vE '^[[:space:]]*#' "$f" | grep -qF 'A-Za-z0-9._~+/=-]{8,200}'; then bad "RH17 no copy of the gitea token charset in $(basename "$f")"
  else ok "RH17 no copy of the gitea token charset in $(basename "$f")"; fi
done
grep -q 'rc_gitea_token_shape_ok' "$ROOT/scripts/release_publish_gitea.sh" && ok "RH17 control: the publisher calls the shared definition" || bad "RH17 control: the publisher calls the shared definition"

# C12 the script never forces (static check of the source)
if grep -vE '^[[:space:]]*#' "$S" | grep -nE -- '--force|\+refs/|git push[^#]*[[:space:]]\+[A-Za-z0-9]|tag -d|push --delete|push[^#]* :refs' >/dev/null; then bad "C12 no force/delete in script"; else ok "C12 no force/delete in script"; fi

# L1 (round 6, K5 class; round 7: rc_env_clean): no external command runs before rc_env_clean in the script under test. The census lint
# runs on this copy; only its order findings count here (the table rows are checked by test_channel_census.sh).
l1t="$(mktemp -d "${TMPDIR:-/tmp}/l1.XXXXXX")"; : "${l1t:?}"
l1o="$(python3 -I "$HERE/channel_census.py" lint "$HERE/channels.tsv" "$S" 2>&1)"
case "$l1o" in *BLIND*|*"CENSUS invocations=0 "*|"") bad "L1 the lint is blind on $(basename "$S")" ;; *) ok "L1 the lint sees $(basename "$S") (control)" ;; esac
l1b="$(printf '%s\n' "$l1o" | grep -E 'before rc_env_clean|never calls rc_env_clean')"
[ -z "$l1b" ] && ok "L1 no external command before rc_env_clean" || bad "L1 external command before rc_env_clean: ${l1b:0:160}"
sed '2i date >/dev/null' "$S" >"$l1t/needle.sh"
python3 -I "$HERE/channel_census.py" lint "$HERE/channels.tsv" "$l1t/needle.sh" 2>&1 | grep -q 'before rc_env_clean: needle.sh:2 date' \
  && ok "L1 needle: a date inserted at line 2 is found" || bad "L1 needle: a date inserted at line 2 is not found"
rm -rf -- "${l1t:?}"
# C54 (B-M4 of the v73.4 dry run): release notes that are a --draft render of scripts/release/render_release_entry.py
# (they carry its fixed marker line) are refused by a real run before anything is written; a dry run says so; the
# marker in an OLDER section is not the release notes and does not count; a lower-case "draft" is not the marker.
DMARK54='> **DRAFT RENDER — not a release entry.** Made by render_release_entry.py --draft; it may carry placeholders, and scripts/release/tag_and_release.sh refuses to cut a release from notes that contain this line.'
mk54(){ mk "$1"; ( cd "$D/w" && printf '# Changelog\n\n## %s — 2026-01-01 — PROVISIONAL pre-release\n%s\nNOTES-BODY\n\n## Unreleased — base\n%s\n' "$TAG" "$2" "$3" >CHANGELOG.md \
  && "${G[@]}" commit -q --amend -am release ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
mk54 c54a "$DMARK54" ""; run
chk "C54 draft notes: exit 1" "$RC" 1; chk "C54 draft notes: RESULT FAIL" "$(last)" "RESULT: FAIL"
printf '%s\n' "$OUT" | grep -q 'a --draft render' && ok "C54 draft notes: the reason is named" || bad "C54 draft notes: the reason is named ($OUT)"
chk "C54 draft notes: no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -
chk "C54 draft notes: r1 main untouched" "$(rmain r1)" "$BASE"; chk "C54 draft notes: r1 no tag" "$(rtag r1)" -
run --dry-run
chk "C54 draft notes, dry run: exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q '^PLAN refuse: .*--draft render' && printf '%s\n' "$OUT" | tail -n 1 | grep -q 'DRAFT render, a real run refuses' \
  && ok "C54 draft notes, dry run: PLAN refuse line and RESULT say a real run refuses" || bad "C54 draft notes, dry run ($OUT)"
mk54 c54b "a draft note in lower case" "$DMARK54"; run
chk "C54 control: marker only in an older section, lower-case draft in the notes: exit 0" "$RC" 0
chk "C54 control: r1 tag" "$(rtag r1)" "$REL"

# C56 (B-M2 of the v73.4 dry run): a gitea spec names its token variable and the pair (URL, variable) must be bound
# in config/forge/hosts.tsv; anything else is a usage error before any fetch or write (also on --dry-run), and the
# publisher gets --token-var and only that variable. The doubles record their arguments and which token
# variables they received (set / empty, never a value); the values are fixture strings.
mk56() { mkg "$1"; sed -i '2i echo "tok m3w=${M3W_GITEA_TOKEN:+set} cb=${CODEBERG_TOKEN:+set} lt=${GITEA_LOOPBACK_TEST_TOKEN:+set}" >>"$STUB_LOG"' "$D/w/scripts/release_publish_gitea.sh"
  ( cd "$D/w" && "${G[@]}" commit -q -am tokrec ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
c56no() { # c56no NAME TEXT: RC 2, the reason, nothing called, nothing written
  chk "C56 $1: usage error (exit 2)" "$RC" 2
  printf '%s\n' "$OUT" | grep -qF -- "$2" && ok "C56 $1: says '$2'" || bad "C56 $1: no '$2' in: $(printf '%s\n' "$OUT" | grep -a 'tag_and_release:' | head -n 1)"
  [ -s "$D/stub.log" ] && bad "C56 $1: the publisher ran" || ok "C56 $1: the publisher did not run"
  chk "C56 $1: no local tag" "$(git -C "$D/w" rev-parse -q --verify "refs/tags/$TAG" || echo -)" -
  chk "C56 $1: r1 main untouched" "$(rmain r1)" "$BASE"
  printf '%s\n' "$OUT" | grep -q 'ZZ56' && bad "C56 $1: a token value is printed" || ok "C56 $1: no token value is printed"
}
export M3W_GITEA_TOKEN=ZZ56M3W CODEBERG_TOKEN=ZZ56CB GITEA_LOOPBACK_TEST_TOKEN=ZZ56LT
mk56 c56a; run --release gitea:r1:https://git.m3w.org:o/r; c56no "the old four-field spec" "bad --release spec number 1"
mk56 c56b; run --release gitea:r1:https://codeberg.org:o/r:M3W_GITEA_TOKEN; c56no "codeberg with M3W_GITEA_TOKEN" "the token variable M3W_GITEA_TOKEN is not bound to https://codeberg.org"
mk56 c56c; run --release gitea:r1:https://codeberg.org:o/r:M3W_GITEA_TOKEN --dry-run; c56no "codeberg with M3W_GITEA_TOKEN, dry run" "is not bound to https://codeberg.org"
mk56 c56d; run --release gitea:r1:https://g.example:o/r:M3W_GITEA_TOKEN; c56no "an unknown host" "is not bound to https://g.example"
mk56 c56e; run --release gitea:r1:http://127.0.0.1:3000:o/r:M3W_GITEA_TOKEN --dry-run; c56no "a loopback URL with M3W_GITEA_TOKEN" "is not bound to http://127.0.0.1:3000"
mk56 c56f; run --release gitea:r1:https://git.m3w.org:o/r:BASH_ENV; c56no "a variable bash gives a meaning of its own" "bash gives a meaning of its own"
mk56 c56k; run --release gitea:r1:https://codeberg.org:o/r:GITEA_TOKEN; c56no "a name that is only part of a listed name" "the token variable GITEA_TOKEN is not bound to https://codeberg.org"
mk56 c56l; run --release gitea:r1:https://git.m3w.or:o/r:M3W_GITEA_TOKEN; c56no "a host that is only a prefix of a listed one" "is not bound to https://git.m3w.or"
# controls: bound pairs publish; each publisher call gets its own spec's variable and no other
mk56 c56g; run --release gitea:r1:https://git.m3w.org:o/r:M3W_GITEA_TOKEN --release gitea:r2:https://codeberg.org:o/r:CODEBERG_TOKEN
chk "C56 control: two bound gitea specs: exit 0" "$RC" 0
grep -q -- '^gitea --token-var M3W_GITEA_TOKEN .*--base-url https://git.m3w.org --repo o/r' "$D/stub.log" && ok "C56 control: the m3w call names M3W_GITEA_TOKEN" || bad "C56 control: the m3w call ($(tr '\n' '|' <"$D/stub.log" | cut -c1-200))"
grep -q -- '^gitea --token-var CODEBERG_TOKEN .*--base-url https://codeberg.org --repo o/r' "$D/stub.log" && ok "C56 control: the codeberg call names CODEBERG_TOKEN" || bad "C56 control: the codeberg call"
chk "C56 the token variables each call received" "$(grep '^tok ' "$D/stub.log" | tr '\n' '|')" 'tok m3w=set cb= lt=|tok m3w= cb=set lt=|'
mk56 c56h; run --release gitea:r1:http://127.0.0.1:3000:o/r:GITEA_LOOPBACK_TEST_TOKEN --dry-run
chk "C56 control: a loopback URL with GITEA_LOOPBACK_TEST_TOKEN, dry run: no usage error (landing merge: the CON-423 dry-run gitea probe now sets 1 or 5 by token shape)" "$([ "$RC" -ne 2 ] && echo not-usage || echo "usage $RC")" not-usage
unset -v M3W_GITEA_TOKEN CODEBERG_TOKEN GITEA_LOOPBACK_TEST_TOKEN
# the host table: a copy of the script and its library without config/forge/hosts.tsv refuses every gitea spec
# (fail closed); the same copy with the real table runs (control)
c56t="$W/c56tab"; mkdir -p "$c56t/scripts/release"; cp -- "$S" "$c56t/scripts/release/tag_and_release.sh"; cp -- "$(dirname "$S")/redact_cut.sh" "$c56t/scripts/release/redact_cut.sh"
S56="$S"; S="$c56t/scripts/release/tag_and_release.sh"
mk56 c56i; run --release "$GSPEC" --dry-run; c56no "no host table beside the script" "cannot read config/forge/hosts.tsv"
mkdir -p "$c56t/config/forge"; cp -- "$ROOT/config/forge/hosts.tsv" "$c56t/config/forge/hosts.tsv"
mk56 c56j; run --release "$GSPEC" --dry-run
chk "C56 control: the copy with the real host table, dry run: no usage error (landing merge: the CON-423 dry-run gitea probe now sets 1 or 5 by token shape)" "$([ "$RC" -ne 2 ] && echo not-usage || echo "usage $RC")" not-usage
S="$S56"
# C60-C70 (round-3 review of the §11.4.305 third structural round, finding R3-6): the reviewed-digest seam step, the
# same decision as step 4/8 VALIDATE of release_all.sh. A consumer root (the script lives elsewhere, no pack, no
# engine) prints "not applicable"; in the repository the script lives in, the seam runs and a missing or refusing seam
# aborts before any write. The seams are STUBS (an honest no-op or an honest refusal); the real seam is tested by
# scripts/gates/covenant_reviewed_digests_mutation_test.sh.
S60="$S"
# A passing stub refuses unless it receives exactly "--root <the tree it lives in>" (round-4 review finding R4-4; the
# structural replacement of R5-2 runs the seam of the tagged commit on an export of that commit, so the tree it lives
# in is the export), so a seam run on the wrong root (reviewer mutant RV7) fails C61 or C65 by behaviour. It also
# refuses a rule.md holding "unreviewed", so it reads text the way the real seam does (C66-C68).
stub60() { # file [unused: the expected root is the tree the stub lives in]
  { printf '#!/usr/bin/env bash\nself="$(cd -P "$(dirname "$0")/../../.." && pwd)"\n'
    printf '[ "$#" -eq 2 ] && [ "$1" = "--root" ] && [ "$(cd -P "$2" 2>/dev/null && pwd)" = "$self" ] || { echo "stub seam: wrong root: $*"; exit 1; }\n'
    printf 'if [ -f "$self/rule.md" ] && grep -q unreviewed "$self/rule.md"; then echo "stub seam: refuses unreviewed text"; exit 1; fi\n'
    printf 'echo "stub seam: pass"\nexit 0\n'; } >"$1"
}
canon60() { # $1 case  $2 seam: pass|refuse|none — the script and its library copied into the work repository
  mk "$1"; mkdir -p "$D/w/scripts/release/lib"
  cp -- "$S60" "$D/w/scripts/release/tag_and_release.sh"; cp -- "$(dirname "$S60")/redact_cut.sh" "$D/w/scripts/release/redact_cut.sh"
  cp -- "$(dirname "$S60")/lib/seam_on_commit.sh" "$(dirname "$S60")/lib/commit_export.py" "$D/w/scripts/release/lib/"
  case "$2" in
    pass)   stub60 "$D/w/scripts/release/lib/require_independent_digests.sh" ;;
    refuse) printf '#!/usr/bin/env bash\necho "stub seam: refuse"\nexit 1\n' >"$D/w/scripts/release/lib/require_independent_digests.sh" ;;
  esac
  chmod +x "$D"/w/scripts/release/*.sh "$D"/w/scripts/release/lib/*.sh 2>/dev/null
  ( cd "$D/w" && "${G[@]}" add -A && "${G[@]}" commit -q -m "release scripts" ); REL="$(git -C "$D/w" rev-parse HEAD)"
  S="$D/w/scripts/release/tag_and_release.sh"
}
mk c60; run
chk "C60 consumer root without pack or engine: exit 0" "$RC" 0
case "$OUT" in *"INFO independent-review digests: not applicable"*) ok "C60 consumer root: the step says 'not applicable'" ;;
  *) bad "C60 consumer root: no 'not applicable' line" ;; esac
canon60 c61 pass; run; S="$S60"
chk "C61 canonical repository, seam passes: exit 0" "$RC" 0; chk "C61 r1 tag peels to release" "$(rtag r1)" "$REL"
case "$OUT" in *"INFO independent-review digests: ok"*) ok "C61 canonical repository: the step says 'ok'" ;; *) bad "C61 no 'ok' line" ;; esac
canon60 c62 none; run; S="$S60"
chk "C62 canonical repository, seam missing: exit 1" "$RC" 1; chk "C62 r1 has no tag" "$(rtag r1)" -
case "$OUT" in *"ABORT independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing"*)
  ok "C62 the abort names the missing seam" ;; *) bad "C62 the abort does not name the missing seam" ;; esac
canon60 c63 refuse; run; S="$S60"
chk "C63 canonical repository, seam refuses: exit 1" "$RC" 1; chk "C63 r2 has no tag" "$(rtag r2)" -
case "$OUT" in *"ABORT independent-review digests: FAILED"*) ok "C63 the abort names the refusal" ;; *) bad "C63 no refusal line" ;; esac
mk c64; mkdir -p "$D/w/scripts/gates"; printf '# pack\n' >"$D/w/scripts/gates/covenant_reviewed_digests.tsv"
( cd "$D/w" && "${G[@]}" add -A && "${G[@]}" commit -q -m pack ); REL="$(git -C "$D/w" rev-parse HEAD)"; run
chk "C64 consumer root with a digest pack and no seam: exit 1" "$RC" 1; chk "C64 r1 has no tag" "$(rtag r1)" -
# C65 (finding R4-4): consumer root with a digest pack and a passing seam; the seam must receive the consumer's root,
# not the root of the repository the script lives in.
mk c65; mkdir -p "$D/w/scripts/gates" "$D/w/scripts/release/lib"; printf '# pack\n' >"$D/w/scripts/gates/covenant_reviewed_digests.tsv"
stub60 "$D/w/scripts/release/lib/require_independent_digests.sh"; chmod +x "$D/w/scripts/release/lib/require_independent_digests.sh"
( cd "$D/w" && "${G[@]}" add -A && "${G[@]}" commit -q -m "pack and seam" ); REL="$(git -C "$D/w" rev-parse HEAD)"; run
chk "C65 consumer root with a digest pack and a seam: exit 0" "$RC" 0; chk "C65 r1 tag peels to release" "$(rtag r1)" "$REL"
case "$OUT" in *"INFO independent-review digests: ok"*) ok "C65 the seam got the consumer's root: 'ok'" ;; *) bad "C65 no 'ok' line" ;; esac
S="$S60"
# C66-C68 (structural replacement of the round-5 review finding R5-2, the reviewer's bypass.sh in shape): the release
# commit carries unreviewed text in rule.md, and the reviewed text is put back in the working tree so that `git
# status` is empty: assume-unchanged (C66), skip-worktree (C67), a replace ref (C68). The seam must check the commit
# that is tagged, so the stub refuses and nothing is tagged or pushed.
# (the loop variable is cv, not v: mk() runs its own loop over v and would overwrite the case name)
for cv in assume:C66 skip:C67 replace:C68; do
  canon60 "${cv#*:}" pass
  ( cd "$D/w" && printf 'rule v1\n' >rule.md && "${G[@]}" add rule.md && "${G[@]}" commit -q -m v1 \
      && printf 'rule v2 (unreviewed)\n' >rule.md && "${G[@]}" commit -q -am v2 ) ; REL="$(git -C "$D/w" rev-parse HEAD)"
  case "${cv%%:*}" in
    assume)  ( cd "$D/w" && git show HEAD~1:rule.md >rule.md && git update-index --assume-unchanged rule.md ) ;;
    skip)    ( cd "$D/w" && git show HEAD~1:rule.md >rule.md && git update-index --skip-worktree rule.md ) ;;
    replace) ( cd "$D/w" && r="$("${G[@]}" commit-tree "$(git rev-parse HEAD~1^{tree})" -p HEAD~1 -m replacement)" \
                 && git replace HEAD "$r" && git reset -q --hard ) ;;
  esac
  chk "${cv#*:} ${cv%%:*}: git status is empty (the bypass precondition)" "$(git -C "$D/w" status --porcelain | wc -l)" 0
  run; S="$S60"
  chk "${cv#*:} ${cv%%:*}: unreviewed commit behind a clean status: exit 1" "$RC" 1
  chk "${cv#*:} r1 has no tag" "$(rtag r1)" -; chk "${cv#*:} r1 main not pushed" "$(rmain r1)" "$BASE"
  case "$OUT" in *"ABORT independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh refused on an export of $REL)"*)
    ok "${cv#*:} the abort names the refusal on the export of the release commit" ;; *) bad "${cv#*:} no refusal on the export" ;; esac
done
# C69: a consumer root whose release commit holds a digest pack but no seam, the pack hidden in the working tree
# (skip-worktree, file removed): applicability is read from the commit, so the missing seam aborts.
mk c69; mkdir -p "$D/w/scripts/gates"; printf '# pack\n' >"$D/w/scripts/gates/covenant_reviewed_digests.tsv"
( cd "$D/w" && "${G[@]}" add -A && "${G[@]}" commit -q -m pack && git update-index --skip-worktree scripts/gates/covenant_reviewed_digests.tsv \
    && rm -f scripts/gates/covenant_reviewed_digests.tsv ); REL="$(git -C "$D/w" rev-parse HEAD)"; run
chk "C69 consumer root, pack committed but hidden in the working tree: exit 1" "$RC" 1; chk "C69 r1 has no tag" "$(rtag r1)" -
case "$OUT" in *"ABORT independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing from $REL)"*)
  ok "C69 the abort names the seam missing from the release commit" ;; *) bad "C69 the abort does not name the missing seam" ;; esac
# C70 (structural replacement of R5-2, the coordinator's re-audit of this script: "does not re-check HEAD after the
# seam"): the seam passes and, while it runs, commits unreviewed text in the real work repository, so HEAD moves after
# the check (the shape of test_release_tag_digest_seam.sh T9). The script tags and pushes the commit it checked
# (--sha), never HEAD, so the tag and every pushed main name the release commit and never the moved one. The work
# repository's path is baked into the committed stub, because the seam runs on an export with a cleared environment.
canon60 c70 pass
{ printf '#!/usr/bin/env bash\n'
  printf 'printf %s >%q/rule.md && git -C %q add rule.md && git -C %q commit -q -m moved >/dev/null 2>&1\n' \
    "'rule v2 (unreviewed)\\n'" "$D/w" "$D/w" "$D/w"
  printf 'echo "stub seam: pass (HEAD moved)"\nexit 0\n'; } >"$D/w/scripts/release/lib/require_independent_digests.sh"
( cd "$D/w" && "${G[@]}" add -A && "${G[@]}" commit -q -m "moving seam" ); REL="$(git -C "$D/w" rev-parse HEAD)"; run; S="$S60"
MOVED="$(git -C "$D/w" rev-parse HEAD)"
chk "C70 the seam moved HEAD (precondition)" "$([ "$MOVED" != "$REL" ] && git -C "$D/w" show HEAD:rule.md)" "rule v2 (unreviewed)"
chk "C70 HEAD moved after the seam: exit 0" "$RC" 0
chk "C70 r1 tag peels to the checked commit" "$(rtag r1)" "$REL"; chk "C70 r2 tag peels to the checked commit" "$(rtag r2)" "$REL"
chk "C70 r1 main is the checked commit" "$(rmain r1)" "$REL"; chk "C70 r2 main is the checked commit" "$(rmain r2)" "$REL"
# C71 (round-1 review of the §11.4.305 structural replacement, finding F2): the helper's NOTE lines reach the
# operator. The release commit holds a gitlink with no local store and a committed link to a host file; the stub seam
# passes, so the tag is created, and both NOTE lines are printed with an INFO prefix. C71m: the same with the NOTE
# forwarding line removed from a copy of the script (the mutant must lose both lines).
c71() { # $1 case
  canon60 "$1" pass; printf 'host\n' >"$W/$1.host.txt"; ln -s "$W/$1.host.txt" "$D/w/hostlink"; mkdir -p "$D/w/sub"
  ( cd "$D/w" && "${G[@]}" add hostlink && "${G[@]}" update-index --add --cacheinfo "160000,$(git rev-parse HEAD),sub" \
      && "${G[@]}" commit -q -m "gitlink and link" ); REL="$(git -C "$D/w" rev-parse HEAD)"; run; S="$S60"
}
c71 c71
chk "C71 a gitlink with no store and a host link: exit 0" "$RC" 0
case "$OUT" in *"INFO seam_on_commit: NOTE SUBMODULE-NOT-EXPORTED sub"*) ok "C71 the SUBMODULE-NOT-EXPORTED note reaches the operator" ;;
  *) bad "C71 the SUBMODULE-NOT-EXPORTED note is not shown" ;; esac
case "$OUT" in *"INFO seam_on_commit: NOTE SYMLINK-NEUTRALISED hostlink"*) ok "C71 the SYMLINK-NEUTRALISED note reaches the operator" ;;
  *) bad "C71 the SYMLINK-NEUTRALISED note is not shown" ;; esac
c71m="$W/tag_and_release.c71m.sh"
if python3 -I - "$S60" "$c71m" <<'PY71'
import sys
s, d = sys.argv[1:3]; t = open(s, encoding="utf-8").read()
old = "     printf '%s\\n' \"$_tar_sout\" | grep -E '^seam_on_commit: NOTE ' | sed 's/^/INFO /' || true\n"
if t.count(old) != 1: sys.exit(1)
open(d, "w", encoding="utf-8").write(t.replace(old, ""))
PY71
then
  _s60k="$S60"; S60="$c71m"; c71 c71m; S60="$_s60k"; S="$S60"
  case "$OUT" in *"NOTE SUBMODULE-NOT-EXPORTED"*|*"NOTE SYMLINK-NEUTRALISED"*) bad "C71m mutant (NOTE forwarding removed) survives" ;;
    *) ok "C71m mutant (NOTE forwarding removed) killed: no NOTE line reaches the operator" ;; esac
else bad "C71m: the plant did not apply"; fi
# C72 (round-1 review of the §11.4.305 structural replacement, F3: "not run: tag_and_release.sh with 0|2)"): a blob of
# the release commit does not hash to its id, so the helper cannot export the commit and exits 2. The script must abort
# with "could not run", tag nothing and push nothing. C72m: the same with the inner case widened to 0|2) in a copy of
# the script (the exit-2 status read as a pass); the mutant must tag.
c72() { # $1 case
  canon60 "$1" pass
  ( cd "$D/w" && printf 'rule v1\n' >rule.md && "${G[@]}" add rule.md && "${G[@]}" commit -q -m v1 ); REL="$(git -C "$D/w" rev-parse HEAD)"
  local bo; bo="$(git -C "$D/w" rev-parse HEAD:rule.md)"
  python3 -I - "$D/w/.git/objects/${bo:0:2}/${bo:2}" <<'PY72'
import os, sys, zlib
p = sys.argv[1]; data = b"rule v9\n"
os.chmod(p, 0o644); open(p, "wb").write(zlib.compress(b"blob %d\0" % len(data) + data))
PY72
  run; S="$S60"
}
c72 c72
chk "C72 an object of the release commit does not hash to its id: exit 1" "$RC" 1
chk "C72 r1 has no tag" "$(rtag r1)" -; chk "C72 r1 main not pushed" "$(rmain r1)" "$BASE"
case "$OUT" in *"ABORT independent-review digests: FAILED (the seam could not run on an export of $REL, exit 2)"*)
  ok "C72 the abort says the seam could not run (exit 2)" ;; *) bad "C72 no 'could not run' abort" ;; esac
c72m="$W/tag_and_release.c72m.sh"
if python3 -I - "$S60" "$c72m" <<'PY72M'
import sys
s, d = sys.argv[1:3]; t = open(s, encoding="utf-8").read()
old = "       0) printf 'INFO independent-review digests: ok (the seam passed on an export of %s)\\n' \"$SHA\" ;;\n"
new = "       0|2) printf 'INFO independent-review digests: ok (the seam passed on an export of %s)\\n' \"$SHA\" ;;\n"
if t.count(old) != 1: sys.exit(1)
open(d, "w", encoding="utf-8").write(t.replace(old, new))
PY72M
then
  _s60k="$S60"; S60="$c72m"; c72 c72m; S60="$_s60k"; S="$S60"
  if [ "$RC" -ne 1 ] || [ "$(rtag r1)" != - ]; then ok "C72m mutant (exit 2 read as a pass) killed: rc $RC, r1 tag $(rtag r1)"
  else bad "C72m mutant (exit 2 read as a pass) survives"; fi
else bad "C72m: the plant did not apply"; fi
# C53 (round 12, F1 of the round-11 review): the network-spawn gate (tests/release/channel_census.py netgate) over
# this copy of the script and the helper library it loads: every network child goes through rc_net and every command
# is classified by its syntax alone (an unclassified command word is a finding; round 13: not a proof of default
# deny over bash, see test_channel_census.sh part 2c), with an empty PATH (no lookup on the host). A git started any
# other way (command -p git, "git", a redirection before git, /usr/bin/git, an absent program) is a finding here,
# also where the runtime recorders cannot see it (command -p and a path bypass the recorders on PATH). The number of
# network calls through rc_net is a positive needle, and a copy with "command -p git status" appended is a control
# needle that must be a finding.
# Round 13: the gate runs in analyser mode (--pin TABLE --analyser-only; the name list and the awk and sed
# programs of the pin still apply): this suite tests mutated copies, and the byte pin of the real scripts is
# checked by test_channel_census.sh part 2d. The library is copied next to the copy, so the appended line is
# the only finding.
c53py="$(command -v python3)"; c53d="$(mktemp -d "${TMPDIR:-/tmp}/c53.XXXXXX")"; : "${c53d:?}"
o53="$(env -i PATH=/nonexistent LANG=C.UTF-8 "$c53py" -I "$HERE/channel_census.py" netgate --pin "$HERE/netgate_pin.tsv" --analyser-only "$S" "$(dirname "$S")/redact_cut.sh" 2>&1)"; r53=$?
n53="$(printf '%s\n' "$o53" | sed -n 's/^NETGATE .*network_through_rc_net=\([0-9]*\).*/\1/p')"
[ "$r53" -eq 0 ] && ok "C53 netgate: $(basename "$S") and its library start every network child through rc_net, every command classified ($(printf '%s\n' "$o53" | tail -n 1))" \
  || bad "C53 netgate rc=$r53: $(printf '%s\n' "$o53" | grep -E '^FINDING|BLIND' | head -n 3 | tr '\n' ' ')"
[ "${n53:-0}" -ge 30 ] && ok "C53 netgate: ${n53} network calls are seen through rc_net (positive needle)" || bad "C53 netgate: network count ${n53:-none} (blind?)"
mkdir -p -- "$(dirname "$c53d/redact_cut.sh")"; cp -- "$(dirname "$S")/redact_cut.sh" "$c53d/redact_cut.sh"; cp -- "$S" "$c53d/$(basename "$S")"; printf '%s\n' 'command -p git status' >>"$c53d/$(basename "$S")"
o53c="$(env -i PATH=/nonexistent LANG=C.UTF-8 "$c53py" -I "$HERE/channel_census.py" netgate --pin "$HERE/netgate_pin.tsv" --analyser-only "$c53d/$(basename "$S")" "$c53d/redact_cut.sh" 2>&1)"; r53c=$?
[ "$r53c" -eq 1 ] && printf '%s\n' "$o53c" | grep -q "^FINDING builtin command other than command -v NAME: $(basename "$S"):[0-9]* | key=483e5249\$" \
  && printf '%s\n' "$o53c" | grep -q '^NETGATE .* findings=1$' && ok "C53 netgate control needle: a command -p git appended to a copy is the only finding" \
  || bad "C53 netgate control needle: an appended command -p git is not a finding (rc $r53c)"
rm -rf -- "${c53d:?}"
[ "$skipped" -eq 0 ] || echo "SKIPPED: $skipped case(s) did not run (see the SKIP lines); the result does not cover them"
echo "RESULT: pass=$pass fail=$fail"
suite_exit "$fail" "$skipped"   # round 8 (N6): 77 when a case was SKIPPED
