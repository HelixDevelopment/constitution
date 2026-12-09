#!/usr/bin/env bash
# Purpose:  Behavioural test for the `<release>-pre-<N>` pre-release id (operator decision 2026-12-09):
#           the release engine (scripts/release/release_all.sh) and its version tool
#           (scripts/release/version_grammar.py) must accept `helixconstitution-v74-pre-1` as a pre-release
#           id inside the candidate v74, order it BEFORE v74, derive v74 as the next id from it, keep reading
#           v74 as the newest once it exists, and refuse a skipped, reused, reset or backward pre number.
#
#           RED reproduced first on the real shape (2026-12-09): a repository whose newest tag is
#           helixconstitution-v74-pre-1 made release_all.sh exit 2 with "does not carry the prefix".
#
# Usage:    bash tests/release/test_release_pre_grammar.sh
#           Recommended hermetic run (no network, clean environment, HOME not set by this test):
#             bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR="$TMPDIR" \
#                 bash tests/release/test_release_pre_grammar.sh
# Inputs:   scripts/release/release_all.sh, scripts/release/version_grammar.py, the tags of this repository
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures in a mktemp -d, removed by a ${VAR:?}-guarded trap. HOME is never assigned here.
#           No case passes --yes with publishing enabled: the only real release uses --no-publish.
# Dependencies: bash, git, python3, mktemp
# Cross-references: §11.4.151, §11.4.230(F.1), §11.4.235(E.5), §11.4.273 (control needles), §11.4.287, §1.1
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# SRC_OVERRIDE points the suite at a mutated copy of scripts/release/ (the §1.1 mutant runner uses it)
SRC="${SRC_OVERRIDE:-$REPO/scripts/release/release_all.sh}"
VG="$(dirname "$SRC")/version_grammar.py"
[ -f "$SRC" ] || { printf 'FATAL: release_all.sh not found at %s\n' "$SRC"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-pre-test.XXXXXX")" || exit 1
case "$W" in "${TMPDIR:-/tmp}"/release-pre-test.*) ;; *) printf 'FATAL: unexpected scratch %s\n' "$W"; exit 1 ;; esac
trap 'rm -rf "${W:?}"' EXIT
for _tv in GITHUB_TOKEN_PR_WRITE GITHUB_TOKEN GH_TOKEN GITLAB_TOKEN CODEBERG_GITEA_TOKEN M3W_GITEA_TOKEN M3W_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN; do unset "$_tv"; done; unset _tv
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }
vg() { python3 "$VG" "$@"; }

# fixture: a repo the engine accepts, with an explicit TAG_PREFIX and the given tags (oldest first)
mkfix() { # dir tag...
    local d="$1"; shift
    mkdir -p "$d/scripts/release" "$d/scripts/badges" "$d/scripts/testing" "$d/scripts/sync" "$d/docs/qa" "$d/config"
    cp "$REPO"/scripts/release/*.sh "$REPO"/scripts/release/*.py "$d/scripts/release/" 2>/dev/null || true
    # the engine runs as a CONSUMER would run it: from the constitution tree, against this project. A copy
    # of the engine inside the fixture would make the fixture look like the Constitution itself, whose
    # validation needs the real independent-review digest pack (and so fails in any fixture).
    rm -f "$d/scripts/release/release_all.sh" "$d/scripts/release/version_grammar.py"
    ln -s "$SRC" "$d/scripts/release.sh"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/sync/push_all_upstreams.sh"
    printf '#!/usr/bin/env bash\necho "![]()"\nexit 0\n' >"$d/scripts/badges/compute_badges.sh"
    printf '#!/usr/bin/env bash\necho "MANIFEST-OK"\nexit 0\n' >"$d/scripts/testing/sync_issues_docs.sh"
    cp "$REPO/scripts/testing/update_readme_doc_links.sh" "$d/scripts/testing/" 2>/dev/null || true
    cp "$REPO/scripts/doc_revision_bump.sh" "$d/scripts/" 2>/dev/null || true
    cp "$REPO/scripts/testing/doc_revision_bump.sh" "$d/scripts/testing/" 2>/dev/null || true
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/scripts/run_full_suite.sh"
    cp "$REPO/scripts/gates/cm_gate_ledger_ratchet.sh" "$d/scripts/" 2>/dev/null || true
    chmod +x "$d"/scripts/*.sh "$d"/scripts/*/*.sh 2>/dev/null
    { printf '# Changelog\n\n'
      printf '## Unreleased — 2026-12-09 — development toward helixconstitution-v74\n\n- something landed\n\n'
      printf '## helixconstitution-v73.8 — 2026-12-01 — release\n\n- older\n'; } >"$d/CHANGELOG.md"
    printf '# R\n\n![Version](https://img.shields.io/badge/version-x-green)\n\nbody\n' >"$d/README.md"
    printf 'TAG_PREFIX=helixconstitution-v\nCHANGELOG=CHANGELOG.md\nTARGET=github|https://api.github.com|o/r|GITHUB_TOKEN_PR_WRITE\n' >"$d/config/release.conf"
    (
        cd "$d" || exit 1
        git init -q -b main .; git config user.email t@t; git config user.name t
        git add -A; git commit -qm init
        git remote add alpha "$d/.git"
        local t; for t in "$@"; do git commit -q --allow-empty -m "$t"; git tag -a "$t" -m "$t"; done
    )
}
next_tag() { (cd "$1" && bash scripts/release.sh 2>&1 | sed -n 's/.*next tag: *//p' | head -1); }
cur_tag()  { (cd "$1" && bash scripts/release.sh 2>&1 | sed -n 's/.*current tag: *//p' | head -1); }

