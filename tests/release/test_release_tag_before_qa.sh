#!/usr/bin/env bash
# Purpose:  Behavioural test for the `--qa-after-tag` mode of scripts/release/release_all.sh and for the post-tag
#           `--confirm-manual-qa` step (CON-PENDING-RELEASE-TAG-BEFORE-QA; design note
#           docs/superpowers/plans/2026-12-20-release-tag-before-qa.md).
#
#           Operator decision of 2026-12-20: the production tag is cut BEFORE the human manual-QA record; the human
#           record becomes a post-tag confirmation. The seams are NOT relaxed: the section 11.4.40 retest record,
#           the section 11.4.236 readiness verdict, "no open huge blocker" and upstream parity must still hold, and
#           the tag/changelog/report must state `manual QA: PENDING (post-tag confirmation)`.
#
# Usage:    bash tests/release/test_release_tag_before_qa.sh
# Inputs:   scripts/release/release_all.sh and the files it copies into each fixture
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: every fixture lives in a mktemp -d removed by a trap; HOME is a fake directory inside it
# Dependencies: bash, git, python3, mktemp, script(1) (for the interactive confirmation cases; their absence is
#              reported as a SKIP with the reason, never as a PASS)
# Topology: none. No network: the fixture's only remote is a local path, read by the REAL
#           scripts/sync/verify_upstream_parity.sh with `git ls-remote`. The publish step is never run (--no-publish).
# Cross-references: section 11.4.40, 11.4.185, 11.4.236, 11.4.288(B), 11.4.290(G), 11.4.299, 1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/scripts/release/release_all.sh"
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-tagqa-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
# No real platform may be reachable: an empty HOME hides ~/api_keys.sh and the credential variables are cleared.
for _tv in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GH_TOKEN GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN M3W_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN; do unset "$_tv"; done; unset _tv
export HOME="$W/home"; mkdir -p "$HOME"
PASS=0; FAIL=0; SKIPN=0
ok()   { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
skip() { SKIPN=$((SKIPN+1)); printf 'SKIP %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1 (missing [$2])" ;; esac; }
hasnt() { case "$3" in *"$2"*) bad "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }

PENDING='manual QA: PENDING (post-tag confirmation)'

# A fixture shaped like the one tests/release/test_release_all.sh builds, plus the REAL parity script.
mkfix() { # dir [tag]
    local d="$1" tag="${2:-helixconstitution-v73.9}"
    mkdir -p "$d/scripts/release" "$d/scripts/badges" "$d/scripts/testing" "$d/scripts/sync" "$d/docs/qa" "$d/config"
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$d/scripts/release/" 2>/dev/null || true
    cp "$SRC" "$d/scripts/release/release_all.sh"
    cp "$REPO/scripts/sync/verify_upstream_parity.sh" "$d/scripts/sync/verify_upstream_parity.sh"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\necho "MANIFEST-OK"\nexit 0\n' >"$d/scripts/testing/sync_issues_docs.sh"
    cp "$REPO/scripts/testing/update_readme_doc_links.sh" "$d/scripts/testing/" 2>/dev/null || true
    cp "$REPO/scripts/doc_revision_bump.sh" "$d/scripts/" 2>/dev/null || true
    cp "$REPO/scripts/testing/doc_revision_bump.sh" "$d/scripts/testing/" 2>/dev/null || true
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    mkdir -p "$d/scripts/release/lib"
    # unit-class stand-in for the reviewed-digest seam (its own logic is tested elsewhere); see test_release_all.sh
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/release/lib/require_independent_digests.sh"
    chmod +x "$d"/scripts/release/*.sh "$d"/scripts/release/lib/*.sh "$d"/scripts/*.sh "$d"/scripts/*/*.sh 2>/dev/null
    { printf '# Changelog\n\n'
      printf '## Unreleased — 2026-12-20 — development toward %s\n\n- something landed\n\n' "$tag"
      printf '## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older\n'; } >"$d/CHANGELOG.md"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-x-green)\n\nbody\n' >"$d/README.md"
    local pfx; pfx="$(printf '%s' "$tag" | sed -E 's/(.*v)[0-9][0-9.]*$/\1/')"
    { printf 'TAG_PREFIX=%s\nCHANGELOG=CHANGELOG.md\n' "$pfx"
      printf 'TARGET=%s\n' 'github|https://api.github.com|HelixDevelopment/constitution|GITHUB_TOKEN_PR_WRITE'; } >"$d/config/release.conf"
    (
        cd "$d" || exit 1
        git init -q -b main .; git config user.email t@t; git config user.name t
        git add -A; git commit -qm init
        git remote add alpha "$d/.git"          # the repository's own .git: ls-remote reads HEAD back as CURRENT
        git tag -a "$tag" -m "$tag" 2>/dev/null || true
    )
}
head_of() { (cd "$1" && git rev-parse HEAD); }
tags_of() { (cd "$1" && git tag | sort | tr '\n' ' '); }
# evidence helpers: a retest record at the current HEAD and a clean (header-only) huge-blocker register
put_retest() { # fixture
    mkdir -p "$1/docs/qa/release-evidence"
    printf '{"commit":"%s","rc":0,"at":"2026-12-20T00:00:00Z","suite":"run_full_suite.sh --include-heavy"}\n' "$(head_of "$1")" \
        >"$1/docs/qa/release-evidence/retest-latest.json"
}
put_register() { # fixture [row...]
    local root="$1"; shift
    local f="$root/docs/qa/release-evidence/huge_blockers.tsv"
    mkdir -p "$(dirname "$f")"
    printf 'id\tstatus\tsummary\n' >"$f"
    for r in "$@"; do printf '%b\n' "$r" >>"$f"; done
}
commit_all() { (cd "$1" && git add -A && git commit -qm "$2") >/dev/null 2>&1; }
rel() { # fixture -> runs the engine; sets OUT (combined output) and RC (exit status) in THIS shell
    OUT="$(cd "$1" && bash scripts/release/release_all.sh --production --qa-after-tag --yes --no-publish 2>&1)"; RC=$?
}

# --- 1. the flag is meaningless without --production, and says so --------------------------------------------
F1="$W/f1"; mkfix "$F1"
o="$(cd "$F1" && bash scripts/release/release_all.sh --qa-after-tag --yes --no-publish 2>&1)"; rc=$?
check "--qa-after-tag without --production is a usage error (exit 2)" "$rc" "2"
has "the usage error names --production" "--production" "$o"
check "the usage error created no tag" "$(tags_of "$F1")" "helixconstitution-v73.9 "

# --- 2. retest half is STILL required; the QA half is NOT demanded ---------------------------------------------
F2="$W/f2"; mkfix "$F2"; put_register "$F2"; commit_all "$F2" "register only"
b2="$(tags_of "$F2")"; rel "$F2"; o="$OUT"; rc=$RC
check "no retest record: refused (exit 1)" "$rc" "1"
has "the refusal names the missing retest half" "11.4.40 retest evidence ABSENT" "$o"
hasnt "the refusal does NOT demand the human QA record" "11.4.185 manual-QA confirmation ABSENT" "$o"
check "no tag was created" "$(tags_of "$F2")" "$b2"

# --- 3. a STALE retest is still refused ----------------------------------------------------------------------
F3="$W/f3"; mkfix "$F3"; put_retest "$F3"; put_register "$F3"; commit_all "$F3" "evidence"
printf '\n# a real code change\n' >>"$F3/scripts/release/extra_helper.sh"; commit_all "$F3" "code change after retest"
b3="$(tags_of "$F3")"; rel "$F3"; o="$OUT"; rc=$RC
check "stale retest: refused (exit 1)" "$rc" "1"
has "the stale retest is named as stale" "retest is STALE" "$o"
check "stale retest: no tag" "$(tags_of "$F3")" "$b3"

# --- 4. the huge-blocker register: absent / malformed / open all refuse ----------------------------------------
F4="$W/f4"; mkfix "$F4"; put_retest "$F4"; commit_all "$F4" "retest only"
b4="$(tags_of "$F4")"; rel "$F4"; o="$OUT"; rc=$RC
check "no huge-blocker register: refused (exit 1)" "$rc" "1"
has "the refusal names the absent register" "huge blocker register ABSENT" "$o"
check "no register: no tag" "$(tags_of "$F4")" "$b4"

F4b="$W/f4b"; mkfix "$F4b"; put_retest "$F4b"; put_register "$F4b" 'HB-1\tmaybe\tnot a status'; commit_all "$F4b" "malformed register"
rel "$F4b"; o="$OUT"; rc=$RC
check "a malformed register row (status outside open/closed): refused" "$rc" "1"
has "the refusal says the register is malformed" "huge blocker register MALFORMED" "$o"

F4c="$W/f4c"; mkfix "$F4c"; put_retest "$F4c"; put_register "$F4c" 'HB-1\tclosed\tfixed earlier' 'HB-2\topen\tthe build corrupts the record store'; commit_all "$F4c" "open blocker"
b4c="$(tags_of "$F4c")"; rel "$F4c"; o="$OUT"; rc=$RC
check "an OPEN huge blocker: refused (exit 1)" "$rc" "1"
has "the refusal names the open blocker id" "HB-2" "$o"
hasnt "a CLOSED row is not reported as open" "HB-1" "$(printf '%s' "$o" | grep -i 'open huge blocker' || true)"
check "open blocker: no tag" "$(tags_of "$F4c")" "$b4c"

# --- 5. parity is a real read-back: a remote that is BEHIND refuses -----------------------------------------------
F5="$W/f5"; mkfix "$F5"; put_retest "$F5"; put_register "$F5"; commit_all "$F5" "evidence"
git clone -q --bare "$F5/.git" "$W/f5.remote.git" 2>/dev/null
(cd "$F5" && git remote set-url alpha "$W/f5.remote.git")
printf 'more\n' >>"$F5/docs/qa/notes.md"; commit_all "$F5" "docs after the remote was cut (remote is now BEHIND)"
put_retest "$F5"; commit_all "$F5" "retest at the new head"
b5="$(tags_of "$F5")"; rel "$F5"; o="$OUT"; rc=$RC
check "a remote BEHIND HEAD: refused (exit 1)" "$rc" "1"
has "the refusal names the parity seam" "upstream parity" "$o"
check "behind remote: no tag" "$(tags_of "$F5")" "$b5"

# --- 6. the readiness trio may not be silently skipped in this mode ---------------------------------------------
F6="$W/f6"; mkfix "$F6"; put_retest "$F6"; put_register "$F6"
(cd "$F6" && git rm -q -f scripts/badges/compute_badges.sh); commit_all "$F6" "remove the badge gate"
b6="$(tags_of "$F6")"; rel "$F6"; o="$OUT"; rc=$RC
check "an absent readiness script: refused (exit 1)" "$rc" "1"
has "the refusal names the absent readiness check" "readiness check ABSENT" "$o"
check "absent readiness script: no tag" "$(tags_of "$F6")" "$b6"

# --- 7. everything green and NO human QA record: the tag is cut and says QA is pending --------------------------
F7="$W/f7"; mkfix "$F7"; put_retest "$F7"; put_register "$F7"; commit_all "$F7" "evidence"
rel "$F7"; o="$OUT"; rc=$RC
check "all seams green, no QA record: the release completes (rc 0)" "$rc" "0"
if (cd "$F7" && git rev-parse -q --verify refs/tags/helixconstitution-v74.0 >/dev/null); then ok "the production tag was created"; else bad "the production tag was not created"; fi
has "the changelog entry states QA is pending" "$PENDING" "$(cat "$F7/CHANGELOG.md")"
has "the tag message states QA is pending" "$PENDING" "$(cd "$F7" && git tag -l --format='%(contents)' helixconstitution-v74.0)"
has "the release report states QA is pending" "$PENDING" "$(cat "$F7/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
has "the release report records the readiness verdict" "readiness" "$(cat "$F7/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
has "the release report records parity" "parity" "$(cat "$F7/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
[ ! -e "$F7/docs/qa/release-evidence/manual-qa-latest.confirmed" ] && ok "the engine wrote NO manual-QA record" || bad "the engine wrote a manual-QA record"
[ ! -e "$F7/docs/qa/release-evidence/manual-qa-helixconstitution-v74.0.confirmed" ] && ok "the engine wrote no per-tag manual-QA record" || bad "the engine wrote a per-tag manual-QA record"

# --- 8. a pre-existing QA record is neither read nor counted: the PENDING line is still printed -------------------
F8="$W/f8"; mkfix "$F8"; put_retest "$F8"; put_register "$F8"
printf 'reviewer: old\ncommit: %s\ndate: x\nwhat: older cycle\n' "$(head_of "$F8")" >"$F8/docs/qa/release-evidence/manual-qa-latest.confirmed"
commit_all "$F8" "evidence incl. an old QA record"
rel "$F8"; o="$OUT"; rc=$RC
check "with an old QA record present the release still completes" "$rc" "0"
has "the changelog still says PENDING (the old record is not counted)" "$PENDING" "$(cat "$F8/CHANGELOG.md")"

# --- 9. regression: WITHOUT the flag, --production still demands the human record -------------------------------
F9="$W/f9"; mkfix "$F9"; put_retest "$F9"; put_register "$F9"; commit_all "$F9" "evidence"
b9="$(tags_of "$F9")"
o="$(cd "$F9" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; rc=$?
check "default --production still refuses without the QA record" "$rc" "1"
has "default --production still names the QA half" "11.4.185 manual-QA confirmation ABSENT" "$o"
check "default --production: no tag" "$(tags_of "$F9")" "$b9"

# --- 10. dry run with the flag changes nothing and prints what it would require --------------------------------
F10="$W/f10"; mkfix "$F10"; h10="$(head_of "$F10")"; b10="$(tags_of "$F10")"
o="$(cd "$F10" && bash scripts/release/release_all.sh --production --qa-after-tag 2>&1)"; rc=$?
check "dry run with --qa-after-tag exits 0" "$rc" "0"
check "dry run left HEAD unchanged" "$(head_of "$F10")" "$h10"
check "dry run created no tag" "$(tags_of "$F10")" "$b10"
has "dry run says QA is deferred to after the tag" "$PENDING" "$o"

# --- 11. the post-tag step: --confirm-manual-qa ----------------------------------------------------------------
TAGQ=helixconstitution-v74.0
TAGSHA="$(cd "$F7" && git rev-parse "$TAGQ^{commit}")"
cq() { (cd "$F7" && bash scripts/release/release_all.sh --confirm-manual-qa "$@" 2>&1); }

o="$(cd "$F7" && setsid bash scripts/release/release_all.sh --confirm-manual-qa "$TAGQ" --reviewer ops@example --what "flows QA-01..28" </dev/null 2>&1)"; rc=$?
check "no terminal: the confirmation is refused (exit 2)" "$rc" "2"
has "the refusal says a human terminal is required" "terminal" "$o"
[ ! -e "$F7/docs/qa/release-evidence/manual-qa-$TAGQ.confirmed" ] && ok "no terminal: nothing was written" || bad "no terminal: a record was written"

o="$(cd "$F7" && setsid bash scripts/release/release_all.sh --confirm-manual-qa nosuchtag --reviewer r --what w </dev/null 2>&1)"; rc=$?
check "an unknown tag is refused (exit 2)" "$rc" "2"
o="$(cd "$F7" && setsid bash scripts/release/release_all.sh --confirm-manual-qa "$TAGQ" --reviewer UNCONFIRMED --what w </dev/null 2>&1)"; rc=$?
check "reviewer UNCONFIRMED is refused (exit 2)" "$rc" "2"
o="$(cd "$F7" && setsid bash scripts/release/release_all.sh --confirm-manual-qa "$TAGQ" --what w </dev/null 2>&1)"; rc=$?
check "a missing --reviewer is refused (exit 2)" "$rc" "2"
o="$(cd "$F7" && setsid bash scripts/release/release_all.sh --confirm-manual-qa "$TAGQ" --reviewer r --what '' </dev/null 2>&1)"; rc=$?
check "an empty --what is refused (exit 2)" "$rc" "2"

if command -v script >/dev/null 2>&1; then
    # answering "n" writes nothing
    printf 'n\n' | (cd "$F7" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa $TAGQ --reviewer ops@example --what 'flows QA-01..28'" /dev/null) >"$W/cq_no.txt" 2>&1
    [ ! -e "$F7/docs/qa/release-evidence/manual-qa-$TAGQ.confirmed" ] && ok "answering 'n' wrote nothing" || bad "answering 'n' wrote a record"
    has "the prompt names the tag and the reviewer" "$TAGQ" "$(cat "$W/cq_no.txt")"
    # answering "y" records it
    h_before="$(head_of "$F7")"; t_before="$(tags_of "$F7")"
    printf 'y\n' | (cd "$F7" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa $TAGQ --reviewer ops@example --what 'flows QA-01..28' --findings 'none'" /dev/null) >"$W/cq_yes.txt" 2>&1
    rcy=$?
    check "a confirmed run exits 0" "$rcy" "0"
    pt="$F7/docs/qa/release-evidence/manual-qa-$TAGQ.confirmed"; lt="$F7/docs/qa/release-evidence/manual-qa-latest.confirmed"
    [ -f "$pt" ] && ok "the per-tag record exists" || bad "the per-tag record is missing"
    [ -f "$lt" ] && ok "the latest record exists" || bad "the latest record is missing"
    has "the record names the TAGGED commit (40 hex)" "commit: $TAGSHA" "$(cat "$pt" 2>/dev/null)"
    has "the record names the tag" "tag: $TAGQ" "$(cat "$pt" 2>/dev/null)"
    has "the record names the reviewer" "reviewer: ops@example" "$(cat "$pt" 2>/dev/null)"
    has "the record names the flows" "what: flows QA-01..28" "$(cat "$pt" 2>/dev/null)"
    check "the step did not commit" "$(head_of "$F7")" "$h_before"
    check "the step did not tag" "$(tags_of "$F7")" "$t_before"
    # the unchanged evidence_commit parser reads it, so the default FULL gate accepts the record for the tagged code
    parsed="$(sed -n "s/.*\"\?commit\"\?[[:space:]]*[:=][[:space:]]*\"\?\([0-9a-f]\{7,40\}\)\"\?.*/\1/p" "$lt" | head -1)"
    check "the existing evidence_commit shape parses the latest record" "$parsed" "$TAGSHA"
    # never overwritten
    printf 'y\n' | (cd "$F7" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa $TAGQ --reviewer other --what again" /dev/null) >"$W/cq_again.txt" 2>&1
    rc2=$?
    awk -v r="$rc2" 'BEGIN{exit !(r!=0)}' && ok "a second confirmation of the same tag is refused" || bad "a second confirmation overwrote the record"
    has "the first reviewer is still on record" "reviewer: ops@example" "$(cat "$pt" 2>/dev/null)"
else
    skip "interactive confirmation cases: script(1) is not installed on this host, so the pty path was NOT exercised"
fi


# --- 12. paired mutations (section 1.1): each seam, removed from a COPY of the engine, must let the bad fixture through --
# A seam whose removal changes nothing is decoration. Every mutant is applied with sed to the fixture's own copy of the
# engine, so the engine under test is never touched.
mutant() { # name dir sed-expression  -> mutates the fixture's engine copy and commits it
    local d="$2"
    sed -i "$3" "$d/scripts/release/release_all.sh"
    if ! (cd "$d" && bash -n scripts/release/release_all.sh) 2>/dev/null; then bad "mutant $1 does not parse (the mutation itself is broken)"; return 1; fi
    if (cd "$d" && git diff --quiet -- scripts/release/release_all.sh); then bad "mutant $1 changed nothing (the pattern no longer matches the engine)"; return 1; fi
    commit_all "$d" "mutant $1"
    # the mutant edits a non-generated path, which would make any earlier retest record STALE and refuse for the wrong
    # reason: record the retest again at the mutant's own HEAD (not for the M1 fixture, whose point is its absence)
    if [ -e "$d/docs/qa/release-evidence/retest-latest.json" ]; then put_retest "$d"; commit_all "$d" "retest at mutant head"; fi
}
SEAMFN='/^require_qa_after_tag_seams()/,/^}/'

M1="$W/m1"; mkfix "$M1"; put_register "$M1"; commit_all "$M1" "register only"          # NO retest record
mutant M1-retest-not-required "$M1" "$SEAMFN s/evidence_half_retest || missing=1/:/" && { rel "$M1"; check "M1 (retest half dropped): the missing retest record no longer refuses, so the case DETECTS the mutant" "$RC" "0"; }

M2="$W/m2"; mkfix "$M2"; put_retest "$M2"; put_register "$M2" 'HB-2\topen\tblocker'; commit_all "$M2" "open blocker"
mutant M2-register-ignored "$M2" "$SEAMFN s/huge_blocker_register || missing=1/:/" && { rel "$M2"; check "M2 (huge-blocker register dropped): an open blocker no longer refuses, so the case DETECTS the mutant" "$RC" "0"; }

M3="$W/m3"; mkfix "$M3"; put_retest "$M3"; put_register "$M3"; commit_all "$M3" "evidence"
git clone -q --bare "$M3/.git" "$W/m3.remote.git" 2>/dev/null; (cd "$M3" && git remote set-url alpha "$W/m3.remote.git")
printf 'more\n' >>"$M3/docs/qa/notes.md"; commit_all "$M3" "ahead of the remote"; put_retest "$M3"; commit_all "$M3" "retest at head"
mutant M3-parity-skipped "$M3" 's/if \[ "\$DO_IT" -eq 1 \]; then parity_seam; else/if [ "$DO_IT" -eq 1 ]; then :; else/' && { rel "$M3"; hasnt "M3 (parity call dropped): a BEHIND remote is no longer reported, so the case DETECTS the mutant" "upstream parity not proven" "$OUT"; }

M4="$W/m4"; mkfix "$M4"; put_retest "$M4"; put_register "$M4"; (cd "$M4" && git rm -q -f scripts/badges/compute_badges.sh); commit_all "$M4" "remove badge gate"
mutant M4-readiness-absence-allowed "$M4" "$SEAMFN s/\[ -x \"\$PROJECT_ROOT\/\$rs\" \] || {/true || {/" && { rel "$M4"; hasnt "M4 (absent readiness check allowed): the absence is no longer reported, so the case DETECTS the mutant" "readiness check ABSENT" "$OUT"; }

M5="$W/m5"; mkfix "$M5"; put_retest "$M5"; put_register "$M5"; commit_all "$M5" "evidence"                   # all green, no QA record
mutant M5-mode-reverts-to-full "$M5" 's/if \[ "\$QA_AFTER_TAG" -eq 1 \]; then require_qa_after_tag_seams; else require_full_release_evidence; fi/require_full_release_evidence/' \
    && { rel "$M5"; check "M5 (mode demands the human record again): the all-green release now refuses, so the case DETECTS the mutant" "$RC" "1"; }

M6="$W/m6"; mkfix "$M6"; put_retest "$M6"; put_register "$M6"; commit_all "$M6" "evidence"
mutant M6-no-pending-label "$M6" 's/_label="release — \$QA_PENDING_TEXT"/_label="release"/' \
    && { rel "$M6"; hasnt "M6 (changelog label without PENDING): the changelog no longer says PENDING, so the case DETECTS the mutant" "$PENDING" "$(cat "$M6/CHANGELOG.md")"; }

M7="$W/m7"; mkfix "$M7"; put_retest "$M7"; put_register "$M7"; commit_all "$M7" "evidence"
mutant M7-no-pending-in-tag-message "$M7" 's/_tagmsg="\$TAG — \$QA_PENDING_TEXT"/_tagmsg="$TAG"/' \
    && { rel "$M7"; hasnt "M7 (tag message without PENDING): the tag message no longer says PENDING, so the case DETECTS the mutant" "$PENDING" "$(cd "$M7" && git tag -l --format='%(contents)' helixconstitution-v74.0)"; }

if command -v script >/dev/null 2>&1; then
    M8="$W/m8"; mkfix "$M8"; put_retest "$M8"; put_register "$M8"; commit_all "$M8" "evidence"
    (cd "$M8" && git tag -a helixconstitution-v74.0 -m t) >/dev/null 2>&1
    mutant M8-overwrite-allowed "$M8" 's/\[ ! -e "\$q_tag_file" \] || die 1/true || die 1/' && {
        for who in first second; do
            printf 'y\n' | (cd "$M8" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa helixconstitution-v74.0 --reviewer $who --what w" /dev/null) >/dev/null 2>&1
        done
        has "M8 (overwrite check dropped): the second reviewer replaces the first, so the case DETECTS the mutant" "reviewer: second" "$(cat "$M8/docs/qa/release-evidence/manual-qa-helixconstitution-v74.0.confirmed" 2>/dev/null)"
    }
fi


# ============================== round 2 (independent review r1: F1..F11) ==========================================
# consumer-shaped fixture: the engine is run from THIS checkout against a project root that has its own copy of
# neither the tagger nor the reviewed-digest seam (the shape of every consuming project).
mkconsumer() { # dir
    mkfix "$1"
    (cd "$1" && git rm -q -f scripts/release/tag_and_release.sh scripts/release/lib/require_independent_digests.sh scripts/release/release_all.sh)
    commit_all "$1" "consumer shape"
}
relc() { OUT="$(cd "$1" && bash "$SRC" --production --qa-after-tag --yes --no-publish 2>&1)"; RC=$?; }
tagmsg_of() { (cd "$1" && git tag -l --format='%(contents)' "$2"); }
sha12() { (cd "$1" && git rev-parse --short=12 "$2"); }

# --- 13. F2: a zero-byte register is not "0 open blockers" ------------------------------------------------------
F13a="$W/f13a"; mkfix "$F13a"; put_retest "$F13a"; mkdir -p "$F13a/docs/qa/release-evidence"; : >"$F13a/docs/qa/release-evidence/huge_blockers.tsv"
commit_all "$F13a" "zero-byte register"; b="$(tags_of "$F13a")"; rel "$F13a"
check "F2: a zero-byte register is refused (exit 1)" "$RC" "1"
has "F2: the refusal says the register is malformed/empty" "huge blocker register MALFORMED" "$OUT"
check "F2: zero-byte register: no tag" "$(tags_of "$F13a")" "$b"
F13a2="$W/f13a2"; mkfix "$F13a2"; put_retest "$F13a2"; printf 'id\tstatus\tsummary\n' >"$F13a2/docs/qa/release-evidence/huge_blockers.tsv"; commit_all "$F13a2" "header-only register"
rel "$F13a2"; check "F2 control: a header-only register (no rows) is still accepted" "$RC" "0"

# --- 14. F3: the tag message says PENDING on the fallback path too (no tagger) ----------------------------------
F14="$W/f14"; mkfix "$F14"; (cd "$F14" && git rm -q -f scripts/release/tag_and_release.sh); commit_all "$F14" "no tagger"; put_retest "$F14"; put_register "$F14"; commit_all "$F14" "evidence"
o="$(cd "$F14" && bash scripts/release/release_all.sh --production --qa-after-tag 2>&1)"
case "$o" in *"git tag -a"*"$PENDING"*) ok "F3: the dry-run tag line carries PENDING" ;; *) bad "F3: the dry-run tag line lacks PENDING" ;; esac
rel "$F14"; check "F3: the fallback release completes" "$RC" "0"
has "F3: the fallback tag message carries PENDING" "$PENDING" "$(tagmsg_of "$F14" helixconstitution-v74.0)"
F14c="$W/f14c"; mkconsumer "$F14c"; put_retest "$F14c"; put_register "$F14c"; commit_all "$F14c" "evidence"; relc "$F14c"; OUT14c="$OUT"
check "F3: a consumer-shaped release completes" "$RC" "0"
has "F3: the consumer tag message carries PENDING" "$PENDING" "$(tagmsg_of "$F14c" helixconstitution-v74.0)"

# --- 15. F4: the evidence lines state what ran, name the commits, and give the register's provenance ---------------
has "F4: the consumer digests line says not applicable" "independent-review digests not applicable" "$(printf '%s\n' "$OUT14c" | grep 'readiness (§11.4.236)')"
hasnt "F4: ... and never says digests ok" "digests ok" "$(printf '%s\n' "$OUT14c" | grep 'readiness (§11.4.236)')"
rc15="$(cat "$F14c/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
has "F4: the report's digests state is not applicable" "independent-review digests not applicable" "$rc15"
hasnt "F4: the report never says digests ok for a consumer" "digests ok" "$rc15"
# the constitution-shaped release of section 7 (F7), read back
o7="$(cat "$F7/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
TSHA7="$(cd "$F7" && git rev-parse helixconstitution-v74.0^{commit})"
has "F4: the report names the tagged commit" "the tagged commit is \`$TSHA7\`" "$o7"
has "F4: the report says the checks ran at a commit" "the checks ran at \`" "$o7"
has "F4: the readiness line says badges ok" "badges --check ok" "$o7"
has "F4: the readiness line says the suite manifest ok" "suite manifest ok" "$o7"
has "F4: the readiness line says digests ok where the check ran" "independent-review digests ok" "$o7"
RET7="$(sed -n 's/.*"commit":"\([0-9a-f]*\)".*/\1/p' "$F7/docs/qa/release-evidence/retest-latest.json" | head -1)"
has "F4: the readiness line names the retest commit" "retest record names ${RET7:0:12}" "$o7"
has "F4: the report states the register provenance (hand-maintained, last commit)" "hand-maintained, last changed in " "$o7"
has "F4: the report counts the register rows and open rows" "0 rows, 0 open" "$o7"
has "F4: the parity line names the commit that is tagged next" "every upstream reads ${TSHA7:0:12}" "$o7"
has "F4: the parity line names the branch" "on main" "$o7"
hasnt "F4: no 'not computed' stands in for a seam" "not computed" "$o7"

# --- 16. F5: --qa-after-tag with --publish-only is refused (it would skip every seam) ---------------------------
F16="$W/f16"; mkfix "$F16"; b="$(tags_of "$F16")"
o="$(cd "$F16" && bash scripts/release/release_all.sh --production --qa-after-tag --publish-only --yes 2>&1)"; rc=$?
check "F5: --qa-after-tag --publish-only is a usage error (exit 2)" "$rc" "2"
has "F5: the refusal names --publish-only" "--publish-only" "$o"
check "F5: no tag" "$(tags_of "$F16")" "$b"

# --- 17. F6: the relaxation is bounded: an unconfirmed PENDING production tag blocks the next one ------------------
F17="$W/f17"; mkfix "$F17"; put_retest "$F17"; put_register "$F17"; commit_all "$F17" "evidence"
rel "$F17"; check "F6: the first --qa-after-tag release completes" "$RC" "0"
OWED1="docs/qa/release-evidence/manual-qa-owed-helixconstitution-v74.0.md"
if (cd "$F17" && git cat-file -e "helixconstitution-v74.0:$OWED1" 2>/dev/null); then ok "F6: the owed-confirmation item file is IN the tagged tree"; else bad "F6: the owed-confirmation item file is not in the tagged tree"; fi
has "F6: the item file names the placeholder id" "CON-PENDING-MANUAL-QA-helixconstitution-v74.0" "$(cat "$F17/$OWED1" 2>/dev/null)"
has "F6: the run output names the owed item" "CON-PENDING-MANUAL-QA-helixconstitution-v74.0" "$OUT"
has "F6: the release report names the owed item" "CON-PENDING-MANUAL-QA-helixconstitution-v74.0" "$(cat "$F17/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"
# a second release on top of the unconfirmed tag
sed -i '/^## Unreleased/a\- a second change' "$F17/CHANGELOG.md"; commit_all "$F17" "a second change"; put_retest "$F17"; commit_all "$F17" "retest at head"
b17="$(tags_of "$F17")"; rel "$F17"
check "F6: a second --qa-after-tag release on an UNCONFIRMED earlier PENDING tag is refused (exit 1)" "$RC" "1"
has "F6: the refusal names the earlier tag" "helixconstitution-v74.0" "$OUT"
has "F6: the refusal names the absent confirmation file" "manual-qa-helixconstitution-v74.0.confirmed" "$OUT"
check "F6: the refused second release created no tag" "$(tags_of "$F17")" "$b17"
# confirm it (a record file as --confirm-manual-qa writes it), then the next release is allowed
printf 'commit: %s\ntag: helixconstitution-v74.0\nreviewer: ops@example\nwhat: flows\n' "$(cd "$F17" && git rev-parse helixconstitution-v74.0^{commit})" >"$F17/docs/qa/release-evidence/manual-qa-helixconstitution-v74.0.confirmed"
commit_all "$F17" "confirmation recorded"; put_retest "$F17"; commit_all "$F17" "retest at head"
rel "$F17"; check "F6: once the earlier tag is confirmed the next release completes" "$RC" "0"
check "F6: ... and one more tag exists" "$(tags_of "$F17" | wc -w | tr -d ' ')" "$(( $(printf '%s' "$b17" | wc -w) + 1 ))"

# --- 18. F7: the record states its independence honestly; a tag with '/' cannot partial-write -----------------------
F18="$W/f18"; mkfix "$F18"; (cd "$F18" && git tag -a qa-t1 -m t && git tag -a a/b -m t)
o="$(cd "$F18" && setsid bash scripts/release/release_all.sh --confirm-manual-qa a/b --reviewer r --what w </dev/null 2>&1)"; rc=$?
check "F7: a tag containing '/' is refused (exit 2)" "$rc" "2"
has "F7: the refusal says the tag cannot be a file name" "cannot be used in a file name" "$o"
if [ -d "$F18/docs/qa/release-evidence" ]; then bad "F7: the refused tag created the evidence directory"; else ok "F7: the refused tag wrote nothing at all"; fi
if command -v script >/dev/null 2>&1; then
    printf 'y\n' | (cd "$F18" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t1 --reviewer ops@example --what 'flows QA-01'" /dev/null) >"$W/f18.out" 2>&1
    rec="$(cat "$F18/docs/qa/release-evidence/manual-qa-qa-t1.confirmed" 2>/dev/null)"
    has "F7: the record carries an honest independence field" "independence: unverified" "$rec"
    has "F7: ... that says only a terminal answered" "not who sat at it" "$rec"
    has "F7: the record says it is engine-written and the approval is pending" "engine-written: yes" "$rec"
    has "F7: ... and that the operator approval (11.4.66) is pending" "PENDING" "$rec"
    has "F8: --findings defaults to 'not stated', never 'none'" "findings: not stated" "$rec"
    hasnt "F8: ... never the word none as a default" "findings: none" "$rec"
    check "F7: commit: is still the first line (the parser's first match)" "$(head -1 "$F18/docs/qa/release-evidence/manual-qa-qa-t1.confirmed")" "commit: $(cd "$F18" && git rev-parse 'qa-t1^{commit}')"
    ls "$F18/docs/qa/release-evidence"/.manual-qa.* >/dev/null 2>&1 && bad "F7: a temp file was left behind" || ok "F7: no temp file is left behind"
else
    skip "F7/F8 record-content cases need script(1), which is not installed on this host"
fi

# --- 19. F9: --help prints the whole header, down to the last option -----------------------------------------------
h="$(bash "$SRC" --help 2>&1)"
has "F9: --help lists --quiet" "--quiet" "$h"
has "F9: --help lists -h | --help" "-h | --help" "$h"
has "F9: --help lists --confirm-manual-qa" "--confirm-manual-qa" "$h"

# --- 20. the release-notes body says PENDING (the function is run from the engine under test) -----------------------
notes_for() { # engine-file qa-after-tag(0|1) -> prints the notes file
    local eng="$1" qa="$2" d="$W/notes.$RANDOM"; mkfix "$d"
    sed -n '/^make_notes()/,/^}/p' "$eng" >"$d/mk.sh"
    ( cd "$d" && PROJECT_ROOT="$d" TAG=helixconstitution-v74.0 CLASS=release CHANGELOG_REL=CHANGELOG.md RUN_TMP="$d" SCRIPT_DIR="$d/scripts/release" \
        QA_AFTER_TAG="$qa" QA_PENDING_TEXT="$PENDING" NOTES="" bash -c 'say(){ :; }; die(){ echo "die: $2" >&2; exit 1; }; source ./mk.sh; make_notes; cat "$NOTES"' 2>&1 )
}
n1="$(notes_for "$SRC" 1)"; n0="$(notes_for "$SRC" 0)"
has "RM08: the release notes of a --qa-after-tag run say PENDING" "$PENDING" "$n1"
hasnt "RM08 control: the notes of a plain run do not" "$PENDING" "$n0"
has "RM08 control: the notes harness produced real notes" "helixconstitution-v74.0" "$n1"

# --- 21. cases that the reviewer's mutants RM01..RM10 exposed as unguarded (F11) -----------------------------------
# Each builder makes ONE bad fixture; section 21 runs it against the real engine (refused), section 22 against a
# one-line mutant of the engine (must get through), so every case is paired with its own mutation.
b_parity2()   { mkfix "$1"; printf '#!/usr/bin/env bash\necho "cannot determine"; exit 2\n' >"$1/scripts/sync/verify_upstream_parity.sh"; chmod +x "$1/scripts/sync/verify_upstream_parity.sh"; put_register "$1"; commit_all "$1" "parity stand-in: exit 2"; put_retest "$1"; commit_all "$1" "retest"; }
b_noparity()  { mkfix "$1"; (cd "$1" && git rm -q -f scripts/sync/verify_upstream_parity.sh); put_register "$1"; commit_all "$1" "no parity script"; put_retest "$1"; commit_all "$1" "retest"; }
b_nodigest()  { mkfix "$1"; (cd "$1" && git rm -q -f scripts/release/lib/require_independent_digests.sh); put_register "$1"; commit_all "$1" "no digest script"; put_retest "$1"; commit_all "$1" "retest"; }
b_norunner()  { mkfix "$1"; (cd "$1" && git rm -q -f scripts/run_full_suite.sh); put_register "$1"; commit_all "$1" "no suite runner"; put_retest "$1"; commit_all "$1" "retest"; }
b_wronghdr()  { mkfix "$1"; put_retest "$1"; mkdir -p "$1/docs/qa/release-evidence"; printf 'id\tfoo\tbar\n' >"$1/docs/qa/release-evidence/huge_blockers.tsv"; commit_all "$1" "wrong header"; }
b_hashopen()  { mkfix "$1"; put_retest "$1"; put_register "$1" 'HB-9\topen\tsee PR #77 for the details'; commit_all "$1" "open row with a # inside"; }
b_zerobyte()  { mkfix "$1"; put_retest "$1"; mkdir -p "$1/docs/qa/release-evidence"; : >"$1/docs/qa/release-evidence/huge_blockers.tsv"; commit_all "$1" "zero-byte register"; }
b_notagger()  { mkfix "$1"; (cd "$1" && git rm -q -f scripts/release/tag_and_release.sh); commit_all "$1" "no tagger"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; }
b_green()     { mkfix "$1"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; }
b_sidetag()   { mkfix "$1"; (cd "$1" && git checkout -q -b side && printf 'x\n' >side.txt && git add side.txt && git commit -qm side && git tag -a sidetag -m t && git checkout -q main); }
confirm_nopty() { (cd "$1" && setsid bash scripts/release/release_all.sh --confirm-manual-qa "$2" --reviewer r --what w </dev/null 2>&1); }

F21a="$W/f21a"; b_parity2 "$F21a"; b="$(tags_of "$F21a")"; rel "$F21a"
check "RM01: parity exit 2 (could not determine) refuses (exit 1)" "$RC" "1"
has "RM01: the refusal says 2 is never a pass" "exit 2" "$OUT"
check "RM01: no tag" "$(tags_of "$F21a")" "$b"
F21b="$W/f21b"; b_noparity "$F21b"; b="$(tags_of "$F21b")"; rel "$F21b"
check "RM02: an absent parity verifier refuses (exit 1)" "$RC" "1"
has "RM02: the refusal names the absent verifier" "upstream parity check ABSENT" "$OUT"
check "RM02: no tag" "$(tags_of "$F21b")" "$b"
F21c="$W/f21c"; b_nodigest "$F21c"; b="$(tags_of "$F21c")"; rel "$F21c"
check "RM03: an absent reviewed-digest script refuses (exit 1)" "$RC" "1"
has "RM03: the refusal names the digest seam" "independent-review digests: FAILED" "$OUT"
check "RM03: no tag" "$(tags_of "$F21c")" "$b"
F21d="$W/f21d"; b_norunner "$F21d"; b="$(tags_of "$F21d")"; rel "$F21d"
check "RM04: an absent suite runner refuses (exit 1)" "$RC" "1"
has "RM04: the refusal names the suite runner" "readiness check ABSENT: scripts/run_full_suite.sh" "$OUT"
check "RM04: no tag" "$(tags_of "$F21d")" "$b"
F21e="$W/f21e"; b_wronghdr "$F21e"; rel "$F21e"
check "RM05: a header whose 2nd and 3rd columns are wrong is refused (exit 1)" "$RC" "1"
has "RM05: the refusal says malformed" "huge blocker register MALFORMED" "$OUT"
F21f="$W/f21f"; b_hashopen "$F21f"; rel "$F21f"
check "RM06: an OPEN row whose summary contains '#' is still refused (exit 1)" "$RC" "1"
has "RM06: the refusal names HB-9" "HB-9" "$OUT"
F21g="$W/f21g"; mkfix "$F21g"; put_retest "$F21g"; put_register "$F21g" '# a comment line' 'HB-1\tclosed\tdone'; commit_all "$F21g" "register with a comment line"
rel "$F21g"; check "RM06 control: a column-0 comment line and a closed row are accepted" "$RC" "0"
F21h="$W/f21h"; b_sidetag "$F21h"; o="$(confirm_nopty "$F21h" sidetag)"; rc=$?
has "RM07: a tag that is not an ancestor of HEAD is refused as such" "not an ancestor of HEAD" "$o"

# --- 22. the reviewer's mutants RM01..RM10 and the round-2 mutants, as one-line mutations of a fixture's engine copy ----
# Every mutant must change exactly one line (checked), parse, and let its bad fixture through / drop its label.
mutant1() { # name dir sed-expression -> mutates the fixture's engine copy, checks it is a ONE-line change, commits
    local d="$2" st
    sed -i "$3" "$d/scripts/release/release_all.sh"
    bash -n "$d/scripts/release/release_all.sh" 2>/dev/null || { bad "mutant $1 does not parse"; return 1; }
    st="$(cd "$d" && git diff --numstat -- scripts/release/release_all.sh | cut -f1,2 | tr '\t' ' ')"
    [ "$st" = "1 1" ] || { bad "mutant $1 is not a one-line change (numstat [$st]): the pattern no longer matches the engine"; return 1; }
    commit_all "$d" "mutant $1"
    if [ -e "$d/docs/qa/release-evidence/retest-latest.json" ]; then put_retest "$d"; commit_all "$d" "retest at mutant head"; fi
}
PARITYFN='/^parity_seam()/,/^}/'
M="$W/rm01"; b_parity2 "$M"; mutant1 RM01 "$M" "$PARITYFN s/if \[ \"\\\$prc\" -ne 0 \]; then/if [ \"\$prc\" -eq 1 ]; then/" && { rel "$M"; check "RM01 mutant (parity exit 2 counted as a pass): the stand-in verifier now gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm02"; b_noparity "$M"; mutant1 RM02 "$M" "$PARITYFN s/\[ -f \"\\\$p\" \] || die 1 \"upstream parity check ABSENT/[ -f \"\$p\" ] || return 0; : \"upstream parity check ABSENT/" && { rel "$M"; check "RM02 mutant (absent verifier skips): the release now gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm03"; b_nodigest "$M"; mutant1 RM03 "$M" '/missing or not executable)"; validate_fail=1/ s/; validate_fail=1$//' && { rel "$M"; check "RM03 mutant (VALIDATE no longer fails on an absent digest script): the release gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm04"; b_norunner "$M"; mutant1 RM04 "$M" "$SEAMFN s#for rs in scripts/badges/compute_badges.sh scripts/run_full_suite.sh; do#for rs in scripts/badges/compute_badges.sh; do#" && { rel "$M"; check "RM04 mutant (suite runner dropped from the absence loop): gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm05"; b_wronghdr "$M"; mutant1 RM05 "$M" 's/NR==1 { if ($1!="id" || $2!="status" || $3!="summary")/NR==1 { if ($1!="id")/' && { rel "$M"; check "RM05 mutant (header checks column 1 only): a wrong header gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm06"; b_hashopen "$M"; mutant1 RM06 "$M" 's#/^\[\[:space:\]\]\*\$/ || /^\#/ { next }#/^[[:space:]]*$/ || /\#/ { next }#' && { rel "$M"; check "RM06 mutant ('#' anywhere is a comment): the open row gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm07"; b_sidetag "$M"; mutant1 RM07 "$M" 's/^    git -C "$PROJECT_ROOT" merge-base --is-ancestor "$qsha" HEAD 2>\/dev\/null \\$/    true \\/' && { o="$(confirm_nopty "$M" sidetag)"; hasnt "RM07 mutant (ancestor check removed): the not-an-ancestor refusal is gone, so the case DETECTS it" "not an ancestor of HEAD" "$o"; }
cp "$SRC" "$W/rm08.sh"; sed -i 's/^    \[ "$QA_AFTER_TAG" -eq 0 \] || _qa_note=/    true || _qa_note=/' "$W/rm08.sh"
if [ "$(diff "$SRC" "$W/rm08.sh" | grep -c '^>')" = 1 ]; then n8="$(notes_for "$W/rm08.sh" 1)"; has "RM08 mutant: the harness still produced real notes" "helixconstitution-v74.0" "$n8"; hasnt "RM08 mutant (notes without PENDING): the notes no longer say PENDING, so the case DETECTS it" "$PENDING" "$n8"; else bad "RM08 mutant is not a one-line change"; fi
M="$W/rm09"; b_green "$M"; mutant1 RM09 "$M" 's/^    RDY_VERDICT="badges.*$/    RDY_VERDICT=""/' && { rel "$M"; check "RM09 mutant: the release completes (the report below exists)" "$RC" "0"; hasnt "RM09 mutant (blank readiness verdict): the report no longer says badges ok, so the case DETECTS it" "badges --check ok" "$(cat "$M/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"; }
M="$W/rm10"; b_green "$M"; mutant1 RM10 "$M" 's/^    PARITY_VERDICT="every upstream reads.*$/    PARITY_VERDICT=""/' && { rel "$M"; check "RM10 mutant: the release completes (the report below exists)" "$RC" "0"; hasnt "RM10 mutant (blank parity verdict): the report no longer says every upstream reads, so the case DETECTS it" "every upstream reads" "$(cat "$M/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"; }
# round-2 mutants for the fixes themselves
M="$W/fm1"; b_zerobyte "$M"; mutant1 FM1-F2 "$M" 's/if (NR==0) print "MALFORMED 0 the file is empty: a register needs its header line"; //' && { rel "$M"; check "FM1 mutant (empty-file clause dropped): a zero-byte register gets through, so the F2 case DETECTS it" "$RC" "0"; }
M="$W/fm2"; b_notagger "$M"; mutant1 FM2-F3 "$M" 's/git tag -a "$TAG" -m "$_tagmsg" || die 1/git tag -a "$TAG" -m "$TAG" || die 1/' && { rel "$M"; check "FM2 mutant: the release still completes (so the empty-of-PENDING message below is real, not a refusal)" "$RC" "0"; hasnt "FM2 mutant (fallback tag message without PENDING): the F3 case DETECTS it" "$PENDING" "$(tagmsg_of "$M" helixconstitution-v74.0)"; }
M="$W/fm3"; b_green "$M"; mutant1 FM3-F5 "$M" 's/^    || die 2 "--qa-after-tag cannot be combined with --publish-only/    || : "--qa-after-tag cannot be combined with --publish-only/' && { o="$(cd "$M" && bash scripts/release/release_all.sh --production --qa-after-tag --publish-only --yes 2>&1)"; hasnt "FM3 mutant (publish-only refusal removed): the refusal text is gone, so the F5 case DETECTS it" "cannot be combined with --publish-only" "$o"; }
M="$W/fm4"; b_green "$M"; rel "$M"
sed -i '/^## Unreleased/a\- a second change' "$M/CHANGELOG.md"; commit_all "$M" "a second change"
mutant1 FM4-F6 "$M" 's/^        \[ -f "$RELEASE_EVIDENCE_DIR\/manual-qa-${t\/\/\\\/\/_}.confirmed" \] && continue/        true \&\& continue/' && { put_retest "$M"; commit_all "$M" "retest"; rel "$M"; check "FM4 mutant (earlier-tag confirmation not checked): the chained release gets through, so the F6 case DETECTS it" "$RC" "0"; }
M="$W/fm7"; mkfix "$M"; (cd "$M" && git tag -a a/b -m t)
mutant1 FM7-F7 "$M" 's#""|\*/\*|\*\[\[:space:\]\]\*|\.\*) die 2 "--confirm-manual-qa: tag#"@@never@@") die 2 "--confirm-manual-qa: tag#' && { o="$(confirm_nopty "$M" a/b)"; hasnt "FM7 mutant (tag-name check removed): the file-name refusal is gone, so the F7 case DETECTS it" "cannot be used in a file name" "$o"; }
if command -v script >/dev/null 2>&1; then
    M="$W/fm5"; mkfix "$M"; (cd "$M" && git tag -a qa-t1 -m t)
    mutant1 FM5-F7 "$M" 's/independence: unverified — the engine proved/independence: verified — the engine proved/' && {
        printf 'y\n' | (cd "$M" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t1 --reviewer r --what w" /dev/null) >/dev/null 2>&1
        has "FM5 mutant: the record exists" "commit:" "$(cat "$M/docs/qa/release-evidence/manual-qa-qa-t1.confirmed" 2>/dev/null)"; hasnt "FM5 mutant (independence claimed verified): the honest field is gone, so the F7 case DETECTS it" "independence: unverified" "$(cat "$M/docs/qa/release-evidence/manual-qa-qa-t1.confirmed" 2>/dev/null)"; }
fi

printf '\nPASS=%d FAIL=%d SKIP=%d\n' "$PASS" "$FAIL" "$SKIPN"
[ "$FAIL" -eq 0 ]
