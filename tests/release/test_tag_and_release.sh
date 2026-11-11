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
# Exit 0 when every case passes, 1 otherwise. Prints "RESULT: pass=N fail=M".
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
S="${TAR_SCRIPT:-$ROOT/scripts/release/tag_and_release.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/tar_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT INT TERM
TAG=fixture-v9.1
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)

# ---- test doubles for gh / glab (UNIT-CLASS, record every call) ----
mkdir -p "$W/bin"
cat >"$W/bin/gh" <<'SH'
#!/bin/sh
echo "gh $*" >>"$STUB_LOG"
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/acc/one"|"api repos/acc/alias") echo 42; exit 0 ;;
  "api repos/acc/two") echo 43; exit 0 ;;
  "api "*) exit 1 ;;
  "release view") grep -qx "ghrel $5" "$STUB_STATE" 2>/dev/null && exit 0; exit 1 ;;
  "release create") p=""; r=""; for a in "$@"; do [ "$p" = "-R" ] && r=$a; p=$a; done
                    echo "ghrel $r" >>"$STUB_STATE"; exit 0 ;;
esac
exit 0
SH
cat >"$W/bin/glab" <<'SH'
#!/bin/sh
echo "glab $*" >>"$STUB_LOG"
case "$1 $2" in
  "auth status") exit 0 ;;
  "release view") grep -qx "glrel $5" "$STUB_STATE" 2>/dev/null && exit 0; exit 1 ;;
  "release create") p=""; for a in "$@"; do [ "$p" = "-R" ] && r=$a; p=$a; done
                    echo "glrel $r" >>"$STUB_STATE"; exit 0 ;;
esac
exit 0
SH
chmod +x "$W/bin/gh" "$W/bin/glab"

