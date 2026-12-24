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
has "F4: the report says the checks ran on the tree prepared from a commit" "the checks ran on the tree prepared from \`" "$o7"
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
        QA_AFTER_TAG="$qa" QA_PENDING_NOW="$qa" QA_PENDING_TEXT="$PENDING" NOTES="" bash -c 'say(){ :; }; die(){ echo "die: $2" >&2; exit 1; }; source ./mk.sh; make_notes; cat "$NOTES"' 2>&1 )
}
n1="$(notes_for "$SRC" 1)"; n0="$(notes_for "$SRC" 0)"
has "RM08: the release notes of a --qa-after-tag run say PENDING" "$PENDING" "$n1"
hasnt "RM08 control: the notes of a plain run do not" "$PENDING" "$n0"
has "RM08 control: the notes harness produced real notes" "helixconstitution-v74.0" "$n1"

# --- 21. cases that the reviewer's mutants RM01..RM10 exposed as unguarded (F11) -----------------------------------
# Each builder makes ONE bad fixture; section 21 runs it against the real engine (refused), section 22 against a
# one-line mutant of the engine (must get through), so every case is paired with its own mutation.
b_parity2()   { mkfix "$1"; printf '#!/usr/bin/env bash\necho "RESULT: CANNOT-DETERMINE (1 undetermined) -- exit 2 (never a pass)"; exit 2\n' >"$1/scripts/sync/verify_upstream_parity.sh"; chmod +x "$1/scripts/sync/verify_upstream_parity.sh"; put_register "$1"; commit_all "$1" "parity stand-in: exit 2"; put_retest "$1"; commit_all "$1" "retest"; }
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
M="$W/rm06"; b_hashopen "$M"; mutant1 RM06 "$M" 's#^        /^\[\[:space:\]\]\*\$/ || /^\#/ {.*$#        /^[[:space:]]*$/ || /\#/ { next }#' && { rel "$M"; check "RM06 mutant ('#' anywhere is a comment): the open row gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/rm07"; b_sidetag "$M"; mutant1 RM07 "$M" 's/^    git -C "$PROJECT_ROOT" merge-base --is-ancestor "$qsha" HEAD 2>\/dev\/null \\$/    true \\/' && { o="$(confirm_nopty "$M" sidetag)"; hasnt "RM07 mutant (ancestor check removed): the not-an-ancestor refusal is gone, so the case DETECTS it" "not an ancestor of HEAD" "$o"; }
cp "$SRC" "$W/rm08.sh"; sed -i 's/^    \[ "$QA_PENDING_NOW" -eq 0 \] || _qa_note=/    true || _qa_note=/' "$W/rm08.sh"
if [ "$(diff "$SRC" "$W/rm08.sh" | grep -c '^>')" = 1 ]; then n8="$(notes_for "$W/rm08.sh" 1)"; has "RM08 mutant: the harness still produced real notes" "helixconstitution-v74.0" "$n8"; hasnt "RM08 mutant (notes without PENDING): the notes no longer say PENDING, so the case DETECTS it" "$PENDING" "$n8"; else bad "RM08 mutant is not a one-line change"; fi
M="$W/rm09"; b_green "$M"; mutant1 RM09 "$M" 's/^    RDY_VERDICT="badges.*$/    RDY_VERDICT=""/' && { rel "$M"; check "RM09 mutant: the release completes (the report below exists)" "$RC" "0"; hasnt "RM09 mutant (blank readiness verdict): the report no longer says badges ok, so the case DETECTS it" "badges --check ok" "$(cat "$M/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"; }
M="$W/rm10"; b_green "$M"; mutant1 RM10 "$M" 's/^    PARITY_VERDICT="every upstream reads.*$/    PARITY_VERDICT=""/' && { rel "$M"; check "RM10 mutant: the release completes (the report below exists)" "$RC" "0"; hasnt "RM10 mutant (blank parity verdict): the report no longer says every upstream reads, so the case DETECTS it" "every upstream reads" "$(cat "$M/docs/qa/releases/helixconstitution-v74.0.md" 2>/dev/null)"; }
# round-2 mutants for the fixes themselves
M="$W/fm1"; b_zerobyte "$M"; mutant1 FM1-F2 "$M" 's/if (NR==0) print "MALFORMED 0 the file is empty: a register needs its header line"; //' && { rel "$M"; check "FM1 mutant (empty-file clause dropped): a zero-byte register gets through, so the F2 case DETECTS it" "$RC" "0"; }
M="$W/fm2"; b_notagger "$M"; mutant1 FM2-F3 "$M" 's/git tag -a "$TAG" -m "$_tagmsg" || die 1/git tag -a "$TAG" -m "$TAG" || die 1/' && { rel "$M"; check "FM2 mutant: the tag-message read-back now refuses the release (round 3: a tag that dropped PENDING is caught, not shipped)" "$RC" "1"; has "FM2 mutant: the refusal names the tag message" "does not carry" "$OUT"; hasnt "FM2 mutant (fallback tag message without PENDING): the F3 case DETECTS it" "$PENDING" "$(tagmsg_of "$M" helixconstitution-v74.0)"; }
M="$W/fm3"; b_green "$M"; mutant1 FM3-F5 "$M" 's/^    || die 2 "--qa-after-tag cannot be combined with --publish-only/    || : "--qa-after-tag cannot be combined with --publish-only/' && { o="$(cd "$M" && bash scripts/release/release_all.sh --production --qa-after-tag --publish-only --yes 2>&1)"; hasnt "FM3 mutant (publish-only refusal removed): the refusal text is gone, so the F5 case DETECTS it" "cannot be combined with --publish-only" "$o"; }
M="$W/fm4"; b_green "$M"; rel "$M"
sed -i '/^## Unreleased/a\- a second change' "$M/CHANGELOG.md"; commit_all "$M" "a second change"
mutant1 FM4-F6 "$M" 's/^        if qa_record_check "$conf" "$tsha"; then continue; fi/        continue/' && { put_retest "$M"; commit_all "$M" "retest"; rel "$M"; check "FM4 mutant (earlier-tag confirmation not checked): the chained release gets through, so the F6 case DETECTS it" "$RC" "0"; }
M="$W/fm7"; mkfix "$M"; (cd "$M" && git tag -a a/b -m t)
mutant1 FM7-F7 "$M" 's#""|\*/\*|\*\[\[:space:\]\]\*|\.\*) die 2 "--confirm-manual-qa: tag#"@@never@@") die 2 "--confirm-manual-qa: tag#' && { o="$(confirm_nopty "$M" a/b)"; hasnt "FM7 mutant (tag-name check removed): the file-name refusal is gone, so the F7 case DETECTS it" "cannot be used in a file name" "$o"; }
if command -v script >/dev/null 2>&1; then
    M="$W/fm5"; mkfix "$M"; (cd "$M" && git tag -a qa-t1 -m t)
    mutant1 FM5-F7 "$M" 's/independence: unverified — no independence/independence: verified — no independence/' && {
        printf 'y\n' | (cd "$M" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t1 --reviewer r --what w" /dev/null) >/dev/null 2>&1
        has "FM5 mutant: the record exists" "commit:" "$(cat "$M/docs/qa/release-evidence/manual-qa-qa-t1.confirmed" 2>/dev/null)"; hasnt "FM5 mutant (independence claimed verified): the honest field is gone, so the F7 case DETECTS it" "independence: unverified" "$(cat "$M/docs/qa/release-evidence/manual-qa-qa-t1.confirmed" 2>/dev/null)"; }
fi

# ============================== round 3 (independent review r2: N1..N5, m1..m10) ===================================
# ONE CLASS (review r2, §11.4.276(C)): an evidence file that was never actually read or validated still counts as a
# pass (F2, N1, N2). The inventory of every evidence read is in the design note (section 6); each row of it has a
# case here and a one-line mutant below. These cases were written BEFORE the engine change (test-first).
ER="docs/qa/release-evidence"
reset_to_clean() { (cd "$1" && git reset -q --hard && git clean -fdq) >/dev/null 2>&1; }
b_chain() { # dir: a first --qa-after-tag release is cut; a second change and a fresh retest are in place, so only the
            # confirmation of the first tag decides whether the next release is allowed
    mkfix "$1"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; rel "$1"
    sed -i '/^## Unreleased/a\- a second change' "$1/CHANGELOG.md"; commit_all "$1" "a second change"; put_retest "$1"; commit_all "$1" "retest at head"
}
T23=helixconstitution-v74.0
relt() { OUT="$(cd "$1" && bash scripts/release/release_all.sh --production --qa-after-tag --yes --no-publish --tag "$2" 2>&1)"; RC=$?; }  # explicit --tag
good_rec() { printf 'commit: %s\ntag: %s\ndate: 2026-12-20T00:00:00Z\nreviewer: ops@example\nwhat: flows QA-01..28\nfindings: not stated\n' "$2" "$1"; }
eng_rec()  { good_rec "$1" "$2"; printf 'recorded-by: x\nindependence: unverified\nengine-written: yes — operator approval PENDING\n'; }
put_approval() { printf 'approved-by: %s\ndecision: %s\n' "$2" "$3" >"$1/$ER/engine-written-qa-approval.txt"; }

# --- 23. N1: an unreadable register (or one whose read produced no row count) is not "0 open blockers" ----------------
b_unreadable() { mkfix "$1"; put_retest "$1"; put_register "$1" 'HB-7\topen\treal blocker'; (cd "$1" && git config core.fileMode false); commit_all "$1" "register with an open row"; (cd "$1" && git update-index --assume-unchanged "$ER/huge_blockers.tsv"); chmod 000 "$1/$ER/huge_blockers.tsv"; }   # assume-unchanged: git must not try to read the file in phase 2, so the REGISTER READ is what is under test
F23u="$W/f23u"; b_unreadable "$F23u"; b="$(tags_of "$F23u")"; rel "$F23u"
check "N1: an unreadable register holding an OPEN row is refused (exit 1)" "$RC" "1"
has "N1: the refusal says the register is unreadable" "huge blocker register UNREADABLE" "$OUT"
check "N1: unreadable register: no tag" "$(tags_of "$F23u")" "$b"
F23m="$W/f23m"; mkfix "$F23m"; put_retest "$F23m"; put_register "$F23m" '#77\topen\tthe build corrupts the record store'; commit_all "$F23m" "open row with a #id"
b="$(tags_of "$F23m")"; rel "$F23m"
check "m1: an OPEN row whose id starts with # is refused, not read as a comment (exit 1)" "$RC" "1"
has "m1: the refusal says the row is ambiguous/malformed" "huge blocker register MALFORMED" "$OUT"
check "m1: no tag" "$(tags_of "$F23m")" "$b"

# --- 24. N2: the per-tag confirmation read by the chain check is VALIDATED, not just present -------------------------
F24="$W/f24"; b_chain "$F24"; SHA24="$(cd "$F24" && git rev-parse "$T23^{commit}")"; CF24="$F24/$ER/manual-qa-$T23.confirmed"
chain_try() { # label expected-rc expected-text  (the caller placed the per-tag file); resets the fixture afterwards
    local b; b="$(tags_of "$F24")"; rel "$F24"
    check "$1: exit status" "$RC" "$2"
    [ -z "$3" ] || has "$1: the refusal says why" "$3" "$OUT"
    [ "$2" != 1 ] || check "$1: no tag was created" "$(tags_of "$F24")" "$b"
    reset_to_clean "$F24"
}
: >"$CF24"; chain_try "N2 zero-byte confirmation file" 1 "is EMPTY"
cp "$REPO/$ER/manual-qa-latest.confirmed.TEMPLATE" "$CF24"; chain_try "N2 a copy of the TEMPLATE" 1 "no commit: line"
good_rec "$T23" "$(cd "$F24" && git rev-parse "$T23~1")" >"$CF24"; chain_try "N2 a record naming another commit" 1 "not the tagged commit"
good_rec "$T23" "$SHA24" | sed 's/^reviewer: .*/reviewer: TBD/' >"$CF24"; chain_try "N2 a placeholder reviewer" 1 "reviewer"
good_rec "$T23" "$SHA24" | sed 's/^what: .*/what: unconfirmed/' >"$CF24"; chain_try "N2 a placeholder what (any case)" 1 "what"
printf 'reviewer: r\n' >"$CF24"; chain_try "N2 a record with no commit line" 1 "no commit: line"
# N3: the engine-written record is NOT accepted until an operator approval exists (conservative default)
eng_rec "$T23" "$SHA24" >"$CF24"; chain_try "N3 engine-written record, no approval" 1 "engine-written"
eng_rec "$T23" "$SHA24" >"$CF24"; : >"$F24/$ER/engine-written-qa-approval.txt"; chain_try "N3 engine-written record, EMPTY approval file" 1 "engine-written"
eng_rec "$T23" "$SHA24" >"$CF24"; put_approval "$F24" TBD "x"; chain_try "N3 engine-written record, placeholder approver" 1 "engine-written"
eng_rec "$T23" "$SHA24" >"$CF24"; put_approval "$F24" "ops@example" ""; chain_try "N3 engine-written record, approval without a decision reference" 1 "engine-written"
F24b="$W/f24b"; b_chain "$F24b"; SHA24b="$(cd "$F24b" && git rev-parse "$T23^{commit}")"
eng_rec "$T23" "$SHA24b" >"$F24b/$ER/manual-qa-$T23.confirmed"; put_approval "$F24b" "ops@example" "operator decision 2026-12-21, recorded"
rel "$F24b"; check "N3: once an operator approval exists, the engine-written record is accepted (the next release completes)" "$RC" "0"
# m2: the owed-confirmation item files in the tree also bound the chain, and a tag missing from this checkout is not "no tag"
F24c="$W/f24c"; b_chain "$F24c"; (cd "$F24c" && git tag -d "$T23" >/dev/null); b="$(tags_of "$F24c")"; relt "$F24c" helixconstitution-v74.1
check "m2: an owed item file whose tag is not in this checkout refuses (exit 1)" "$RC" "1"
has "m2: the refusal says the tag is not in this checkout" "is not in this checkout" "$OUT"
check "m2: no tag" "$(tags_of "$F24c")" "$b"
# m4: a lightweight, non-release tag whose commit subject merely contains the literal is not an unconfirmed production tag
F24d="$W/f24d"; mkfix "$F24d"; (cd "$F24d" && git commit -q --allow-empty -m "docs: note on $PENDING" && git tag lightweight-noise-v1)
put_retest "$F24d"; put_register "$F24d"; commit_all "$F24d" "evidence"; rel "$F24d"
check "m4: a lightweight tag with the literal in its commit subject is not read as an unconfirmed production tag" "$RC" "0"

# --- 25. N3: the PLAIN FULL gate validates the manual-QA record the same way ------------------------------------------
F25="$W/f25"; mkfix "$F25"; put_retest "$F25"; put_register "$F25"; commit_all "$F25" "evidence"; H25="$(head_of "$F25")"
plain_try() { # label expected-rc expected-text
    local b; b="$(tags_of "$F25")"
    OUT="$(cd "$F25" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; RC=$?
    check "$1: exit status" "$RC" "$2"
    [ -z "$3" ] || has "$1: the refusal says why" "$3" "$OUT"
    [ "$2" != 1 ] || check "$1: no tag was created" "$(tags_of "$F25")" "$b"
    reset_to_clean "$F25"
}
QL25="$F25/$ER/manual-qa-latest.confirmed"
: >"$QL25"; plain_try "N2 plain gate, zero-byte QA record" 1 "is EMPTY"
cp "$REPO/$ER/manual-qa-latest.confirmed.TEMPLATE" "$QL25"; plain_try "N2 plain gate, a copy of the TEMPLATE" 1 "no commit: line"
printf 'reviewer: <id>\ncommit: %s\ndate: x\nwhat: <build + flows tested>\n' "$H25" >"$QL25"; plain_try "N2 plain gate, the unedited guidance text (placeholders)" 1 "reviewer"
eng_rec x "$H25" >"$QL25"; plain_try "N3 plain gate, engine-written record, no approval" 1 "engine-written"
good_rec x "$H25" >"$QL25"; plain_try "N2 control: a hand-written, valid QA record is accepted by the plain gate" 0 ""
F25b="$W/f25b"; mkfix "$F25b"; put_retest "$F25b"; put_register "$F25b"; commit_all "$F25b" "evidence"
eng_rec x "$(head_of "$F25b")" >"$F25b/$ER/manual-qa-latest.confirmed"; put_approval "$F25b" "ops@example" "operator decision 2026-12-21, recorded"; commit_all "$F25b" "record + approval"
OUT="$(cd "$F25b" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; RC=$?
check "N3: with an operator approval the plain gate accepts the engine-written record" "$RC" "0"
# the docs say what the code does
for f in "$REPO/$ER/README.md" "$REPO/$ER/manual-qa-latest.confirmed.TEMPLATE" "$REPO/docs/superpowers/plans/2026-12-20-release-tag-before-qa.md"; do
    has "N3: $(basename "$f") names the approval file the code reads" "engine-written-qa-approval.txt" "$(cat "$f")"
done

# --- 26. N4: --production --publish-only after a --qa-after-tag cut keeps every PENDING label -----------------------
F26="$W/f26"; mkfix "$F26"; put_retest "$F26"; put_register "$F26"; commit_all "$F26" "evidence"; rel "$F26"
check "N4: the --qa-after-tag cut completes" "$RC" "0"
OUT="$(cd "$F26" && bash scripts/release/release_all.sh --production --publish-only --tag $T23 --yes --no-publish 2>&1)"; RC=$?
check "N4: publish-only on the PENDING tag completes" "$RC" "0"
r26="$(cat "$F26/docs/qa/releases/$T23.md" 2>/dev/null)"
has "N4: the republished report still says PENDING" "$PENDING" "$r26"
has "N4: ... still carries the readiness line" "readiness (§11.4.236)" "$r26"
has "N4: ... still carries the parity line" "upstream parity (§11.4.299)" "$r26"
has "N4: ... still names the owed confirmation item" "CON-PENDING-MANUAL-QA-$T23" "$r26"
# once the tag is confirmed by a valid record the republished report no longer says PENDING
good_rec "$T23" "$(cd "$F26" && git rev-parse "$T23^{commit}")" >"$F26/$ER/manual-qa-$T23.confirmed"; commit_all "$F26" "confirmation"
OUT="$(cd "$F26" && bash scripts/release/release_all.sh --production --publish-only --tag $T23 --yes --no-publish 2>&1)"; RC=$?
hasnt "N4 control: a CONFIRMED tag's republished report does not say PENDING" "$PENDING" "$(cat "$F26/docs/qa/releases/$T23.md" 2>/dev/null)"
has "N4 control: ... but keeps the readiness line" "readiness (§11.4.236)" "$(cat "$F26/docs/qa/releases/$T23.md" 2>/dev/null)"
# the release notes of a publish-only run on a PENDING tag (the notes function is run from the engine under test)
notes_pub() { # engine-file -> notes for a publish-only run whose tag is still pending
    local eng="$1" d="$W/notes.$RANDOM"; mkfix "$d"
    sed -n '/^make_notes()/,/^}/p' "$eng" >"$d/mk.sh"
    ( cd "$d" && PROJECT_ROOT="$d" TAG=helixconstitution-v74.0 CLASS=release CHANGELOG_REL=CHANGELOG.md RUN_TMP="$d" SCRIPT_DIR="$d/scripts/release" \
        QA_AFTER_TAG=0 QA_PENDING_NOW=1 QA_PENDING_TEXT="$PENDING" NOTES="" bash -c 'say(){ :; }; die(){ echo "die: $2" >&2; exit 1; }; source ./mk.sh; make_notes; cat "$NOTES"' 2>&1 )
}
has "N4: the notes of a publish-only run on a PENDING tag say PENDING" "$PENDING" "$(notes_pub "$SRC")"

# --- 27. the remaining class members: parity output, tag message read-back, changelog label, tag name -------------------
b_parity0() { mkfix "$1"; printf '#!/usr/bin/env bash\nexit 0\n' >"$1/scripts/sync/verify_upstream_parity.sh"; chmod +x "$1/scripts/sync/verify_upstream_parity.sh"; put_register "$1"; commit_all "$1" "parity stand-in: exit 0, no output"; put_retest "$1"; commit_all "$1" "retest"; }
F27a="$W/f27a"; b_parity0 "$F27a"; b="$(tags_of "$F27a")"; rel "$F27a"
check "class: a parity verifier that exits 0 and printed nothing is refused (exit 1)" "$RC" "1"
has "class: the refusal says no RESULT line was read" "no RESULT line" "$OUT"
check "class: no tag" "$(tags_of "$F27a")" "$b"
b_lwtagger() { mkfix "$1"; printf '#!/usr/bin/env bash\nt=; while [ $# -gt 0 ]; do case "$1" in --tag) t="$2"; shift ;; esac; shift; done\ngit tag "$t"\nexit 0\n' >"$1/scripts/release/tag_and_release.sh"; chmod +x "$1/scripts/release/tag_and_release.sh"; commit_all "$1" "a tagger that ignores --message"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; }
F27b="$W/f27b"; b_lwtagger "$F27b"; rel "$F27b"
check "class: a tagger that dropped the PENDING message is refused (exit 1)" "$RC" "1"
has "class: the refusal names the tag message" "does not carry" "$OUT"
b_nolabel() { # the editor runs but writes the heading WITHOUT the PENDING label, so the tagger's own heading check passes and only the engine's label read can refuse
    mkfix "$1"; (cd "$1/scripts/release" && git mv changelog_edit.py changelog_edit_real.py \
        && printf 'import subprocess, sys, os\na = sys.argv[1:]\nif a and a[0] == "promote":\n    a[3] = "release"\nsys.exit(subprocess.call(["python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "changelog_edit_real.py")] + a))\n' >changelog_edit.py && git add changelog_edit.py)
    commit_all "$1" "editor that drops the label"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; }
b_nochangelog_edit() { mkfix "$1"; (cd "$1" && git rm -q -f scripts/release/changelog_edit.py); commit_all "$1" "no changelog editor"; put_retest "$1"; put_register "$1"; commit_all "$1" "evidence"; }
F27c="$W/f27c"; b_nochangelog_edit "$F27c"; b="$(tags_of "$F27c")"; rel "$F27c"
check "class: a changelog that did not receive the PENDING label is refused (exit 1)" "$RC" "1"
has "class: the refusal names the changelog label" "changelog entry" "$OUT"
check "class: no tag" "$(tags_of "$F27c")" "$b"
F27d="$W/f27d"; mkfix "$F27d"; b="$(tags_of "$F27d")"
o="$(cd "$F27d" && bash scripts/release/release_all.sh --production --qa-after-tag --yes --no-publish --tag rel/helixconstitution-v74.0 2>&1)"; rc=$?
check "m3: --qa-after-tag with a tag name that cannot be confirmed later is a usage error (exit 2)" "$rc" "2"
has "m3: the refusal says the name cannot be used in a file name" "cannot be used in a file name" "$o"
check "m3: nothing was written" "$(tags_of "$F27d")" "$b"
check "m3: ... and the tree is clean" "$(cd "$F27d" && git status --porcelain | wc -l | tr -d ' ')" "0"

# --- 28. N5 (+ m7, m8): the survivors of review r2, as behaviour cases ---------------------------------------------------
b_rc1() { mkfix "$1"; put_register "$1"; mkdir -p "$1/$ER"; printf '{"commit":"%s","rc":1,"at":"x","suite":"s"}\n' "$(head_of "$1")" >"$1/$ER/retest-latest.json"; commit_all "$1" "a FAILED retest record"; }
b_nonanc() { mkfix "$1"; (cd "$1" && git checkout -q -b side && printf 'x\n' >side.txt && git add side.txt && git commit -qm side) ; local s; s="$(head_of "$1")"; (cd "$1" && git checkout -q main); put_register "$1"; mkdir -p "$1/$ER"; printf '{"commit":"%s","rc":0,"at":"x","suite":"s"}\n' "$s" >"$1/$ER/retest-latest.json"; commit_all "$1" "a retest naming a commit that is not an ancestor"; }
b_nonexec() { mkfix "$1"; (cd "$1" && chmod -x scripts/badges/compute_badges.sh); put_register "$1"; commit_all "$1" "badge gate not executable"; put_retest "$1"; commit_all "$1" "retest"; }
b_twofield() { mkfix "$1"; put_retest "$1"; put_register "$1" 'HB-3\tclosed'; commit_all "$1" "a two-field row"; }
F28a="$W/f28a"; b_rc1 "$F28a"; b="$(tags_of "$F28a")"; rel "$F28a"
check "R2M01: a retest record with rc 1 is refused (exit 1)" "$RC" "1"
has "R2M01: the refusal names the retest evidence" "11.4.40 retest evidence" "$OUT"
check "R2M01: no tag" "$(tags_of "$F28a")" "$b"
F28b="$W/f28b"; b_nonanc "$F28b"; b="$(tags_of "$F28b")"; rel "$F28b"
check "R2M14: a retest naming a commit that is not an ancestor of HEAD is refused (exit 1)" "$RC" "1"
has "R2M14: the refusal says not an ancestor" "not an ancestor of HEAD" "$OUT"
check "R2M14: no tag" "$(tags_of "$F28b")" "$b"
F28c="$W/f28c"; b_nonexec "$F28c"; b="$(tags_of "$F28c")"; rel "$F28c"
check "R2M02: a present but NON-EXECUTABLE badge check is refused (exit 1)" "$RC" "1"
has "R2M02: the refusal names the readiness check" "readiness check ABSENT: scripts/badges/compute_badges.sh" "$OUT"
check "R2M02: no tag" "$(tags_of "$F28c")" "$b"
F28d="$W/f28d"; b_twofield "$F28d"; b="$(tags_of "$F28d")"; rel "$F28d"
check "R2M03: a two-field register row is refused (exit 1)" "$RC" "1"
has "R2M03: the refusal says malformed" "huge blocker register MALFORMED" "$OUT"
check "R2M03: no tag" "$(tags_of "$F28d")" "$b"
# R2M08 / m7: the readiness line names the commit the checks ran from (the tree before the release commit), not the retest commit
RDYC="$(printf '%s\n' "$OUT14c" | sed -n 's/.*prepared from `\([0-9a-f]*\)`.*/\1/p' | head -1)"
check "R2M08/m7: the readiness line names the commit the checks ran from (the parent of the release commit)" "$RDYC" "$(sha12 "$F14c" 'helixconstitution-v74.0^')"
RETC14="$(sed -n 's/.*"commit":"\([0-9a-f]*\)".*/\1/p' "$F14c/$ER/retest-latest.json" | head -1)"
[ "$RDYC" != "${RETC14:0:12}" ] && ok "R2M08: ... which differs from the retest commit (the two are not conflated)" || bad "R2M08: the readiness commit equals the retest commit"
hasnt "m7: the wording no longer claims the checks ran 'at' the pre-release commit" "the checks ran at \`" "$(cat "$F14c/docs/qa/releases/$T23.md" 2>/dev/null)"
if command -v script >/dev/null 2>&1; then
    F28e="$W/f28e"; mkfix "$F28e"; (cd "$F28e" && git tag -a qa-t9 -m t)
    # R2M06: stdin is NOT a terminal; the controlling terminal answers n -> nothing may be written (the /dev/tty branch really reads it)
    printf 'n\n' | (cd "$F28e" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer r --what w </dev/null" /dev/null) >/dev/null 2>&1; rc=$?
    check "R2M06: a no read from the controlling terminal (stdin redirected) aborts (exit 1)" "$rc" "1"
    [ ! -e "$F28e/$ER/manual-qa-qa-t9.confirmed" ] && ok "R2M06: ... and nothing was written" || bad "R2M06: a record was written although the terminal said no"
    # R2M12: an EMPTY answer on that branch is exit 2 and writes nothing
    printf '\n' | (cd "$F28e" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer r --what w </dev/null" /dev/null) >/dev/null 2>&1; rc=$?
    check "R2M12: an empty answer on the terminal branch exits 2" "$rc" "2"
    [ ! -e "$F28e/$ER/manual-qa-qa-t9.confirmed" ] && ok "R2M12: ... and nothing was written" || bad "R2M12: an empty answer wrote a record"
else
    skip "R2M06/R2M12 need script(1), which is not installed on this host"
fi
F28f="$W/f28f"; mkfix "$F28f"; (cd "$F28f" && git tag -a qa-t9 -m t)
o="$(cd "$F28f" && setsid bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer $'a\nb' --what w </dev/null 2>&1)"; rc=$?
check "R2M07: a multi-line --reviewer is refused (exit 2)" "$rc" "2"
has "R2M07: the refusal says single line" "must be a single line" "$o"
for v in unconfirmed TBD todo '-' 'n/a' '<id>'; do
    o="$(cd "$F28f" && setsid bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer "$v" --what w </dev/null 2>&1)"; rc=$?
    check "m8: --reviewer '$v' (a placeholder) is refused (exit 2)" "$rc" "2"
done
o="$(cd "$F28f" && setsid bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer r --what 'tbd' </dev/null 2>&1)"; rc=$?
check "m8: --what 'tbd' (a placeholder) is refused (exit 2)" "$rc" "2"
if command -v script >/dev/null 2>&1; then
    printf 'y\n' | (cd "$F28f" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer ops@example --what 'flows'" /dev/null) >/dev/null 2>&1
    rec="$(cat "$F28f/$ER/manual-qa-qa-t9.confirmed" 2>/dev/null)"
    hasnt "m5: the independence field no longer cites a tier clause it does not satisfy" "11.4.240(F)" "$rec"
    has "m5: ... and says no tier is established" "no independence tier" "$rec"
    has "N3: the record says it is NOT accepted until an operator approval exists" "NOT accepted" "$rec"
fi

# --- 29. paired one-line mutants for every round-3 fix and for the review-r2 survivors (all must die) ---------------------
M="$W/r3m01"; b_rc1 "$M"; mutant1 R2M01 "$M" '/grep.*"rc":0/ s/"rc":0\[,}\]/"rc":/' && { rel "$M"; check "R2M01 mutant (a failed retest counts): the rc 1 record gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/r3m14"; b_nonanc "$M"; mutant1 R2M14 "$M" '/^evidence_half_retest()/,/^}/ s/ || ! git -C "$PROJECT_ROOT" merge-base --is-ancestor "$c" HEAD 2>\/dev\/null; then/ || false; then/' && { rel "$M"; check "R2M14 mutant (ancestor check removed): the non-ancestor retest gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/r3m02"; b_nonexec "$M"; mutant1 R2M02 "$M" "$SEAMFN s/\[ -x \"\\\$PROJECT_ROOT\\/\\\$rs\" \]/[ -f \"\$PROJECT_ROOT\\/\$rs\" ]/" && { rel "$M"; check "R2M02 mutant (-x becomes -f): the non-executable check gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/r3m03"; b_twofield "$M"; mutant1 R2M03 "$M" 's/NF<3 || \$1==""/NF<2 || $1==""/' && { rel "$M"; check "R2M03 mutant (NF<2): the two-field row gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/r3m08"; b_green "$M"; mutant1 R2M08 "$M" 's/^    RDY_AT="$(head_commit)"/    RDY_AT="$RETEST_COMMIT_OK"/' && { rel "$M"; RDYM="$(grep -o 'prepared from `[0-9a-f]*`' "$M/docs/qa/releases/helixconstitution-v74.0.md" | head -1 | tr -dc '0-9a-f' | cut -c1-12)"; [ "$RDYM" != "$(sha12 "$M" 'helixconstitution-v74.0^')" ] && ok "R2M08 mutant (RDY_AT = the retest commit): the report no longer names the parent of the release commit, so the case DETECTS it" || bad "R2M08 mutant survived"; }
if command -v script >/dev/null 2>&1; then
    M="$W/r3m06"; mkfix "$M"; (cd "$M" && git tag -a qa-t9 -m t)
    mutant1 R2M06 "$M" "s/^        if ! read -r -p '  Record it? \[y\/N\] ' qreply <&3; then qreply=\"\"; fi/        qreply=y/" && {
        printf 'n\n' | (cd "$M" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer r --what w </dev/null" /dev/null) >/dev/null 2>&1
        [ -e "$M/$ER/manual-qa-qa-t9.confirmed" ] && ok "R2M06 mutant (the terminal is not read): a record is written although the terminal said no, so the case DETECTS it" || bad "R2M06 mutant survived"; }
    M="$W/r3m12"; mkfix "$M"; (cd "$M" && git tag -a qa-t9 -m t)
    mutant1 R2M12 "$M" 's/^        "") die 2 "no answer on the confirmation prompt — nothing was written" ;;/        "") : ;;/' && {
        printf '\n' | (cd "$M" && script -qec "bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer r --what w </dev/null" /dev/null) >/dev/null 2>&1
        [ -e "$M/$ER/manual-qa-qa-t9.confirmed" ] && ok "R2M12 mutant (an empty answer records): a record is written, so the case DETECTS it" || bad "R2M12 mutant survived"; }
fi
M="$W/r3m07"; mkfix "$M"; (cd "$M" && git tag -a qa-t9 -m t)
mutant1 R2M07 "$M" 's/^    qsingle reviewer "$QA_REVIEWER"; qsingle what "$QA_WHAT"; qsingle findings "$QA_FINDINGS"/    :/' && { o="$(cd "$M" && setsid bash scripts/release/release_all.sh --confirm-manual-qa qa-t9 --reviewer $'a\nb' --what w </dev/null 2>&1)"; hasnt "R2M07 mutant (single-line guard dropped): the single-line refusal is gone, so the case DETECTS it" "must be a single line" "$o"; }
# the class: every member of the inventory has a mutant that restores the pass-without-reading
M="$W/n1"; b_unreadable "$M"; mutant1 N1 "$M" 's/^    \[ "$rows_seen" -eq 1 \] || {/    true || {/' && { rel "$M"; check "N1 mutant (the row-count positive control dropped): the unreadable register gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n2"; b_chain "$M"; : >"$M/$ER/manual-qa-$T23.confirmed"; mutant1 N2 "$M" 's/^        if qa_record_check "$conf" "$tsha"; then continue; fi/        if [ -e "$conf" ]; then continue; fi/' && { rel "$M"; check "N2 mutant (presence only): the zero-byte confirmation gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n2b"; b_chain "$M"; good_rec "$T23" "$(cd "$M" && git rev-parse "$T23~1")" >"$M/$ER/manual-qa-$T23.confirmed"; mutant1 N2b "$M" 's/^    case "$want" in "$c"\*) ;; \*) say "\(.*\)"; return 1 ;; esac/    :/' && { rel "$M"; check "N2b mutant (commit equality dropped): the record for another commit gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n2c"; b_chain "$M"; good_rec "$T23" "$(cd "$M" && git rev-parse "$T23^{commit}")" | sed 's/^reviewer: .*/reviewer: TBD/' >"$M/$ER/manual-qa-$T23.confirmed"; mutant1 N2c "$M" 's/^    if placeholder_value "$r"; then say \(.*\); return 1; fi/    :/' && { rel "$M"; check "N2c mutant (reviewer placeholder check dropped): the TBD reviewer gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n3"; b_chain "$M"; eng_rec "$T23" "$(cd "$M" && git rev-parse "$T23^{commit}")" >"$M/$ER/manual-qa-$T23.confirmed"; mutant1 N3 "$M" "s/^    if grep -q '^engine-written:' \"\\\$f\" \\&\\& ! engine_qa_approved; then/    if false; then/" && { rel "$M"; check "N3 mutant (engine-written refusal dropped): the unapproved engine-written record gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n3b"; b_chain "$M"; eng_rec "$T23" "$(cd "$M" && git rev-parse "$T23^{commit}")" >"$M/$ER/manual-qa-$T23.confirmed"; mutant1 N3b "$M" 's/^engine_qa_approved() {/engine_qa_approved() { return 0;/' && { rel "$M"; check "N3b mutant (the approval check always says yes): the unapproved record gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n3c"; mkfix "$M"; put_retest "$M"; put_register "$M"; commit_all "$M" "evidence"; eng_rec x "$(head_of "$M")" >"$M/$ER/manual-qa-latest.confirmed"; commit_all "$M" "engine-written latest"
mutant1 N3c "$M" 's/^    qa_record_check "$QA_EVIDENCE" "" || return 1/    :/' && { eng_rec x "$(head_of "$M")" >"$M/$ER/manual-qa-latest.confirmed"; commit_all "$M" "engine-written latest at the mutant head"; OUT="$(cd "$M" && bash scripts/release/release_all.sh --production --yes --no-publish 2>&1)"; RC=$?; check "N3c mutant (the plain gate does not validate the record): the engine-written record gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/n4a"; mkfix "$M"; put_retest "$M"; put_register "$M"; commit_all "$M" "evidence"; rel "$M"
mutant1 N4a "$M" 's/^            \[ "$QA_PENDING_NOW" -eq 0 \] || printf -- .- %s\\n. "$QA_PENDING_TEXT"/            :/' && { (cd "$M" && bash scripts/release/release_all.sh --production --publish-only --tag $T23 --yes --no-publish >/dev/null 2>&1); hasnt "N4a mutant (publish-only drops the PENDING line): the report no longer says PENDING, so the case DETECTS it" "$PENDING" "$(cat "$M/docs/qa/releases/$T23.md" 2>/dev/null)"; }
M="$W/n4b"; mkfix "$M"; put_retest "$M"; put_register "$M"; commit_all "$M" "evidence"; rel "$M"
mutant1 N4b "$M" 's/^    _prev_qa_lines="$(grep -E .*$/    _prev_qa_lines=""/' && { (cd "$M" && bash scripts/release/release_all.sh --production --publish-only --tag $T23 --yes --no-publish >/dev/null 2>&1); hasnt "N4b mutant (the cut's readiness lines are not kept): the report loses them, so the case DETECTS it" "readiness (§11.4.236)" "$(cat "$M/docs/qa/releases/$T23.md" 2>/dev/null)"; }
M="$W/n4c"; cp "$SRC" "$W/n4c.sh"; sed -i 's/^    \[ "$QA_PENDING_NOW" -eq 0 \] || _qa_note=/    true || _qa_note=/' "$W/n4c.sh"
if [ "$(diff "$SRC" "$W/n4c.sh" | grep -c '^>')" = 1 ]; then hasnt "N4c mutant (notes ignore the pending state of an existing tag): the notes no longer say PENDING, so the case DETECTS it" "$PENDING" "$(notes_pub "$W/n4c.sh")"; else bad "N4c mutant is not a one-line change (the pattern no longer matches the engine)"; fi
M="$W/mm1"; mkfix "$M"; put_retest "$M"; put_register "$M" '#77\topen\tthe build corrupts the record store'; commit_all "$M" "open row with a #id"
mutant1 m1 "$M" 's/^        \/^\[\[:space:\]\]\*\$\/ || \/^#\/ { if (NF>=3 \&\& (\$2=="open" || \$2=="closed")) print .*$/        \/^[[:space:]]*$\/ || \/^#\/ { next }/' && { rel "$M"; check "m1 mutant (every # line is a comment): the #77 open row gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/m2"; b_chain "$M"; (cd "$M" && git tag -d "$T23" >/dev/null); mutant1 m2 "$M" 's/^    for f in "$RELEASE_EVIDENCE_DIR"\/manual-qa-owed-\*.md; do/    for f in; do/' && { relt "$M" helixconstitution-v74.1; check "m2 mutant (owed item files not scanned): the missing-tag chain gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/m3"; mkfix "$M"; mutant1 m3 "$M" 's/^    case "$TAG" in ""|\*\/\*|\*\[\[:space:\]\]\*|\.\*) die 2 "--qa-after-tag: tag/    case "$TAG" in "@@never@@") die 2 "--qa-after-tag: tag/' && { o="$(cd "$M" && bash scripts/release/release_all.sh --production --qa-after-tag --yes --no-publish --tag rel/helixconstitution-v74.0 2>&1)"; hasnt "m3 mutant (tag-name check dropped): the usage refusal is gone, so the case DETECTS it" "cannot be used in a file name" "$o"; }
M="$W/cp"; b_parity0 "$M"; mutant1 CP "$M" 's/^    grep -q .^RESULT:. "$RUN_TMP"\/parity.log || die 1 .*$/    :/' && { rel "$M"; check "class mutant (parity output not read): the silent verifier gets through, so the case DETECTS it" "$RC" "0"; }
M="$W/ct"; b_lwtagger "$M"; mutant1 CT "$M" 's/^        case "$_tagback" in \*"$QA_PENDING_TEXT"\*) ;; \*) die 1 .*$/        :/' && { rel "$M"; check "class mutant (tag message not read back): the tagger that dropped PENDING gets through, so the case DETECTS it" "$RC" "0"; }
F27d="$W/f27d"; b_nolabel "$F27d"; b="$(tags_of "$F27d")"; rel "$F27d"; check "class: a changelog entry without the PENDING label is refused (exit 1)" "$RC" "1"; has "class: the refusal names the changelog entry label" "changelog entry" "$OUT"; check "class: no tag" "$(tags_of "$F27d")" "$b"
M="$W/cc"; b_nolabel "$M"; mutant1 CC "$M" 's/^        grep -qF "$QA_PENDING_TEXT" "$PROJECT_ROOT\/$CHANGELOG_REL" || { say .*$/        :/' && { rel "$M"; check "class mutant (changelog label not read): the unlabelled changelog gets through, so the case DETECTS it" "$RC" "0"; }


# --- 23. PR 133 round 2 (B1): --qa-after-tag also gates the gaps changelog; a gaps retest whose changelog omits a gap is refused -
b_gaps() { # dir [with-gaps]
    local d="$1" g
    mkfix "$d"; put_register "$d"
    mkdir -p "$d/docs/qa/release-evidence"
    printf 'TOPOLOGY-SKIP  tests/a/test_m1.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY  evidence: e\nTOPOLOGY-SKIP  tests/a/test_m2.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY  evidence: e\n' >"$d/docs/qa/release-evidence/retest-topology-gaps.txt"
    if [ -n "${2:-}" ]; then
        sed -i 's/^- something landed$/- something landed\n\nTopology gaps:\n- tests\/a\/test_m1.sh\n- tests\/a\/test_m2.sh/' "$d/CHANGELOG.md"
    fi
    commit_all "$d" "gaps evidence"
    g="$(head_of "$d")"
    printf '{"commit":"%s","rc":13,"at":"2026-12-24T00:00:00Z","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":2}\n' "$g" >"$d/docs/qa/release-evidence/retest-latest.json"
    commit_all "$d" "gaps retest record"
    g="$(head_of "$d")"
    printf '{"commit":"%s","rc":13,"at":"2026-12-24T00:00:00Z","suite":"run_full_suite.sh --include-heavy","verdict":"PASS-FULL-WITH-TOPOLOGY-GAPS","topology_gaps":2}\n' "$g" >"$d/docs/qa/release-evidence/retest-latest.json"
}
B1a="$W/b1a"; b_gaps "$B1a"; b="$(tags_of "$B1a")"; rel "$B1a"
check "B1: --qa-after-tag with a gaps retest and a changelog omitting the gaps is refused (exit 1)" "$RC" "1"
has "B1: the refusal names the changelog" "does not enumerate" "$OUT"
check "B1: no tag was created" "$(tags_of "$B1a")" "$b"
B1b="$W/b1b"; b_gaps "$B1b" yes; rel "$B1b"
check "B1 control: the same release with the gaps listed in the changelog is accepted" "$RC" "0"

M="$W/b1m"; b_gaps "$M"
mutant1 B1m "$M" "$SEAMFN s/^        retest_gaps_changelog_ok || missing=1\$/        :/" && { rel "$M"; check "B1 mutant (gaps changelog not gated in --qa-after-tag): the omitted gaps get through, so the case DETECTS it" "$RC" "0"; }

printf '\nPASS=%d FAIL=%d SKIP=%d\n' "$PASS" "$FAIL" "$SKIPN"
[ "$FAIL" -eq 0 ]
