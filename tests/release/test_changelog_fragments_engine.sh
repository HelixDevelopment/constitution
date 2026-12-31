#!/usr/bin/env bash
# Purpose:  Engine-level test of the CHANGELOG-fragment hook of scripts/release/release_all.sh (speed wave S7): opt-in marker,
#           assemble before promote, consume after, exit-code handling (BLIND vs IO), retry after promotion, a changelog without
#           an Unreleased section, and the generated-path lists that let the consuming commit not void retest evidence.
#           Runs ONLY on throwaway fixture repositories with --no-publish and no tokens; never on a real repository.
# Usage:    bash tests/release/test_changelog_fragments_engine.sh
# Inputs:   scripts/release/release_all.sh, scripts/release/changelog_assemble.py, scripts/release/lib/evidence.sh
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures in a mktemp -d removed by a trap
# Dependencies: bash, git, python3, grep, sed
# Cross-references: docs/scripts/changelog_assemble.md, docs/scripts/release_all.md, tests/release/test_changelog_assemble.sh, §11.4.224, §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="${ENGINE_SRC:-$REPO/scripts/release/release_all.sh}"   # ENGINE_SRC: a mutant copy, used only by the paired mutations below
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/changelog-frag-engine.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
for _tv in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN M3W_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN; do unset "$_tv"; done; unset _tv
export HOME="$W/home"; mkdir -p "$HOME"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

# fixture: a minimal repo that LOOKS like this one to the script (remotes, tag, changelog, scripts)
mkfix() { # dir [tag]
    local d="$1" tag="${2:-helixconstitution-v73.5}"
    mkdir -p "$d/scripts/release" "$d/scripts/badges" "$d/scripts/testing" "$d/scripts/sync" "$d/docs/qa" "$d/config"
    # copy the WHOLE release directory: the engine now delegates CHANGELOG surgery to changelog_edit.py, and
    # a fixture with only the engine silently loses that step (which is exactly how this test caught it).
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$d/scripts/release/" 2>/dev/null || true
    cp "$SRC" "$d/scripts/release/release_all.sh"
    chmod +x "$d"/scripts/release/*.sh 2>/dev/null || true
    # stubs the script calls: they must exist, and they must be honest about being no-ops
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\necho "MANIFEST-OK"\nexit 0\n' >"$d/scripts/testing/sync_issues_docs.sh"
    cp "$REPO/scripts/testing/update_readme_doc_links.sh" "$d/scripts/testing/" 2>/dev/null || true
    cp "$REPO/scripts/doc_revision_bump.sh" "$d/scripts/" 2>/dev/null || true
    cp "$REPO/scripts/testing/doc_revision_bump.sh" "$d/scripts/testing/" 2>/dev/null || true
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    # The reviewed-digest seam (§11.4.305 gate paragraph; added to VALIDATE by e256d47c, 2026-12-08). A copied
    # fixture IS a canonical root to the engine, and the engine runs the seam UNCONDITIONALLY there and refuses the
    # tag when it is missing (finding R2-1). Before this stand-in existed every fixture that reached VALIDATE failed
    # for that reason alone (measured 2026-12-09: 14 of the 15 failures of this suite). The seam's OWN logic is
    # tested in scripts/gates/covenant_reviewed_digests_mutation_test.sh; here it is a unit-class stand-in
    # (§11.4.289(C)(1)) that RECORDS each call in a log OUTSIDE the fixture tree, so this suite still proves the
    # engine invokes the seam and obeys its exit code (cases D1-D4). FIXTURE_DIGEST_SEAM_RC sets its exit code.
    mkdir -p "$d/scripts/release/lib"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\nexit "${FIXTURE_DIGEST_SEAM_RC:-0}"\n' "$d.digest-seam.log" \
        >"$d/scripts/release/lib/require_independent_digests.sh"
    chmod +x "$d/scripts/release/lib/require_independent_digests.sh"
    cp "$REPO/scripts/gates/cm_gate_ledger_ratchet.sh" "$d/scripts/" 2>/dev/null || true
    chmod +x "$d"/scripts/*.sh "$d"/scripts/*/*.sh 2>/dev/null
    { printf '# Changelog\n\n'
      printf '## Unreleased — 2026-12-04 — development toward %s\n\n- something landed\n\n' "$tag"
      printf '## helixconstitution-v73.4 — 2026-11-18 — release\n\n- older\n'; } >"$d/CHANGELOG.md"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-x-green)\n\nbody\n' >"$d/README.md"
    # the release config is DATA: the fixture must carry one or the script has no targets
    local pfx; pfx="$(printf '%s' "$tag" | sed -E 's/(.*v)[0-9][0-9.]*$/\1/')"
    { printf 'TAG_PREFIX=%s\nCHANGELOG=CHANGELOG.md\n' "$pfx"
      for row in \
        'github|https://api.github.com|HelixDevelopment/constitution|GITHUB_TOKEN_PR_WRITE' \
        'github|https://api.github.com|vasic-digital/HelixConstitution|GITHUB_TOKEN_PR_WRITE' \
        'gitlab|https://gitlab.com|helixdevelopment1/helixconstitution|GITLAB_TOKEN' \
        'codeberg|https://codeberg.org|HelixDevelopment/constitution|CODEBERG_GITEA_TOKEN' \
        'm3w|https://git.m3w.org|Helix/constitution|M3W_GITEA_TOKEN' \
        'gitflic|https://api.gitflic.ru|helixdevelopment/helixconstitution|GITFLIC_TOKEN' \
        'gitverse|https://api.gitverse.ru|helixdevelopment/HelixConstitution|GITVERSE_TOKEN'; do
        printf 'TARGET=%s\n' "$row"
      done; } >"$d/config/release.conf"
    (
        cd "$d" || exit 1
        git init -q -b main .; git config user.email t@t; git config user.name t
        git add -A; git commit -qm init
        git remote add alpha "$d/.git"                          # one distinct URL
        git tag -a "$tag" -m "$tag" 2>/dev/null || true
    )
}