# mk <name> : fresh scenario with bare remotes r1 r2 and a work repo whose HEAD is the release commit
mk() {
  D="$W/$1"; mkdir -p "$D"; : >"$D/stub.log"; : >"$D/stub.state"
  "${G[@]}" init -q --bare "$D/r1.git"; "${G[@]}" init -q --bare "$D/r2.git"
  "${G[@]}" init -q "$D/w"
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
esac
exit 9
SH
  ( cd "$D/w" && "${G[@]}" add scripts && "${G[@]}" commit -q --amend --no-edit ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
GSPEC=gitea:r1:https://g.example:o/r
mkg c17; GITEA_MODE=ok run --release "$GSPEC"
chk "C17 gitea ok exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q "^RELEASE $GSPEC CREATED-OR-UPDATED" && ok "C17 gitea created" || bad "C17 gitea created"
grep -q -- "--base-url https://g.example --repo o/r" "$D/stub.log" && ok "C17 base URL and repo passed" || bad "C17 base URL and repo passed"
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
    ( cd "$D/w" && "${G[@]}" add scripts && "${G[@]}" commit -q --amend --no-edit ); REL="$(git -C "$D/w" rev-parse HEAD)"; }
  mkr c22; M3W_GITEA_TOKEN="" run --release "$GSPEC"
  chk "C22 real publisher, no token: GAP exit 5" "$RC" 5
  printf '%s\n' "$OUT" | grep -q "^GAP RELEASE $GSPEC SKIPPED-NO-TOKEN" && ok "C22 SKIPPED-NO-TOKEN gap" || bad "C22 SKIPPED-NO-TOKEN gap"
  mkr c23; M3W_GITEA_TOKEN="bad token!" run --release "$GSPEC"
  chk "C23 real publisher, bad token charset: FAIL exit 1" "$RC" 1
  printf '%s\n' "$OUT" | grep -q "^FAIL RELEASE $GSPEC REFUSED rc=3 (configuration or precondition: release_publish_gitea: token has characters" \
    && ok "C23 refusal names the publisher's reason" || bad "C23 refusal names the publisher's reason"
  printf '%s\n' "$OUT" | grep -q 'bad token!' && bad "C23 token value not printed" || ok "C23 token value not printed"
else
  echo "SKIP C22-C23 real gitea publisher: jq or curl is not installed (the publisher refuses before its token check)"
fi
# C21 (n-4) a failed fetch prints git's stderr with any URL userinfo redacted. git 2.53 already
# redacts its own "unable to access" message, so a UNIT-CLASS git double answers the fetch with an
# unredacted URL (the case of a git version or message that does not redact); every other git call
# goes to the real git.
REALGIT="$(command -v git)"; mkdir -p "$W/gitbin"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: unable to access '"'"'http://user:s3cr3tvalue@127.0.0.1:9/none.git/'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
chmod +x "$W/gitbin/git"
mk c21; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21 exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 's3cr3tvalue' && bad "C21 userinfo not printed" || ok "C21 userinfo not printed"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1' && ok "C21 fetch abort (control)" || bad "C21 fetch abort (control)"
printf '%s\n' "$OUT" | grep -q '<redacted>@' && ok "C21 redaction marker is printed (positive needle)" || bad "C21 redaction marker is printed (positive needle)"
# C21b a long message: the userinfo starts before byte 400 but its '@' falls past it (redact first, then cut)
PAD="$(printf 'x%.0s' $(seq 1 370))"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: %s '"'"'https://user:SECRETTOKENVALUE1234567890@host.invalid/r.git'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$PAD" "$REALGIT" >"$W/gitbin/git"
mk c21b; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21b exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'SECRETTO' && bad "C21b long message: secret prefix not printed" || ok "C21b long message: secret prefix not printed"
printf '%s\n' "$OUT" | grep -q '^ABORT fetch of r1' && ok "C21b fetch abort (control)" || bad "C21b fetch abort (control)"

# C21c (G1) a failed PUSH prints git's stderr redacted too: the git double answers push with an unredacted
# URL whose password holds a raw "@" (G2); a second URL on the same line (G3, kills the g-flag mutant)
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = push ] && { echo "fatal: unable to access '"'"'https://user:ZZPUSHSECRET@ZZRAWAT@h1.invalid/r.git/'"'"' and '"'"'http://v:ZZTWOSECRET@h2.invalid/q'"'"'" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c21c; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C21c exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q '^PUSH r1 failed (git exit 128): ' && ok "C21c push failure printed (control)" || bad "C21c push failure printed (control)"
printf '%s\n' "$OUT" | grep -q 'ZZPUSHSECRET\|ZZRAWAT\|ZZTWOSECRET' && bad "C21c push stderr: no secret printed (raw @ and second URL included)" || ok "C21c push stderr: no secret printed (raw @ and second URL included)"
printf '%s\n' "$OUT" | grep '^PUSH r1 failed (git exit 128): ' | grep -q '<redacted>@h2.invalid/q' && ok "C21c redaction runs to the last '@' of the line (positive needle)" || bad "C21c redaction runs to the last '@' of the line (positive needle)"
printf '%s\n' "$OUT" | grep -q '^INFO r1: tag pushed only' && bad "C21c (G8) no 'tag pushed only' after a failed push" || ok "C21c (G8) no 'tag pushed only' after a failed push"
printf '%s\n' "$OUT" | grep -q '^INFO r1: .*NOT OK' && ok "C21c (G8) the INFO line says the push is NOT OK" || bad "C21c (G8) the INFO line says the push is NOT OK"
# C21d (G1 class) uncaptured stderr of other git commands (here a fetch that prints a second line after exit-0 is not
# an abort; the exit-time flush path) is redacted: the double prints an unredacted URL from "git merge-base"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = merge-base ] && { echo "warning: https://u:ZZEXTSECRET@h.invalid/x" >&2; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c21d; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "C21d dry-run still exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q 'ZZEXTSECRET' && bad "C21d exit-time stderr flush: no secret" || ok "C21d exit-time stderr flush: no secret"
printf '%s\n' "$OUT" | grep -q 'https://<redacted>@h.invalid' && ok "C21d exit-time flush prints the redacted line (positive needle)" || bad "C21d exit-time flush prints the redacted line (positive needle)"
# C21e (G4) the 400-byte cap: a 5000-byte unredactable message prints as exactly 400 bytes (control: it is printed)
BIG="$(printf 'y%.0s' $(seq 1 5000))"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = fetch ] && { echo "%s" >&2; exit 128; }; done\nexec "%s" "$@"\n' "$BIG" "$REALGIT" >"$W/gitbin/git"
mk c21e; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
mx="$(printf '%s\n' "$OUT" | awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }')"
chk "C21e the longest printed line is exactly the 400-byte cap" "$mx" 400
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
printf '%s\n' "$OUT" | grep -q '<redacted>@host.invalid' && ok "C25 git's own message is printed, redacted (positive needle)" || bad "C25 git's own message is printed, redacted (positive needle)"
mk c25b; git -C "$D/w" remote set-url r1 'https://host.invalid/r?access_token=ZZQUERYSECRET&x=1'; run
chk "C25b real git, query token: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZQUERYSECRET' && bad "C25b query token not printed" || ok "C25b query token not printed"
printf '%s\n' "$OUT" | grep -q 'access_token=<redacted>' && ok "C25b git's message names the parameter, value redacted (positive needle)" || bad "C25b git's message names the parameter, value redacted (positive needle)"
# C26 (H2/H3, Q3 Q7 Q8 Q9) nothing is left in TMPDIR after a success, a fetch failure, a push failure,
# a failed fallback push and every gitea rc. Control needle: a git double records what TMPDIR holds while
# the script runs (the run directory must be seen there, else the census would be blind).
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = fetch ] && { ls -A "$TMPDIR" >>"$SEEN"; echo "redact=$GIT_TRACE_REDACT" >>"$SEEN"; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
lrun() { TMPDIR="$D/tmp" SEEN="$D/seen" GIT_TRACE_REDACT=0 PATH="$W/gitbin:$PATH" run; }
left() { find "$D/tmp" -mindepth 1 | wc -l | tr -d ' '; }
mk c26; mkdir -p "$D/tmp"; : >"$D/seen"; lrun
chk "C26 success: exit 0" "$RC" 0; chk "C26 success: nothing left in TMPDIR" "$(left)" 0
grep -q '^tar_run\.' "$D/seen" && ok "C26 the run directory is created under TMPDIR (control needle)" || bad "C26 the run directory is created under TMPDIR (control needle)"
grep -qx 'redact=1' "$D/seen" && ok "C26 git runs with GIT_TRACE_REDACT=1 even when the caller set 0" || bad "C26 git runs with GIT_TRACE_REDACT=1 even when the caller set 0"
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
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = fetch ] && { echo "fatal: '"'"'https://u:ZZSIGSECRET@h.invalid/r'"'"'" >&2; sleep 3; exit 128; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
for sg in TERM HUP; do
  mk "c27$sg"; mkdir -p "$D/tmp"
  ( cd "$D/w" && TMPDIR="$D/tmp" PATH="$W/gitbin:$PATH" exec bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check ) >"$D/sig.out" 2>&1 &
  sp=$!; sleep 1; kill -s "$sg" "$sp"; wait "$sp"; src=$?
  [ "$src" -ne 0 ] && ok "C27 $sg: the run ends non-zero (rc $src)" || bad "C27 $sg: the run ends non-zero (rc $src)"
  chk "C27 $sg: nothing left in TMPDIR" "$(left)" 0
  grep -q 'ZZSIGSECRET' "$D/sig.out" && bad "C27 $sg: no secret printed" || ok "C27 $sg: no secret printed"
  grep -q '^== .* start' "$D/sig.out" && ok "C27 $sg: the script had started (control)" || bad "C27 $sg: the script had started (control)"
done
# C28 (I-1) the reason of a failed non-atomic fallback push is printed, redacted
mk c28; git --git-dir="$D/r2.git" config receive.advertiseAtomic false
printf '#!/bin/sh\n[ "$1" = refs/heads/main ] && { echo "rejected by test hook https://u:ZZHOOKSECRET@h.invalid/x" >&2; exit 1; }\nexit 0\n' >"$D/r2.git/hooks/update"; chmod +x "$D/r2.git/hooks/update"; run
chk "C28 exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep '^PUSH r2 main push failed' | grep -q 'rejected by test hook' && ok "C28 the fallback push failure carries git's reason" || bad "C28 the fallback push failure carries git's reason"
printf '%s\n' "$OUT" | grep -q 'ZZHOOKSECRET' && bad "C28 the reason is redacted" || ok "C28 the reason is redacted"
# C29 (I-3) the exit-time flush says when it was cut
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = merge-base ] && { printf "w%%.0s" $(seq 1 3000) >&2; echo >&2; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$W/gitbin/git"
mk c29; OUT="$(cd "$D/w" && PATH="$W/gitbin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check --dry-run 2>&1)"; RC=$?
chk "C29 dry-run exit 0" "$RC" 0
printf '%s\n' "$OUT" | grep -q '^(truncated: [0-9]* more bytes not shown)$' && ok "C29 the cut flush ends with a truncation marker" || bad "C29 the cut flush ends with a truncation marker"
# C30 (census, xtrace) the script run under bash -x prints no credential either
mk c30; git -C "$D/w" remote set-url r1 'https://u:ab/ZZXTRACESECRET@host.invalid/r'
OUT="$(cd "$D/w" && bash -x "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check 2>&1)"; RC=$?
chk "C30 bash -x run: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'ZZXTRACESECRET' && bad "C30 bash -x run: no secret printed" || ok "C30 bash -x run: no secret printed"
printf '%s\n' "$OUT" | grep -q '<redacted>@host.invalid' && ok "C30 bash -x run: git's message seen, redacted (positive needle)" || bad "C30 bash -x run: git's message seen, redacted (positive needle)"


# C12 the script never forces (static check of the source)
if grep -vE '^[[:space:]]*#' "$S" | grep -nE -- '--force|\+refs/|git push[^#]*[[:space:]]\+[A-Za-z0-9]|tag -d|push --delete|push[^#]* :refs' >/dev/null; then bad "C12 no force/delete in script"; else ok "C12 no force/delete in script"; fi

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