# --- A. the real shape: newest tag helixconstitution-v74-pre-1, then helixconstitution-v74 is tagged ----
FA="$W/fa"; mkfix "$FA" helixconstitution-v73.7 helixconstitution-v73.8 helixconstitution-v74-pre-1
outA="$(cd "$FA" && bash scripts/release.sh 2>&1)"; rcA=$?
check "A1 dry run accepts a newest -pre-1 tag (exit 0)" "$rcA" "0"
check "A2 current tag is the pre-release" "$(cur_tag "$FA")" "helixconstitution-v74-pre-1"
check "A3 next id derived from v74-pre-1 is v74" "$(next_tag "$FA")" "helixconstitution-v74"
outA4="$(cd "$FA" && bash scripts/release.sh --release --yes --no-publish 2>&1)"; rcA4=$?
check "A4 a real (no-publish) release from the -pre-1 line completes" "$rcA4" "0"
if (cd "$FA" && git rev-parse -q --verify refs/tags/helixconstitution-v74 >/dev/null); then ok "A5 v74 was tagged"
else bad "A5 v74 was not tagged (rc=$rcA4: $(printf '%s' "$outA4" | grep -iE 'refus|die|error' | head -2 | tr '\n' '|'))"; fi
check "A6 the -pre-1 tag is untouched" "$(cd "$FA" && git rev-parse helixconstitution-v74-pre-1^{commit} >/dev/null 2>&1 && echo kept)" "kept"
check "A7 after v74 exists, the newest tag is v74 (not the longer -pre-1 string)" "$(cur_tag "$FA")" "helixconstitution-v74"
check "A8 next after v74 is v75 (decimal carry unchanged)" "$(next_tag "$FA")" "helixconstitution-v75"
case "$(cat "$FA/CHANGELOG.md")" in
    *"development toward helixconstitution-v75"*) ok "A9 handover after v74 opens the v75 cycle" ;;
    *) bad "A9 handover after v74 does not name v75" ;;
esac

# --- A'. review F-A step 1: the explicit `--tag helixconstitution-v74` from v73.8 + v74-pre-1, then a later release
FX="$W/fx"; mkfix "$FX" helixconstitution-v73.8 helixconstitution-v74-pre-1
outX="$(cd "$FX" && bash scripts/release.sh --release --yes --no-publish --tag helixconstitution-v74 2>&1)"; rcX=$?
check "AX1 --release --tag helixconstitution-v74 completes with the pre tag present" "$rcX" "0"
check "AX2 helixconstitution-v74 was created" "$(cd "$FX" && git rev-parse -q --verify refs/tags/helixconstitution-v74 >/dev/null && echo yes)" "yes"
check "AX3 the published pre tag still points where it did" "$(cd "$FX" && git rev-parse helixconstitution-v74-pre-1^{commit})" "$(cd "$FX" && git log --format=%H -1 --grep='^helixconstitution-v74-pre-1$')"
outX4="$(cd "$FX" && bash scripts/release.sh --release --yes --no-publish 2>&1)"; rcX4=$?
check "AX4 the NEXT release after v74 also completes (the pre tag no longer outranks v74)" "$rcX4" "0"
check "AX5 that later release is helixconstitution-v75" "$(cd "$FX" && git rev-parse -q --verify refs/tags/helixconstitution-v75 >/dev/null && echo yes)" "yes"