frag() { mkdir -p "$1"; printf 'Section: %s\nItem: %s\n\n%s\n' "$3" "$2" "$4" >"$1/$(printf '%s' "$2" | tr 'A-Z' 'a-z').md"; }
# fixture + commit helper: add files to a fixture and commit (the engine refuses a dirty tree only for tracked changes it cannot commit)
commit_fix() { ( cd "$1" && git add -A && git commit -qm "$2" ); }
release() { ( cd "$1" && bash scripts/release/release_all.sh --release --yes --no-publish 2>&1 ); }
rel_section() { awk '/^## helixconstitution-v73\.6 /{p=1;next} /^## /{p=0} p' "$1/CHANGELOG.md"; }

# E1 opt-in OFF: a changelog.d/ without the marker is never touched (a consumer's own towncrier-style directory)
E1="$W/e1"; mkfix "$E1"; frag "$E1/changelog.d" CON-9 Added "should not be assembled"; commit_fix "$E1" frag
o="$(release "$E1")"; rc=$?
check "E1 opt-in off: the release completes" "$rc" "0"
check "E1 opt-in off: the fragment text is NOT in the changelog" "$(grep -c 'should not be assembled' "$E1/CHANGELOG.md")" "0"
check "E1 opt-in off: the fragment file is left alone" "$([ -f "$E1/changelog.d/con-9.md" ] && echo kept || echo gone)" "kept"

# E2 opt-in ON with fragments: assembled into the release section, consumed, no markers left
E2="$W/e2"; mkfix "$E2"; mkdir -p "$E2/changelog.d"; : >"$E2/changelog.d/.assemble"
frag "$E2/changelog.d" CON-1 Added "assembled one"; frag "$E2/changelog.d" CON-2 Fixed "assembled two"; commit_fix "$E2" frag
o="$(release "$E2")"; rc=$?
check "E2 fragments: the release completes" "$rc" "0"
check "E2 fragments: both bullets are in the release section" "$(rel_section "$E2" | grep -c -E '^- assembled (one|two)$')" "2"
check "E2 fragments: the fragments are consumed" "$(ls "$E2/changelog.d" | grep -c -v README)" "0"
check "E2 fragments: no marker comment is left in the changelog" "$(grep -c 'changelog.d:' "$E2/CHANGELOG.md")" "0"
check "E2 fragments: the hand-written Unreleased text survived" "$(rel_section "$E2" | grep -c '^- something landed$')" "1"
check "E2 fragments: the marker file stays (opt-in persists)" "$([ -f "$E2/changelog.d/.assemble" ] && echo yes || echo no)" "yes"