# F11: the engine must not need HOME (the guard at the api_keys.sh lookup); run once with HOME unset
(cd "$FA" && env -u HOME bash scripts/release.sh >/dev/null 2>&1); check "A10 dry run with HOME unset completes (exit 0)" "$?" "0"
# --- B. explicit pre-release tags: next number only, never skipped/reused/reset/backward -------------
FB="$W/fb"; mkfix "$FB" helixconstitution-v73.8 helixconstitution-v74-pre-1
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v74-pre-2 >/dev/null 2>&1); check "B1 --tag v74-pre-2 accepted" "$?" "0"
outB2="$(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v74-pre-3 2>&1)"; rcB2=$?
check "B2 --tag v74-pre-3 (skips 2) refused, exit 2" "$rcB2" "2"
check "B2b the refusal names the next number" "$(printf '%s' "$outB2" | grep -c -- 'next for this release is -pre-2')" "1"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v74-pre-01 >/dev/null 2>&1); check "B3 --tag v74-pre-01 (leading zero) refused" "$?" "2"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v74-pre-0 >/dev/null 2>&1); check "B4 --tag v74-pre-0 refused" "$?" "2"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v73.9-pre-1 >/dev/null 2>&1); check "B5 a pre-release ordering before the newest tag refused" "$?" "2"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v74-dev-0.0.1 >/dev/null 2>&1); check "B6 mixing -dev- into a -pre- line refused" "$?" "2"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v75-pre-1 >/dev/null 2>&1); check "B7 --tag v75-pre-1 (a new line starts at 1) accepted" "$?" "0"
(cd "$FB" && bash scripts/release.sh --tag helixconstitution-v75-pre-2 >/dev/null 2>&1); check "B8 --tag v75-pre-2 (no pre-1 yet) refused" "$?" "2"
# B6b (F5, review r1): the mixed-kind rule in the OTHER direction: a -pre- id into a line whose newest is a -dev- id
# of the same release. Accepting it would leave a tag set no later run can read (newest refuses), permanently.
FB6b="$W/fb6b"; mkfix "$FB6b" helixconstitution-v73.8 helixconstitution-v74-dev-0.0.3
(cd "$FB6b" && bash scripts/release.sh --tag helixconstitution-v74-pre-1 >/dev/null 2>&1); check "B6b mixing -pre- into a -dev- line refused, exit 2" "$?" "2"
check "B6c the refused id was not created" "$(cd "$FB6b" && git rev-parse -q --verify refs/tags/helixconstitution-v74-pre-1 >/dev/null && echo yes || echo no)" "no"
FB7="$W/fb7"; mkfix "$FB7" helixconstitution-v73.8 helixconstitution-v74-pre-1
(cd "$FB7" && bash scripts/release.sh --release --yes --no-publish --tag helixconstitution-v74-pre-2 >/dev/null 2>&1); rcB9=$?
check "B9 a real (no-publish) release of an explicit v74-pre-2 completes" "$rcB9" "0"
# B9b is non-vacuous: the fixture was seeded with the very line it asserts, so the release must also have
# promoted it to a heading of its own (otherwise the seeded line alone would satisfy the check)
if grep -q '^## helixconstitution-v74-pre-2' "$FB7/CHANGELOG.md" && grep -qE 'development toward helixconstitution-v74([^.0-9-]|$)' "$FB7/CHANGELOG.md"; then ok "B9b handover after v74-pre-2 opens the v74 cycle"
else bad "B9b handover after v74-pre-2 does not name v74 ($(grep -m1 'development toward' "$FB7/CHANGELOG.md"))"; fi
check "B9c after v74-pre-2 the derived next is v74" "$(next_tag "$FB7")" "helixconstitution-v74"
FB2="$W/fb2"; mkfix "$FB2" helixconstitution-v74-pre-1 helixconstitution-v74
(cd "$FB2" && bash scripts/release.sh --tag helixconstitution-v74-pre-2 >/dev/null 2>&1); check "B10 a pre-release after its release is refused" "$?" "2"
FB3="$W/fb3"; mkfix "$FB3" helixconstitution-v74-pre-1 helixconstitution-v74-dev-0.0.1
(cd "$FB3" && bash scripts/release.sh >/dev/null 2>&1); check "B11 a repo with -dev- and -pre- ids of one release is refused (never guessed)" "$?" "2"
FB4="$W/fb4"; mkfix "$FB4" helixconstitution-v74 helixconstitution-v74.0
(cd "$FB4" && bash scripts/release.sh >/dev/null 2>&1); check "B12 two spellings of one id (v74, v74.0) refused" "$?" "2"
# a prefixed tag outside the grammar is ignored for the derivation AND printed (review finding F-A), never
# silently dropped and never used as the current tag; --quiet does not hide the notice
FB5="$W/fb5"; mkfix "$FB5" helixconstitution-v73.8 helixconstitution-v74-rc1 helixconstitution-v74.01
outB13="$(cd "$FB5" && bash scripts/release.sh --quiet 2>&1)"; rcB13=$?
check "B13 a non-grammar prefixed tag does not stop the dry run" "$rcB13" "0"
check "B13b the non-grammar tag is printed as ignored (even with --quiet)" "$(printf '%s\n' "$outB13" | grep -c 'ignored (not the version grammar): helixconstitution-v74-rc1')" "1"
check "B13c a leading-zero spelling is printed as ignored" "$(printf '%s\n' "$outB13" | grep -c 'ignored (not the version grammar): helixconstitution-v74.01')" "1"
check "B13d the next id derives from the newest GRAMMAR tag (v73.8 -> v73.9)" "$(next_tag "$FB5")" "helixconstitution-v73.9"
FB6="$W/fb6"; mkfix "$FB6" helixconstitution-v73.8 helixconstitution-v73.9-dev-0.0.9
check "B14 -dev- arithmetic unchanged (0.0.9 -> 0.1.0)" "$(next_tag "$FB6")" "helixconstitution-v73.9-dev-0.1.0"

# without a release config the prefix is derived from the newest version-looking tag; a pre-release suffix
# must be stripped from it, or the whole tag becomes the "prefix" and nothing matches
# ONE tag only: with a second tag of the same second the creator-date pick is a tie and could hide the defect
FB8="$W/fb8"; mkfix "$FB8" helixconstitution-v74.1-pre-1
(cd "$FB8" && rm config/release.conf && git remote add gh git@github.com:o/r.git && git commit -qam noconf)
check "B15 no config: prefix derived past a -pre- suffix, next is v74.1" "$(next_tag "$FB8")" "helixconstitution-v74.1"

# --- C. the version tool, ordering and code ---------------------------------------------------------
check "C1 parse pre" "$(vg parse 74-pre-1)" "pre"
check "C2 parse release" "$(vg parse 74)" "release"
check "C3 parse dev" "$(vg parse 74-dev-0.0.4)" "dev"
for bad_id in 74-pre-0 74-pre-01 74-pre- 74-pre-1.1 74-PRE-1 74_pre_1 74-pre-1-pre-2 074 74.01 '' 74-pre-x 74-dev-; do
    vg parse "$bad_id" >/dev/null 2>&1; check "C4 parse refuses '$bad_id'" "$?" "1"
done
check "C5 next from 74-pre-7 is 74" "$(vg next 74-pre-7)" "74"
check "C6 next from 73.9 is 74.0" "$(vg next 73.9)" "74.0"
check "C7 next from 9.9.9 is 10.0.0" "$(vg next 9.9.9)" "10.0.0"
check "C8 next from 1.0-dev-0.9.9 is 1.0-dev-1.0.0" "$(vg next 1.0-dev-0.9.9)" "1.0-dev-1.0.0"
seq_in=$'p-73.8\np-74-pre-1\np-74-pre-2\np-74-pre-10\np-74\np-74.0.1-pre-1\np-74.0.1\np-75-dev-0.0.1\np-75-dev-0.1.0\np-75'
shuffled="$(printf '%s\n' "$seq_in" | sort -r)"
check "C9 sort orders pre-1 < pre-2 < pre-10 < release (numeric, not text)" "$(printf '%s\n' "$shuffled" | vg sort p- | tr '\n' ' ')" "$(printf '%s\n' "$seq_in" | tr '\n' ' ')"
prev=-1; mono=1; ids=""
while IFS= read -r t; do
    c="$(vg code "${t#p-}")" || { mono=0; break; }
    [ "$c" -gt "$prev" ] || mono=0; prev="$c"; ids="$ids $c"
done <<<"$seq_in"
check "C10 derived version code strictly increases along the ordering" "$mono" "1"
vg code 74.1000 >/dev/null 2>&1; check "C11 code refuses an out-of-domain release (never wraps)" "$?" "3"
vg code 74-pre-1000000 >/dev/null 2>&1; check "C12 code refuses an out-of-domain pre number" "$?" "3"
check "C13 code of pre-1 differs from code of its release (never equal)" "$([ "$(vg code 74-pre-1)" != "$(vg code 74)" ] && echo y)" "y"
# F10 (review r1): documented boundaries of the version code
c_p="$(vg code 74-pre-999999)"; c_r="$(vg code 74)"; c_p2="$(vg code 74-pre-999998)"
check "C15 code(74-pre-999999) stays below code(74) (top of the pre domain)" "$([ "$c_p" -lt "$c_r" ] && [ "$c_p2" -lt "$c_p" ] && echo y)" "y"
vg code 74-dev-0.0.100 >/dev/null 2>&1; check "C16 code refuses a dev component of 100 (exit 3, no collision with 0.1.0)" "$?" "3"
check "C16b code(74-dev-0.0.99) < code(74-dev-0.1.0)" "$([ "$(vg code 74-dev-0.0.99)" -lt "$(vg code 74-dev-0.1.0)" ] && echo y)" "y"
printf 'p-74-dev-0.1\n' | vg check-explicit p- p-74-dev-0.1.0 >/dev/null 2>&1; check "C17 -dev-0.1.0 refused when -dev-0.1 exists (two spellings of one id)" "$?" "1"
printf 'p-74-dev-0.1\np-74-dev-0.1.0\n' | vg newest p- >/dev/null 2>&1; check "C17b both spellings in one tag set: newest refuses" "$?" "1"
# a never-skipped, never-reset chain: walking `next` from a pre id never lands on another pre id
check "C14 the derived next of every pre id is the bare release" "$(for n in 1 2 3 9 10 99; do vg next "5.2-pre-$n"; done | sort -u)" "5.2"

# --- D. class-exhaustive: every tag shape in this repository (control-needled, §11.4.273) -----------
all_tags="$(git -C "$REPO" tag -l)"
n_all="$(printf '%s\n' "$all_tags" | grep -c .)"
pfx_tags="$(printf '%s\n' "$all_tags" | grep '^helixconstitution-v')"
n_pfx="$(printf '%s\n' "$pfx_tags" | grep -c .)"
# positive control: a tag KNOWN to exist must be seen by the same instrument; negative control must not
check "D0a positive needle: the real -pre-1 tag is seen" "$(printf '%s\n' "$pfx_tags" | grep -cx 'helixconstitution-v74-pre-1')" "1"
check "D0b negative needle: a fabricated tag is not seen" "$(printf '%s\n' "$pfx_tags" | grep -cx 'helixconstitution-v74-pre-999-fabricated')" "0"
sorted_real="$(printf '%s\n' "$pfx_tags" | vg sort helixconstitution-v)"; rcD=$?
check "D1 every helixconstitution-v tag of this repo parses and sorts ($n_pfx of $n_all tags)" "$rcD" "0"
check "D2 sort kept every prefixed tag" "$(printf '%s\n' "$sorted_real" | grep -c .)" "$n_pfx"
# D3/D4 are derived from the data (review r1 F3): they must stay green after helixconstitution-v74 exists.
pos() { printf '%s\n' "$sorted_real" | grep -nx "$1" | cut -d: -f1; }
p73="$(pos helixconstitution-v73.8)"; ppre="$(pos helixconstitution-v74-pre-1)"; prel="$(pos helixconstitution-v74)"
check "D3 the real -pre-1 orders after v73.8 and, if v74 exists, before it" "$([ -n "$p73" ] && [ -n "$ppre" ] && [ "$ppre" -gt "$p73" ] && { [ -z "$prel" ] || [ "$ppre" -lt "$prel" ]; } && echo y)" "y"
# a synthetic release id guaranteed absent from the real tag set
SYN=helixconstitution-v99999
check "D4a the synthetic release id is absent from the real tags" "$(printf '%s\n' "$pfx_tags" | grep -cx "$SYN")" "0"
check "D4 adding an absent newer release to the real set makes it newest" "$( { printf '%s\n' "$pfx_tags"; echo "$SYN"; } | vg newest helixconstitution-v)" "$SYN"
check "D4b ... and the -pre-1 never outranks it" "$( { printf '%s\n' "$pfx_tags"; echo "$SYN"; } | vg sort helixconstitution-v | tail -1)" "$SYN"
# every tag of the repo under its own shape: prefixed ids parse; foreign ones are scoped out, never refused
unscoped_rc=0
while IFS= read -r t; do
    case "$t" in helixconstitution-v*) continue ;; esac
    printf '%s\n' "$t" | vg sort helixconstitution-v >/dev/null 2>&1 || unscoped_rc=1
done <<<"$all_tags"
check "D5 foreign tags (backup/, helixcode-, helix_translate-, v*) are outside the prefix and not refused" "$unscoped_rc" "0"
prev=-1; mono=1
while IFS= read -r t; do c="$(vg code "${t#helixconstitution-v}")" || { mono=0; break; }; [ "$c" -gt "$prev" ] || mono=0; prev="$c"; done <<<"$sorted_real"
check "D6 the real ids' version codes increase strictly in order" "$mono" "1"

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