# E3 tool exit codes: BLIND (3) is accepted as nothing to do; invalid (1), usage (2) and IO (4) refuse the release
for code in 3 1 2 4; do
    F="$W/e3_$code"; mkfix "$F"; mkdir -p "$F/changelog.d"; : >"$F/changelog.d/.assemble"
    printf '#!/usr/bin/env python3\nimport sys\nsys.exit(%s)\n' "$code" >"$F/scripts/release/changelog_assemble.py"
    commit_fix "$F" stub
    o="$(release "$F")"; rc=$?
    if [ "$code" = 3 ]; then check "E3 tool exit 3 (BLIND): the release is NOT refused" "$rc" "0"
    else check "E3 tool exit $code: the release is refused (non-zero)" "$([ "$rc" -ne 0 ] && echo refused || echo "completed")" "refused"; fi
done
# a real tool on an empty set, and a real invalid fragment (no stub): BLIND passes, invalid refuses
F="$W/e3_real_blind"; mkfix "$F"; mkdir -p "$F/changelog.d"; : >"$F/changelog.d/.assemble"; commit_fix "$F" m
o="$(release "$F")"; check "E3 real tool, no fragments (BLIND): the release completes" "$?" "0"
F="$W/e3_real_bad"; mkfix "$F"; mkdir -p "$F/changelog.d"; : >"$F/changelog.d/.assemble"; printf 'Section: Nope\nItem: X-1\n\nb\n' >"$F/changelog.d/x-1.md"; commit_fix "$F" m
o="$(release "$F")"; rc=$?; check "E3 real tool, an invalid fragment: the release is refused" "$([ "$rc" -ne 0 ] && echo refused || echo completed)" "refused"

# E4 retry after promotion: the bullet is already in the section (a previous run promoted it; consume never ran)
E4="$W/e4"; mkfix "$E4"; mkdir -p "$E4/changelog.d"; : >"$E4/changelog.d/.assemble"
sed -i 's/^- something landed$/- something landed\n\n<!-- changelog.d:begin (generated by scripts\/release\/changelog_assemble.py; do not edit) -->\n\n### Fixed\n\n- already promoted\n\n<!-- changelog.d:end -->/' "$E4/CHANGELOG.md"; frag "$E4/changelog.d" CON-5 Fixed "already promoted"; commit_fix "$E4" frag
o="$(release "$E4")"; rc=$?
check "E4 retry after promote: the release completes" "$rc" "0"
check "E4 retry after promote: the bullet appears exactly once" "$(grep -c '^- already promoted$' "$E4/CHANGELOG.md")" "1"
check "E4 retry after promote: the fragment is consumed" "$([ -f "$E4/changelog.d/con-5.md" ] && echo kept || echo gone)" "gone"

# E5 a changelog with NO Unreleased section does not refuse a base-compatible release
E5="$W/e5"; mkfix "$E5"; mkdir -p "$E5/changelog.d"; : >"$E5/changelog.d/.assemble"
python3 - "$E5/CHANGELOG.md" <<'PY'
import re,sys
p=sys.argv[1]; t=open(p).read()
t=re.sub(r"## Unreleased.*?(?=## helixconstitution-v73\.4)","## helixconstitution-v73.5 — 2026-12-04 — release\n\n- something landed\n\n",t,flags=re.S)
open(p,"w").write(t)
PY
frag "$E5/changelog.d" CON-6 Added "orphan fragment"; commit_fix "$E5" frag
o="$(release "$E5")"; rc=$?
check "E5 no Unreleased section: the release is not refused for the fragments" "$(case "$o" in *"CHANGELOG fragments failed"*) echo refused;; *) echo ok;; esac)" "ok"
check "E5 no Unreleased section: the fragment is kept (it was not provably released)" "$([ -f "$E5/changelog.d/con-6.md" ] && echo kept || echo gone)" "kept"

# E5b no Unreleased section, fragment already inside a promoted marker block: consumed (RM6)
E5B="$W/e5b"; mkfix "$E5B"; mkdir -p "$E5B/changelog.d"; : >"$E5B/changelog.d/.assemble"
python3 - "$E5B/CHANGELOG.md" <<'PY'
import re,sys
p=sys.argv[1]; t=open(p).read()
blk="<!-- changelog.d:begin (generated by scripts/release/changelog_assemble.py; do not edit) -->\n\n### Added\n\n- done fragment\n\n<!-- changelog.d:end -->\n\n"
t=re.sub(r"## Unreleased.*?(?=## helixconstitution-v73\.4)","## helixconstitution-v73.5 — 2026-12-04 — release\n\n"+blk,t,flags=re.S)
open(p,"w").write(t)
PY
frag "$E5B/changelog.d" CON-7 Added "done fragment"; commit_fix "$E5B" frag
o="$(release "$E5B")"
check "E5b no Unreleased section: a fragment already released is consumed" "$([ -f "$E5B/changelog.d/con-7.md" ] && echo kept || echo gone)" "gone"

# E6 generated-path lists: a changelog.d/<name>.md change does not void retest evidence, anything else still does
for spec in "$SRC:GENERATED_PATH_RE" "$REPO/scripts/release/lib/evidence.sh:EV_GENERATED_PATH_RE"; do
    f="${spec%%:*}"; var="${spec##*:}"
    re="$(grep -m1 "^$var=" "$f" | sed -E "s/^$var='(.*)'\$/\\1/")"
    [ -n "$re" ] || { bad "E6 $var not found in $f"; continue; }
    for p in changelog.d/con-1.md changelog.d/x-y.z.md CHANGELOG.md docs/a.md; do
        if printf '%s\n' "$p" | grep -qE "$re"; then ok "E6 $var treats $p as generated (does not void evidence)"; else bad "E6 $var does not allow $p"; fi
    done
    for p in changelog.d/.assemble changelog.d/run.sh changelog.d/sub/x.md changelog.d/x.md.sh scripts/a.sh xchangelog.d/x.md changelog.dd/x.md changelog.d/; do
        if printf '%s\n' "$p" | grep -qE "$re"; then bad "E6 $var wrongly allows $p"; else ok "E6 $var still voids evidence for $p"; fi
    done
done


# paired mutations of the engine (each run of this same suite against a mutant copy must FAIL at least one case)
if [ -z "${ENGINE_SRC:-}" ]; then
    emut() { # name sed-expr
        local m="$W/mut_release_all.sh"; cp "$REPO/scripts/release/release_all.sh" "$m"; sed -i "$2" "$m"
        if cmp -s "$REPO/scripts/release/release_all.sh" "$m"; then bad "engine mutation $1: sed changed nothing"; return; fi
        if ENGINE_SRC="$m" bash "$0" >/dev/null 2>&1; then bad "engine mutation $1 SURVIVED"; else ok "engine mutation $1 caught"; fi
    }
    emut "opt-in marker not required"        's|\[ -f "\$_frd/.assemble" \]|[ -d "$_frd" ]|'
    emut "BLIND treated as an error"         's|^\( *\)3) say "CHANGELOG fragments: none|\1X) say "CHANGELOG fragments: none|'
    emut "IO error accepted as none"         's|^\( *\)\*) die 2 "CHANGELOG fragments failed|\1*) say "ignored|'
    emut "regex allows any changelog.d path" 's|changelog\\.d/\[^/\]+\\.md\$|changelog\\.d/|'
    emut "no-Unreleased branch stops consuming (RM6)" 's|_frag_used=1; say "CHANGELOG fragments: not assembled|_frag_used=0; say "CHANGELOG fragments: not assembled|'
    emut "no Unreleased pre-check"           's|if ! grep -qE .\^## Unreleased(\[\[:space:\]\]\|\$). "\$PROJECT_ROOT/\$CHANGELOG_REL"; then|if false; then|'
fi
printf 'TOTAL pass=%s fail=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ]
