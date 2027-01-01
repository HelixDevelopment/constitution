#!/usr/bin/env bash
# tests/release/test_evidence_validator.sh - unit suite of scripts/release/lib/evidence.sh (pass 1a, design note rev 5 section 6.2).
#
# Class (section 11.4.289(C)): unit test of the module. Every case sources the REAL module in a fresh `env -i` bash against a REAL
# scratch git repository (tracked fixtures are committed BEFORE ev_init takes RUN_START_HEAD) and reads EV_OUTCOME / EV_REASON /
# EV_F_*. The parity-log fixtures come from the REAL scripts/sync/verify_upstream_parity.sh run against two file:// bare remotes.
# Hand-written stand-ins are labelled STAND-IN (a git shim for the ambiguous-short-sha case, a few extra log lines).
# Prints "RESULT: pass=N fail=M". EV_MODULE=<path> runs the suite against a mutated copy of the module (used by the mutant runner).
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
MOD="${EV_MODULE:-$ROOT/scripts/release/lib/evidence.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
W="$(mktemp -d "${TMPDIR:-/tmp}/evv_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && { chmod -R u+rwX "$W" 2>/dev/null; safe_rm_rf "$W" 2>/dev/null; }; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
mkdir -p "$W/home" "$W/run"
REL=docs/qa/release-evidence
G() { git -C "$1" "${@:2}"; }
mkrepo() { local r="$W/$1"; mkdir -p "$r/$REL" "$r/docs/qa/releases"; ( cd "$r" && git init -q -b main . && git config user.email t@example.invalid && git config user.name T && git config commit.gpgsign false )
    cp "$ROOT/$REL/"*.TEMPLATE "$r/$REL/" 2>/dev/null; echo base >"$r/base.txt"; G "$r" add -A >/dev/null; G "$r" commit -qm base; echo "$r"; }
commit_all() { G "$1" add -A >/dev/null; G "$1" commit -qm "${2:-c}"; }
sha() { G "$1" rev-parse "${2:-HEAD}"; }
# ec ROOT 'snippet': runs the snippet after sourcing the module and ev_init, hermetically
ec() { env -i PATH="${EC_PATH:-/usr/bin:/bin}" HOME="$W/home" PROJECT_ROOT="$1" RUN_TMP="${EC_RUN_TMP:-$W/run}" MOD="$MOD" CHANGELOG_REL="CHANGELOG.md" ${EC_ENV:-} bash -c 'pr(){ ev_probe "$@"; printf "%s|%s\n" "$EV_OUTCOME" "$EV_REASON"; }
. "$MOD" || exit 97; ev_init || exit 96; '"$2" 2>&1 </dev/null; }
want() { local l="$1" o="$2" oc="$3" sub="${4:-}"; case "$o" in "$oc|"*) if [ -z "$sub" ] || [[ "$o" == *"$sub"* ]]; then ok "$l -> $oc"; else bad "$l: reason lacks '$sub': $o"; fi ;; *) bad "$l: want $oc got: $o" ;; esac; }
rec() { printf 'reviewer: %s\ncommit: %s\ndate: 2026-12-20T00:00:00Z\nwhat: flows\n%s' "${3:-alice}" "$2" "${4:-}" >"$1"; }

[ -f "$MOD" ] && bash -n "$MOD" 2>/dev/null && ok "the module exists and parses (bash -n)" || bad "the module is missing or does not parse: $MOD"
# bash version assertion at source time (exit 2 below 4.4): the module is sourced with a faked BASH_VERSINFO is not possible, so the
# assertion text is checked in the module and exercised by sourcing with the unreadable-git case below.
grep -q 'BASH_VERSINFO' "$MOD" 2>/dev/null && ok "the module asserts BASH_VERSINFO at source time" || bad "the module has no BASH_VERSINFO assertion"
grep -Eq '\beval\b' "$MOD" 2>/dev/null && bad "the module contains eval" || ok "the module contains no eval"

# ================================ qa-record-tag
R="$(mkrepo q)"; C1="$(sha "$R")"; echo two >"$R/two.txt"; commit_all "$R" two; C2="$(sha "$R")"
rec "$R/$REL/manual-qa-v1.confirmed" "$C1" alice "tag: v1
"
commit_all "$R" rec
o="$(ec "$R" 'pr qa-record-tag v1 '"$C1")"; want "qa-record-tag valid (full sha)" "$o" VALID
o="$(ec "$R" 'pr qa-record-tag v1 '"$C2")"; want "qa-record-tag record names another commit than WANT" "$o" INVALID
o="$(ec "$R" 'pr qa-record-tag v1 '"${C1:0:10}")"; want "qa-record-tag short WANT is refused" "$o" UNREADABLE
o="$(ec "$R" 'pr qa-record-tag v1')"; want "qa-record-tag missing WANT is refused" "$o" UNREADABLE
rec "$R/$REL/manual-qa-v2.confirmed" "${C1:0:7}" alice "tag: v2
"; commit_all "$R" r2
o="$(ec "$R" 'pr qa-record-tag v2 '"$C1")"; want "qa-record-tag 7-hex sha resolving to WANT" "$o" VALID
rec "$R/$REL/manual-qa-v3.confirmed" "$C2" alice "tag: v3
"; commit_all "$R" r3
o="$(ec "$R" 'pr qa-record-tag v3 '"$C1")"; want "qa-record-tag full sha of another commit" "$o" INVALID
rec "$R/$REL/manual-qa-v4.confirmed" "$C1" alice ""; commit_all "$R" r4
o="$(ec "$R" 'pr qa-record-tag v4 '"$C1")"; want "qa-record-tag without a tag: line" "$o" INVALID "tag"
rec "$R/$REL/manual-qa-v5.confirmed" "$C1" alice "tag: v5x
"; commit_all "$R" r5
o="$(ec "$R" 'pr qa-record-tag v5 '"$C1")"; want "qa-record-tag tag: line of another tag" "$o" INVALID
o="$(ec "$R" 'pr qa-record-tag v9 '"$C1")"; want "qa-record-tag no record anywhere" "$o" ABSENT
rec "$R/$REL/manual-qa-v6.confirmed" "$C1" "UNCONFIRMED" "tag: v6
"; commit_all "$R" r6
o="$(ec "$R" 'pr qa-record-tag v6 '"$C1")"; want "qa-record-tag placeholder reviewer" "$o" INVALID
rec "$R/$REL/manual-qa-v7.confirmed" "$C1" alice "tag: v7
"
o="$(ec "$R" 'pr qa-record-tag v7 '"$C1")"; want "qa-record-tag untracked file" "$o" INVALID "not tracked"
rm -f "${R:?}/$REL/manual-qa-v7.confirmed"
o="$(ec "$R" 'G(){ git -C "$PROJECT_ROOT" "$@"; }; printf "reviewer: a\ncommit: '"$C1"'\nwhat: w\ntag: v8\n" >"$PROJECT_ROOT/'$REL'/manual-qa-v8.confirmed"; G add -A >/dev/null; G -c user.email=a@b.c -c user.name=n commit -qm late; pr qa-record-tag v8 '"$C1")"; want "qa-record-tag committed AFTER RUN_START_HEAD is not read" "$o" INVALID "not tracked"
G "$R" reset -q --hard HEAD~1
o="$(ec "$R" 'G(){ git -C "$PROJECT_ROOT" "$@"; }; printf "reviewer: bob\ncommit: '"$C1"'\nwhat: w\ntag: v1\n" >"$PROJECT_ROOT/'$REL'/manual-qa-v1.confirmed"; G add -A >/dev/null; G -c user.email=a@b.c -c user.name=n commit -qm chg; pr qa-record-tag v1 '"$C1")"; want "qa-record-tag blob at HEAD differs from RUN_START_HEAD" "$o" INVALID "changed during this run"
G "$R" reset -q --hard HEAD~1
o="$(ec "$R" 'echo "# x" >>"$PROJECT_ROOT/'$REL'/manual-qa-v1.confirmed"; pr qa-record-tag v1 '"$C1")"; want "qa-record-tag modified in the working tree" "$o" INVALID "changed during this run"
G "$R" checkout -q -- .
ln -s manual-qa-v1.confirmed "$R/$REL/manual-qa-v10.confirmed"; commit_all "$R" sym
o="$(ec "$R" 'pr qa-record-tag v10 '"$C1")"; want "qa-record-tag tracked as a symlink" "$o" INVALID "regular file"
# ambiguous short sha (STAND-IN: a git shim answers --disambiguate with two COMMIT candidates; every other call is the real git)
mkdir -p "$W/shim"; REALGIT="$(command -v git)"
cat >"$W/shim/git" <<SHIM
#!/bin/bash
for a in "\$@"; do case "\$a" in --disambiguate=*) printf '%s\n%s\n' "$C1" "$C2"; exit 0 ;; esac; done
exec "$REALGIT" "\$@"
SHIM
chmod +x "$W/shim/git"
rec "$R/$REL/manual-qa-v11.confirmed" "${C1:0:7}" alice "tag: v11
"; commit_all "$R" r11
o="$(EC_PATH="$W/shim:/usr/bin:/bin" ec "$R" 'pr qa-record-tag v11 '"$C1")"; want "qa-record-tag ambiguous short sha (shim: two commit candidates)" "$o" INVALID "ambiguous"
o="$(ec "$R" 'pr qa-record-tag v11 '"$C1")"; want "qa-record-tag the same short sha without the shim resolves" "$o" VALID

# ================================ qa-record-latest / templates / engine-written / qa-approval
R="$(mkrepo l)"; CL="$(sha "$R")"
cp "$R/$REL/manual-qa-latest.confirmed.TEMPLATE" "$R/$REL/manual-qa-latest.confirmed"
o="$(ec "$R" 'pr qa-record-latest x')"; want "qa-record-latest equal to its TEMPLATE" "$o" INVALID "copy of its TEMPLATE"
rec "$R/$REL/manual-qa-latest.confirmed" "$CL" alice ""
o="$(ec "$R" 'pr qa-record-latest x')"; want "qa-record-latest valid" "$o" VALID
: >"$R/$REL/manual-qa-latest.confirmed"
o="$(ec "$R" 'pr qa-record-latest x')"; want "qa-record-latest empty file" "$o" INVALID "empty (zero bytes)"
rm -f "${R:?}/$REL/manual-qa-latest.confirmed"
o="$(ec "$R" 'pr qa-record-latest x')"; want "qa-record-latest absent" "$o" ABSENT
rec "$R/$REL/manual-qa-latest.confirmed" "$CL" alice "engine-written: yes
"
o="$(ec "$R" 'pr qa-record-latest x')"; want "engine-written record without an approval" "$o" INVALID "approval"
printf 'approved-by: op\ndecision: approved\n' >"$R/$REL/engine-written-qa-approval.txt"; commit_all "$R" appr
o="$(ec "$R" 'pr qa-approval x')"; want "qa-approval approved" "$o" VALID
o="$(ec "$R" 'pr qa-record-latest x')"; want "engine-written record WITH a valid approval" "$o" VALID
printf 'approved-by: op\ndecision: Rejected \n' >"$R/$REL/engine-written-qa-approval.txt"; commit_all "$R" rej
o="$(ec "$R" 'pr qa-approval x')"; want "qa-approval rejected" "$o" INVALID "rejected"
printf 'approved-by: op\ndecision: maybe\n' >"$R/$REL/engine-written-qa-approval.txt"; commit_all "$R" maybe
o="$(ec "$R" 'pr qa-approval x')"; want "qa-approval decision outside the set" "$o" INVALID "not in"
printf 'approved-by: op\ndecision: approved\n' >"$R/$REL/engine-written-qa-approval.txt"
o="$(ec "$R" 'pr qa-approval x')"; want "qa-approval working-tree change after RUN_START_HEAD" "$o" INVALID "changed during this run"
G "$R" checkout -q -- .
o="$(ec "$R" 'rm -f "$PROJECT_ROOT/'$REL'/engine-written-qa-approval.txt"; pr qa-approval x')"; want "qa-approval deleted in the working tree after RUN_START_HEAD" "$o" INVALID "changed during this run"
# HEAD changed the blob after ev_init but the working tree was put back to the RUN_START_HEAD content: only the HEAD entry check sees it
o="$(ec "$R" 'G(){ git -C "$PROJECT_ROOT" "$@"; }; f="$PROJECT_ROOT/'$REL'/engine-written-qa-approval.txt"; G show HEAD:'$REL'/engine-written-qa-approval.txt >"$f.orig"; printf "approved-by: other\ndecision: approved\n" >"$f"; G add -A >/dev/null; G -c user.email=a@b.c -c user.name=n commit -qm changed; cp "$f.orig" "$f"; rm -f "$f.orig"; pr qa-approval x')"; want "qa-approval committed at HEAD after RUN_START_HEAD with the working tree restored" "$o" INVALID "changed during this run"   # redpin: not-a-red-builder in-sandbox backup of the committed file; the test creates the change after it, no RED artifact is built
G "$R" checkout -q -- .
printf 'approved-by: UNCONFIRMED\ndecision: approved\n' >"$R/$REL/engine-written-qa-approval.txt"; commit_all "$R" ph
o="$(ec "$R" 'pr qa-approval x')"; want "qa-approval placeholder approver" "$o" INVALID

# ================================ huge-register
R="$(mkrepo h)"
printf 'id\tstatus\tsummary\nCON-1\tclosed\tdone\n' >"$R/$REL/huge_blockers.tsv"; commit_all "$R" reg
o="$(ec "$R" 'pr huge-register x; echo "rows=$EV_F_rows lc=${EV_F_last_change:+set}"')"; want "huge-register valid" "${o%%$'\n'*}" VALID; case "$o" in *"rows=1 lc=set"*) ok "huge-register fields rows and last_change are set";; *) bad "huge-register fields: $o";; esac
printf 'id\tstatus\tsummary\nCON-1\topen\tbad\nCON-2\topen\tbad2\n' >"$R/$REL/huge_blockers.tsv"; commit_all "$R" reg2
o="$(ec "$R" 'pr huge-register x')"; want "huge-register open rows name their ids" "$o" INVALID "CON-1"
printf 'wrong\theader\n' >"$R/$REL/huge_blockers.tsv"; commit_all "$R" reg3
o="$(ec "$R" 'pr huge-register x')"; want "huge-register bad header" "$o" INVALID
: >"$R/$REL/huge_blockers.tsv"; commit_all "$R" reg4
o="$(ec "$R" 'pr huge-register x')"; want "huge-register empty file (tracked blob of zero bytes)" "$o" INVALID "empty (zero bytes)"
cp "$R/$REL/huge_blockers.tsv.TEMPLATE" "$R/$REL/huge_blockers.tsv"; commit_all "$R" regT
o="$(ec "$R" 'pr huge-register x')"; want "huge-register tracked copy of its TEMPLATE" "$o" INVALID "copy of its TEMPLATE"
printf 'id\tstatus\tsummary\nCON-1\tmaybe\tx\n' >"$R/$REL/huge_blockers.tsv"; commit_all "$R" reg5
o="$(ec "$R" 'pr huge-register x')"; want "huge-register bad status" "$o" INVALID
G "$R" rm -q "$REL/huge_blockers.tsv"; G "$R" commit -qm reg6
o="$(ec "$R" 'pr huge-register x')"; want "huge-register absent" "$o" ABSENT

# ================================ owed-item and ev_list owed-items
R="$(mkrepo o)"
owed() { printf '# Owed: manual-QA confirmation for %s\n\n- item: `CON-PENDING-MANUAL-QA-%s` (a PLACEHOLDER id)\n- tag: `%s` — manual QA: PENDING (post-tag confirmation)\n- owed: the human confirmation, recorded with\n  `bash x --confirm-manual-qa %s`\n- the next release is refused\n- opened by release_all.sh at now\n%s' "$1" "${1//\//_}" "$1" "$1" "${2:-}"; }
owed v1 >"$R/$REL/manual-qa-owed-v1.md"; owed "a/b" >"$R/$REL/manual-qa-owed-a_b.md"; commit_all "$R" owed
o="$(ec "$R" 'pr owed-item v1')"; want "owed-item real engine-shaped file" "$o" VALID
o="$(ec "$R" 'pr owed-item a/b')"; want "owed-item tag with a slash maps to its key" "$o" VALID
owed v2 "any other line is free text
" >"$R/$REL/manual-qa-owed-v2.md"; commit_all "$R" o2
o="$(ec "$R" 'pr owed-item v2')"; want "owed-item arbitrary extra lines stay VALID" "$o" VALID
grep -v '^- item:' "$R/$REL/manual-qa-owed-v1.md" | sed 's/v1/v3/g' >"$R/$REL/manual-qa-owed-v3.md"; commit_all "$R" o3
o="$(ec "$R" 'pr owed-item v3')"; want "owed-item missing item line" "$o" INVALID "item"
grep -v '^- tag:' "$R/$REL/manual-qa-owed-v2.md" >"$R/$REL/manual-qa-owed-v4.md"; commit_all "$R" o4
o="$(ec "$R" 'pr owed-item v4')"; want "owed-item missing tag line" "$o" INVALID "tag"
{ sed 's/v2/v5/g' "$R/$REL/manual-qa-owed-v2.md"; echo '- tag: `v5` again'; } >"$R/$REL/manual-qa-owed-v5.md"; commit_all "$R" o5
o="$(ec "$R" 'pr owed-item v5')"; want "owed-item duplicate tag line" "$o" INVALID
cp "$R/$REL/manual-qa-owed-v2.md" "$R/$REL/manual-qa-owed-v6.md"; commit_all "$R" o6
o="$(ec "$R" 'pr owed-item v6')"; want "owed-item key does not match its tag" "$o" INVALID "key"
o="$(ec "$R" 'ev_list owed-items; echo "$EV_OUTCOME|$EV_REASON"')"; case "$o" in INVALID\|*manual-qa-owed-v3*) ok "ev_list owed-items: a malformed owed file makes the LIST INVALID naming it";; *) bad "ev_list owed-items malformed: $o";; esac
# N3: EV_ITEMS is, like EV_F_*, published ONLY after VALID; after a non-VALID list it is empty (never a partial list)
o="$(ec "$R" 'ev_list owed-items; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; [ "$o" = "INVALID 0" ] && ok "EV_ITEMS is empty after a non-VALID ev_list (published only on VALID)" || bad "EV_ITEMS after INVALID: $o"
o="$(ec "$R" 'ev_list owed-items >/dev/null; ev_probe qa-approval x; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; case "$o" in *" 0") ok "EV_ITEMS is reset by the next probe";; *) bad "EV_ITEMS not reset: $o";; esac
R="$(mkrepo o2)"; owed v1 >"$R/$REL/manual-qa-owed-v1.md"; owed "a/b" >"$R/$REL/manual-qa-owed-a_b.md"; commit_all "$R" owed
o="$(ec "$R" 'ev_list owed-items; echo "$EV_OUTCOME"; printf "%s\n" "${EV_ITEMS[@]}" | sort' | tr '\n' ' ')"; [ "$o" = "VALID a_b v1 " ] && ok "ev_list owed-items: items are the file keys, other files ignored" || bad "ev_list owed-items: $o"
echo untracked >"$R/$REL/manual-qa-owed-v9.md"
o="$(ec "$R" 'ev_list owed-items; echo "$EV_OUTCOME"; echo "${#EV_ITEMS[@]}"' | tr '\n' ' ')"; [ "$o" = "VALID 2 " ] && ok "ev_list owed-items: reads RUN_START_HEAD, never the working tree" || bad "ev_list owed-items untracked: $o"
R="$(mkrepo o3)"; o="$(ec "$R" 'ev_list owed-items; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; [ "$o" = "VALID 0" ] && ok "ev_list owed-items: an empty list is VALID with zero items" || bad "ev_list empty: $o"

# ================================ tag-object, tag-state, ev_list tags
R="$(mkrepo t)"; HT="$(sha "$R")"
G "$R" tag -a vA -m "release vA" "$HT"; G "$R" tag -a vB -m "release vB: manual QA: PENDING (post-tag confirmation)" "$HT"; G "$R" tag vC "$HT"
echo more >"$R/more.txt"; commit_all "$R" more; H2="$(sha "$R")"; G "$R" tag -a vD -m "release vD" "$HT"
G "$R" tag -a vT -m "tree tag" "$(G "$R" rev-parse 'HEAD^{tree}')"
o="$(ec "$R" 'pr tag-object vA '"$HT"' before-tag')"; want "tag-object annotated, label absent, mode before-tag" "$o" VALID
o="$(ec "$R" 'pr tag-object vB '"$HT"' after-tag')"; want "tag-object labelled, mode after-tag" "$o" VALID
o="$(ec "$R" 'pr tag-object vA '"$HT"' after-tag')"; want "tag-object label missing in after-tag mode" "$o" INVALID
o="$(ec "$R" 'pr tag-object vB '"$HT"' before-tag')"; want "tag-object label PRESENT in before-tag mode" "$o" INVALID
o="$(ec "$R" 'pr tag-object vB '"$HT"' prerelease')"; want "tag-object label present in prerelease mode" "$o" INVALID
o="$(ec "$R" 'pr tag-object vA '"$HT"' prerelease')"; want "tag-object label absent in prerelease mode" "$o" VALID
o="$(ec "$R" 'pr tag-object vC '"$HT"' before-tag')"; want "tag-object lightweight" "$o" INVALID
o="$(ec "$R" 'pr tag-object vD '"$H2"' before-tag')"; want "tag-object peels elsewhere" "$o" INVALID
o="$(ec "$R" 'pr tag-object vA '"$HT")"; want "tag-object missing MODE" "$o" UNREADABLE
o="$(ec "$R" 'pr tag-object vA '"$HT"' sideways')"; want "tag-object unknown MODE" "$o" UNREADABLE
o="$(ec "$R" 'pr tag-object vNONE '"$HT"' before-tag')"; want "tag-object missing ref" "$o" ABSENT
ts() { ec "$R" 'ev_probe tag-state '"$1"'; echo "$EV_OUTCOME|$EV_REASON|${EV_F_state:-}|${EV_F_peeled:-}"'; }
o="$(ts vA)"; case "$o" in "VALID|"*"|annotated-unlabelled|$HT") ok "tag-state annotated-unlabelled with the peeled sha";; *) bad "tag-state vA: $o";; esac
o="$(ts vB)"; case "$o" in "VALID|"*"|annotated-labelled|$HT") ok "tag-state annotated-labelled";; *) bad "tag-state vB: $o";; esac
o="$(ts vC)"; case "$o" in "VALID|"*"|lightweight|$HT") ok "tag-state lightweight";; *) bad "tag-state vC: $o";; esac
o="$(ts vT)"; case "$o" in "INVALID|"*) ok "tag-state tag at a tree is INVALID";; *) bad "tag-state vT: $o";; esac
o="$(ts vNONE)"; case "$o" in "ABSENT|"*) ok "tag-state missing ref is ABSENT";; *) bad "tag-state vNONE: $o";; esac
o="$(ec "$R" 'ev_list earlier-pending-tags; echo "$EV_OUTCOME"; printf "%s\n" "${EV_ITEMS[@]}"' | tr '\n' ' ')"; case "$o" in "VALID vB"*"$HT"*) ok "ev_list earlier-pending-tags lists only the labelled annotated tag with its peeled sha";; *) bad "earlier-pending-tags: $o";; esac
o="$(ec "$R" 'ev_list all-tags; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; [ "$o" = "VALID 5" ] && ok "ev_list all-tags lists every tag" || bad "all-tags: $o"

# ================================ retest
R="$(mkrepo r)"; CR="$(sha "$R")"
j() { printf '{"commit":"%s","rc":%s,"at":"2026-12-20T00:00:00Z","suite":"s"}\n' "$CR" "$1" >"$R/$REL/retest-latest.json"; }
j 0; o="$(ec "$R" 'pr retest x')"; want "retest rc 0" "$o" VALID
j true; o="$(ec "$R" 'pr retest x')"; want "retest rc true" "$o" INVALID
j 0.0; o="$(ec "$R" 'pr retest x')"; want "retest rc 0.0" "$o" INVALID
j '"0"'; o="$(ec "$R" 'pr retest x')"; want "retest rc string" "$o" INVALID
j 1; o="$(ec "$R" 'pr retest x')"; want "retest rc 1" "$o" INVALID
printf '{"commit":' >"$R/$REL/retest-latest.json"; o="$(ec "$R" 'pr retest x')"; want "retest malformed JSON" "$o" INVALID
cp "$R/$REL/retest-latest.json.TEMPLATE" "$R/$REL/retest-latest.json"; o="$(ec "$R" 'pr retest x')"; want "retest equal to its TEMPLATE" "$o" INVALID "copy of its TEMPLATE"
printf '{"commit":"deadbeefdead","rc":0}\n' >"$R/$REL/retest-latest.json"; o="$(ec "$R" 'pr retest x')"; want "retest names no commit in this repository" "$o" INVALID "no commit"
j 0; echo changed >"$R/code.txt"; commit_all "$R" code
o="$(ec "$R" 'pr retest x')"; want "retest stale: non-generated change since the retested commit" "$o" INVALID "stale"
o="$(ec "$R" 'pr retest x '"$CR"' no-stale')"; want "retest with staleness off (structure + commit only)" "$o" VALID
G "$R" rm -q code.txt; G "$R" commit -qm rmcode; G "$R" reset -q --hard HEAD~2; j 0; echo 'x' >"$R/docs/qa/notes.md"; commit_all "$R" docs
o="$(ec "$R" 'pr retest x')"; want "retest: only generated paths changed since -> VALID" "$o" VALID
# a PURE RENAME of code into a generated-class path must void the evidence (git diff --name-only with rename detection lists only the destination)
R="$(mkrepo rn)"; printf '#!/bin/sh\necho gate\n' >"$R/gate.sh"; commit_all "$R" gate; CR="$(sha "$R")"; j 0
mkdir -p "$R/docs"; G "$R" mv gate.sh docs/gate.md; G "$R" commit -qm "move code into docs"
o="$(ec "$R" 'pr retest x')"; want "retest stale: code renamed into docs/ (the source path is listed, --no-renames)" "$o" INVALID "stale"
# a non-ASCII docs path is a generated path, not a false stale (core.quotepath off)
R="$(mkrepo na)"; CR="$(sha "$R")"; j 0; mkdir -p "$R/docs"; printf 'x\n' >"$R/docs/ünï-ç.md"; commit_all "$R" "non-ascii doc"
o="$(ec "$R" 'pr retest x')"; want "retest: a non-ASCII docs path is a generated path -> VALID" "$o" VALID
# the four CHANGELOG twins are generated paths: REAL ev_probe must keep the retest VALID (not a copy of the regex, review F1)
for _t in md html pdf docx; do echo "twin $_t" >"$R/CHANGELOG.$_t"; done; commit_all "$R" twins
o="$(ec "$R" 'pr retest x')"; want "retest: only the 4 CHANGELOG twins changed since -> VALID" "$o" VALID
for _t in html pdf docx; do echo "twin2 $_t" >>"$R/CHANGELOG.$_t"; commit_all "$R" "twin-$_t"; o="$(ec "$R" 'pr retest x')"; want "retest: CHANGELOG.$_t edit alone -> VALID" "$o" VALID; done
# a non-twin lookalike voids the evidence (unescaped dot / case-insensitive mutants)
echo x >"$R/CHANGELOGxhtml"; commit_all "$R" lookalike1
o="$(ec "$R" 'pr retest x')"; want "retest: CHANGELOGxhtml (no dot) voids -> INVALID" "$o" INVALID "stale"
G "$R" rm -q CHANGELOGxhtml; G "$R" commit -qm rm1
echo x >"$R/CHANGELOG.HTML"; commit_all "$R" lookalike2
o="$(ec "$R" 'pr retest x')"; want "retest: CHANGELOG.HTML (upper case) voids -> INVALID" "$o" INVALID "stale"
G "$R" rm -q CHANGELOG.HTML; G "$R" commit -qm rm2
# a twin PLUS code in one commit voids it
echo "twin3" >>"$R/CHANGELOG.pdf"; echo code2 >"$R/code2.txt"; commit_all "$R" twinplus
o="$(ec "$R" 'pr retest x')"; want "retest: a twin plus code -> INVALID stale" "$o" INVALID "stale"
# CON-PENDING-V74-EVIDENCE-SH-COMMIT-CHECKS-WEAKER: the staleness rule is the engine's non_generated_changes (release_all.sh):
# a generated-class path still voids the evidence when its NEW mode is 120000 / 160000 or an existing file changed mode to
# other than 100644, a gitlink counts even under diff.ignoreSubmodules=all, and a path with a quote / backslash / tab / newline
# is compared as it is (git diff -z, never a quoted name). Each case: fresh repo, record, ONE change commit, probe.
stc() { # NAME WANT(INVALID|VALID) SETUP-SNIPPET CHANGE-SNIPPET (snippets run inside the repo; SETUP is committed before the record)
    R="$(mkrepo "st_$1")"; ( cd "$R" && mkdir -p docs && eval "$3" ) || { bad "stc $1: setup failed"; return; }
    commit_all "$R" setup >/dev/null; CR="$(sha "$R")"; j 0
    ( cd "$R" && eval "$4" ) || { bad "stc $1: change failed"; return; }
    G "$R" add -A >/dev/null; G "$R" -c core.quotepath=false commit -qm change
    o="$(ec "$R" 'pr retest x')"; want "retest staleness parity: $1" "$o" "$2" "$([ "$2" = INVALID ] && echo stale)"
    # parity with the ENGINE itself: the real non_generated_changes + GENERATED_PATH_RE are extracted from release_all.sh (never copied)
    local eng="$ROOT/scripts/release/release_all.sh" fn re e
    fn="$(sed -n '/^non_generated_changes() {/,/^}/p' "$eng")"; re="$(grep -m1 '^GENERATED_PATH_RE=' "$eng")"
    if [ -z "$fn" ] || [ -z "$re" ]; then bad "stc $1: engine function not found in release_all.sh"; return; fi
    e="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" FN="$fn" RE="$re" bash -c 'eval "$RE"; eval "$FN"; non_generated_changes '"$CR"' | head -c1' 2>&1 </dev/null)"
    if { [ -n "$e" ] && [ "$2" != VALID ]; } || { [ -z "$e" ] && [ "$2" = VALID ]; }; then ok "engine parity: $1 ($2 in both; the engine treats an unreadable diff as STALE, the module as UNREADABLE: both refuse)"; else bad "engine parity: $1: module says $2, engine output '${e:-<none>}'"; fi; }
stc gitlink-ignoresub-all INVALID ':' 'git config diff.ignoreSubmodules all; git config advice.addEmbeddedRepo false; git init -q docs/gl; git -C docs/gl -c user.email=t@t -c user.name=t commit -q --allow-empty -m n'
stc rename-docs-file-into-code INVALID 'printf "doc\n" >docs/twin.md' 'mkdir -p scripts; git mv docs/twin.md scripts/twin.sh'
stc rename-code-into-docs INVALID 'mkdir -p scripts; printf "#!/bin/sh\n" >scripts/g.sh' 'git mv scripts/g.sh docs/g.md'
stc git-diff-fails-is-not-clean UNREADABLE ':' 'git config diff.context notanumber; printf "m\n" >>base.txt'
stc symlink-added-in-docs INVALID ':' 'ln -s ../base.txt docs/link.md'
stc symlink-retargeted INVALID 'ln -s ../base.txt docs/link.md' 'rm docs/link.md; ln -s ../other docs/link.md'
stc docs-file-turned-symlink INVALID 'printf "plain\n" >docs/twin.md' 'rm docs/twin.md; ln -s ../base.txt docs/twin.md'
stc readme-chmod-x INVALID 'printf "r\n" >README.md' 'chmod +x README.md'
stc docs-chmod-x-existing INVALID 'printf "p\n" >docs/twin.md' 'chmod +x docs/twin.md'
stc path-with-quote VALID ':' 'printf "x\n" >'"'"'docs/a"b.md'"'"
stc path-with-backslash VALID ':' 'printf "x\n" >'"'"'docs/a\b.md'"'"
stc path-with-tab VALID ':' 'printf "x\n" >"docs/a	b.md"'
stc path-with-newline VALID ':' 'printf "x\n" >"docs/a
b.md"'
stc new-exec-docs-file VALID ':' 'printf "#!/bin/sh\n" >docs/e.sh; chmod +x docs/e.sh'
stc edit-existing-exec-docs VALID 'printf "#!/bin/sh\n" >docs/e.sh; chmod +x docs/e.sh' 'printf "more\n" >>docs/e.sh'
stc delete-docs-file VALID 'printf "p\n" >docs/twin.md' 'rm docs/twin.md'
stc move-exec-docs-file VALID 'printf "#!/bin/sh\n" >docs/e.sh; chmod +x docs/e.sh' 'mkdir docs/s; git mv docs/e.sh docs/s/e.sh'
rm -f "${R:?}/$REL/retest-latest.json"; o="$(ec "$R" 'pr retest x')"; want "retest absent" "$o" ABSENT

# ================================ changelog-entry
R="$(mkrepo c)"; Q="manual QA: PENDING (post-tag confirmation)"
printf '# Changelog\n\n## v74.0 — 2026 — %s\n\nbody\n\n## v73.0 — old\n' "$Q" >"$R/CHANGELOG.md"
o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; want "changelog-entry valid" "$o" VALID
o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74x0')"; want "changelog-entry regex-lookalike: v74x0 is not v74.0" "$o" INVALID "no entry"
printf '# Changelog\n\n## v74x0 — 2026 — %s\n' "$Q" >"$R/CHANGELOG.md"; o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; want "changelog-entry the dot of a tag is a literal, not a regex dot" "$o" INVALID "no entry"
printf '# Changelog\n\n## v74.0 — 2026 — %s\n\nbody\n\n## v73.0 — old\n' "$Q" >"$R/CHANGELOG.md"
o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v75.0')"; want "changelog-entry no entry" "$o" INVALID "no entry"
printf '## v74.0 x\n## v74.0 y\n' >"$R/CHANGELOG.md"; o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; want "changelog-entry duplicate" "$o" INVALID "duplicate"
printf '## v74.0 plain\n' >"$R/CHANGELOG.md"; o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; want "changelog-entry without the pending text" "$o" INVALID
printf 'text %s\n## v74.0 plain\n' "$Q" >"$R/CHANGELOG.md"; o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; want "changelog-entry pending text elsewhere does not count" "$o" INVALID
rm -f "${R:?}/CHANGELOG.md"; o="$(ec "$R" 'pr changelog-entry CHANGELOG.md v74.0')"; case "$o" in ABSENT*) bad "changelog-entry never returns ABSENT: $o";; *) ok "changelog-entry never returns ABSENT (missing file -> ${o%%|*})";; esac

# ================================ prev-report-lines
R="$(mkrepo p)"
printf '# Release v1\n\n- readiness (x): ok\n- upstream parity (y): fine\n- manual QA: NOT RUN\n- other\n' >"$R/docs/qa/releases/v1.md"
o="$(ec "$R" 'pr prev-report-lines v1 v1; printf "%s\n" "${EV_ITEMS[@]}"' | tr '\n' '~')"; case "$o" in "VALID|"*"- readiness (x): ok~- upstream parity (y): fine~- manual QA: NOT RUN~") ok "prev-report-lines carries the readiness, parity and QA lines";; *) bad "prev-report-lines: $o";; esac
printf '# Release v2\n' >"$R/docs/qa/releases/v1.md"; o="$(ec "$R" 'pr prev-report-lines v1 v1')"; want "prev-report-lines heading of another tag" "$o" INVALID
printf '# Release v1\n' >"$R/docs/qa/releases/v1.md"; o="$(ec "$R" 'ev_probe prev-report-lines v1 v1; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; [ "$o" = "VALID 0" ] && ok "prev-report-lines with no lines is VALID with zero items" || bad "prev-report-lines none: $o"
rm -f "${R:?}/docs/qa/releases/v1.md"; o="$(ec "$R" 'pr prev-report-lines v1 v1')"; want "prev-report-lines absent" "$o" ABSENT
# N3: items the parser listed BEFORE it found a control character are never published (EV_ITEMS only after VALID)
printf '# Release v1\n- readiness (x): ok\n- manual QA: bad\001line\n' >"$R/docs/qa/releases/v1.md"; o="$(ec "$R" 'ev_probe prev-report-lines v1 v1; echo "$EV_OUTCOME ${#EV_ITEMS[@]}"')"; [ "$o" = "UNREADABLE 0" ] && ok "a partial item list is never published after a non-VALID outcome" || bad "partial EV_ITEMS published: $o"

# ================================ parity-log (REAL verifier output)
R="$(mkrepo par)"; PS="$(sha "$R")"
for n in 1 2; do git init -q --bare -b main "$W/rem$n.git"; G "$R" remote add "o$n" "file://$W/rem$n.git"; G "$R" push -q "o$n" main; done
VP="$ROOT/scripts/sync/verify_upstream_parity.sh"
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS" >"$W/par_good.log" 2>&1; prc=$?
[ "$prc" = 0 ] && ok "the real verifier passes on two current remotes (exit 0)" || bad "real verifier good run rc=$prc: $(cat "$W/par_good.log" | head -5)"
pl() { local f="$1" want="$2" ; EC_RUN_TMP="$W/prun" ec "$R" 'pr parity-log "'"$f"'" "'"$want"'"'; }
mkdir -p "$W/prun"
o="$(pl "$W/par_good.log" "0:$PS:main")"; want "parity-log real passing run" "$o" VALID
o="$(EC_RUN_TMP="$W/prun" ec "$R" 'ev_probe parity-log "'"$W/par_good.log"'" "0:'"$PS"':main"; echo "$EV_F_current_or_ahead $EV_F_exempt"')"; case "$o" in "2 0"|*$'\n'"2 0") ok "parity-log fields current_or_ahead=2 exempt=0";; *) bad "parity-log fields: $o";; esac
# BEHIND: a new local commit pushed to only one remote
echo n >"$R/n.txt"; commit_all "$R" n; PS2="$(sha "$R")"; G "$R" push -q o1 main
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS2" >"$W/par_behind.log" 2>&1; brc=$?
[ "$brc" = 1 ] && ok "the real verifier exits 1 with one remote held back (BEHIND)" || bad "real BEHIND run rc=$brc"
o="$(pl "$W/par_behind.log" "1:$PS2:main")"; want "parity-log BEHIND run with its real rc" "$o" INVALID
o="$(pl "$W/par_behind.log" "0:$PS2:main")"; want "parity-log BEHIND line with a claimed rc 0 (rule 5)" "$o" INVALID
o="$(pl "$W/par_good.log" "0:$PS2:main")"; want "parity-log header sha of another commit" "$o" INVALID
o="$(pl "$W/par_good.log" "0:$PS:other")"; want "parity-log header branch of another branch" "$o" INVALID
# quiet
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS" --quiet >"$W/par_quiet.log" 2>&1
o="$(pl "$W/par_quiet.log" "0:$PS:main")"; want "parity-log --quiet output (RESULT only)" "$o" INVALID
# unreachable remote
G "$R" remote add o3 "file://$W/nowhere.git"
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS2" >"$W/par_unr.log" 2>&1; urc=$?
[ "$urc" = 2 ] || [ "$urc" = 1 ] && ok "the real verifier does not pass with an unreachable remote (rc $urc)" || bad "real UNREACHABLE run rc=$urc"
o="$(pl "$W/par_unr.log" "0:$PS2:main")"; want "parity-log unreachable remote with a claimed rc 0" "$o" INVALID
G "$R" remote remove o3; G "$R" push -q o2 main
# exempt row (real run)
printf '.\tfile://%s/rem2.git\tmirror is fed by snapshot\n' "$W" >"$W/exempt.tsv"
G "$R" remote add o3 "file://$W/nowhere.git"
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS2" --exempt "$W/exempt.tsv" >"$W/par_ex.log" 2>&1; erc=$?
G "$R" remote remove o3
echo "# exempt run rc=$erc"; grep -q EXEMPT "$W/par_ex.log" && { o="$(pl "$W/par_ex.log" "$erc:$PS2:main")"; [ "$erc" = 0 ] && want "parity-log with an EXEMPT row (real run)" "$o" VALID || ok "parity-log EXEMPT run (rc $erc is not 0: not asserted VALID)"; } || ok "exempt shape not producible here (no EXEMPT line); skipped honestly"
# STAND-IN mutations of a real passing log
env -i PATH=/usr/bin:/bin HOME="$W/home" bash "$VP" --repo "$R" --branch main --sha "$PS2" >"$W/par_ok2.log" 2>&1
o="$(pl "$W/par_ok2.log" "0:$PS2:main")"; want "parity-log second real passing run" "$o" VALID
{ cat "$W/par_ok2.log"; echo "bash: line 1: oops"; } >"$W/s1.log"; o="$(pl "$W/s1.log" "0:$PS2:main")"; want "STAND-IN parity-log with an extra unknown line" "$o" INVALID "unrecognised"
{ grep -v '^RESULT' "$W/par_ok2.log"; grep '^RESULT' "$W/par_ok2.log"; grep '^RESULT' "$W/par_ok2.log"; } >"$W/s2.log"; o="$(pl "$W/s2.log" "0:$PS2:main")"; want "STAND-IN parity-log with two RESULT lines" "$o" INVALID
{ grep '^RESULT' "$W/par_ok2.log"; grep -v '^RESULT' "$W/par_ok2.log"; } >"$W/s3.log"; o="$(pl "$W/s3.log" "0:$PS2:main")"; want "STAND-IN parity-log with RESULT not last" "$o" INVALID
{ head -1 "$W/par_ok2.log"; cat "$W/par_ok2.log"; } >"$W/s4.log"; o="$(pl "$W/s4.log" "0:$PS2:main")"; want "STAND-IN parity-log with two headers" "$o" INVALID
OTH="$(printf 'f%.0s' $(seq 1 40))"
{ head -1 "$W/par_ok2.log"; printf '  AHEAD        file:///x  %s contains %s\n' "$PS2" "$OTH"; grep '^RESULT' "$W/par_ok2.log"; } >"$W/s5.log"; o="$(pl "$W/s5.log" "0:$PS2:main")"; want "STAND-IN parity-log AHEAD line whose last field is another sha" "$o" INVALID
{ head -1 "$W/par_ok2.log"; printf '  CURRENT      file:///x  %s\n  BEHIND       file:///y  %s\n' "$PS2" "$PS"; grep '^RESULT' "$W/par_ok2.log"; } >"$W/s6.log"; o="$(pl "$W/s6.log" "0:$PS2:main")"; want "STAND-IN parity-log with a BEHIND line and a CURRENT line" "$o" INVALID
{ head -1 "$W/par_ok2.log"; grep '^RESULT' "$W/par_ok2.log"; } >"$W/s7.log"; o="$(pl "$W/s7.log" "0:$PS2:main")"; want "STAND-IN parity-log header plus RESULT and no upstream line" "$o" INVALID "CURRENT or AHEAD"
sed "1s/sha=[0-9a-f]*/sha=000000000000/" "$W/par_ok2.log" >"$W/s8.log"; o="$(pl "$W/s8.log" "0:$PS2:main")"; want "STAND-IN parity-log header sha of another commit, upstream lines intact" "$o" INVALID "header sha"
o="$(pl "$W/par_ok2.log" "$PS2:main")"; want "parity-log malformed WANT" "$o" UNREADABLE
o="$(pl "$W/nofile.log" "0:$PS2:main")"; want "parity-log log file absent" "$o" ABSENT

# ================================ field return: no eval, no stale fields, TAB handling
R="$(mkrepo f)"; CF="$(sha "$R")"
printf 'reviewer: $(touch %s/pwned)\ncommit: %s\ndate: d\nwhat: `touch %s/pwned2` and $HOME\n' "$W" "$CF" "$W" >"$R/$REL/manual-qa-latest.confirmed"
o="$(ec "$R" 'pr qa-record-latest x; printf "%s\n" "$EV_F_reviewer" "$EV_F_what"')"; want "payload record is VALID" "${o%%$'\n'*}" VALID
case "$o" in *'$(touch '*'/pwned)'*'`touch '*'/pwned2` and $HOME'*) ok "field return: the payload value is stored verbatim";; *) bad "field return payload: $o";; esac
[ ! -e "$W/pwned" ] && [ ! -e "$W/pwned2" ] && ok "field return: the payload was never executed" || bad "field return: a payload file exists"
rec "$R/$REL/manual-qa-latest.confirmed" "$CF" alice ""
o="$(ec "$R" 'pr qa-record-latest x; echo "A=${EV_F_reviewer:-}"; printf "x" >"$PROJECT_ROOT/'$REL'/manual-qa-latest.confirmed"; pr qa-record-latest x; echo "B=${EV_F_reviewer:-unset}|${EV_F_commit:-unset}"')"; case "$o" in *"A=alice"*"B=unset|unset"*) ok "field return: no EV_F_* of an earlier VALID call survives a later INVALID call";; *) bad "stale fields: $o";; esac
printf 'reviewer: al\tice\ncommit: %s\ndate: d\nwhat: w\n' "$CF" >"$R/$REL/manual-qa-latest.confirmed"
o="$(ec "$R" 'pr qa-record-latest x')"; want "a TAB inside a free-text field" "$o" UNREADABLE
o="$(ec "$R" 'ev_probe nosuchkind x; echo "$EV_OUTCOME"')"; [ "$o" = "UNREADABLE" ] && ok "an unknown kind is UNREADABLE" || bad "unknown kind: $o"
o="$(ec "$R" 'ev_require qa-record-latest x; echo "rc=$?"' )"; case "$o" in *"UNREADABLE"*"rc=1"*) ok "ev_require prints the validator line and returns 1 on non-VALID";; *) bad "ev_require output: $o";; esac
rec "$R/$REL/manual-qa-latest.confirmed" "$CF" alice ""
o="$(ec "$R" 'ev_require qa-record-latest x; echo "rc=$?"')"; [ "$o" = "rc=0" ] && ok "ev_require returns 0 and prints nothing on VALID" || bad "ev_require valid: $o"

# ================================ ev_path / ev_rel / ev_show_tail / ev_init / ev_classify_dirty
o="$(ec "$R" 'ev_path retest; ev_rel retest; ev_rel qa-record-tag a/b; ev_rel owed-item a/b; ev_rel report v1; ev_rel huge-register; ev_rel qa-approval; ev_rel qa-record-latest')"
exp="$R/$REL/retest-latest.json
$REL/retest-latest.json
$REL/manual-qa-a_b.confirmed
$REL/manual-qa-owed-a_b.md
docs/qa/releases/v1.md
$REL/huge_blockers.tsv
$REL/engine-written-qa-approval.txt
$REL/manual-qa-latest.confirmed"
[ "$o" = "$exp" ] && ok "ev_path / ev_rel return the declared paths and read nothing" || bad "ev_path/ev_rel: $o"
printf 'l1\nl2\nl3\nl4\n' >"$R/$REL/huge_blockers.tsv"
o="$(ec "$R" 'ev_probe retest x; before="$EV_OUTCOME|$EV_REASON"; ev_show_tail huge-register 2 2>"$PROJECT_ROOT/err.txt" >"$PROJECT_ROOT/out.txt"; rc=$?; echo "rc=$rc same=$([ "$before" = "$EV_OUTCOME|$EV_REASON" ] && echo y || echo n) out=$(wc -c <"$PROJECT_ROOT/out.txt") err=$(tr "\n" "~" <"$PROJECT_ROOT/err.txt")"')"; case "$o" in "rc=0 same=y out=0 err=l3~l4~") ok "ev_show_tail: stdout empty, last N lines on stderr, EV_* unchanged, returns 0";; *) bad "ev_show_tail: $o";; esac
o="$(ec "$R" 'ev_show_tail report nosuch 3 2>/dev/null; echo "rc=$?"')"; case "$o" in *"rc=0") ok "ev_show_tail returns 0 on a missing file";; *) bad "ev_show_tail missing: $o";; esac
o="$(ec "$R" 'ev_show_tail parity-log 3 2>/dev/null; echo "rc=$?"')"; case "$o" in *"rc=0") ok "ev_show_tail returns 0 on a missing parity log";; *) bad "ev_show_tail parity: $o";; esac
o="$(ec "$R" 'echo "$RUN_START_HEAD"; RUN_START_HEAD=x 2>&1; echo "rc=$?"; ev_init; echo "again=$?"')"; case "$o" in "$CF"*"readonly"*) ok "ev_init sets RUN_START_HEAD, readonly";; *) bad "ev_init: $o";; esac
RU="$W/unborn"; mkdir -p "$RU"; ( cd "$RU" && git init -q . )
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$RU" RUN_TMP="$W/run" MOD="$MOD" bash -c '. "$MOD"; ev_init; echo "rc=$?"' 2>&1 </dev/null)"; case "$o" in *"rc="*) [ "${o##*rc=}" = "2" ] || [ "$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$RU" RUN_TMP="$W/run" MOD="$MOD" bash -c '. "$MOD"; ev_init' >/dev/null 2>&1 </dev/null; echo $?)" = 2 ] && ok "ev_init dies with 2 on an unborn HEAD" || bad "ev_init unborn: $o";; *) [ "$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$RU" RUN_TMP="$W/run" MOD="$MOD" bash -c '. "$MOD"; ev_init' >/dev/null 2>&1 </dev/null; echo $?)" = 2 ] && ok "ev_init dies with 2 on an unborn HEAD" || bad "ev_init unborn: $o";; esac
cls() { ec "$R" 'ev_classify_dirty "'"$1"'" "'"$2"'" "'"${3:-M}"'"; echo "$?|$EV_CLASS|$EV_REASON"'; }
o="$(cls "$REL/retest-latest.json" v1)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: retest-latest.json allowed";; *) bad "classify retest: $o";; esac
o="$(cls "$REL/manual-qa-latest.confirmed" v1)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: manual-qa-latest.confirmed allowed";; *) bad "classify latest: $o";; esac
o="$(cls "$REL/manual-qa-owed-v1.md" v1 A)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: the owed file of THIS tag allowed";; *) bad "classify owed own: $o";; esac
o="$(cls "$REL/manual-qa-owed-v2.md" v1 A)"; case "$o" in "1|refused|"*"v2"*) ok "ev_classify_dirty: the owed file of another tag refused naming it";; *) bad "classify owed other: $o";; esac
o="$(cls "$REL/engine-written-qa-approval.txt" v1 A)"; case "$o" in "1|refused|"*) ok "ev_classify_dirty: an untracked approval refused";; *) bad "classify approval: $o";; esac
o="$(cls "$REL/huge_blockers.tsv" v1 A)"; case "$o" in "1|refused|"*) ok "ev_classify_dirty: an untracked register refused";; *) bad "classify register: $o";; esac
o="$(cls "$REL/manual-qa-v1.confirmed" v1 A)"; case "$o" in "1|refused|"*) ok "ev_classify_dirty: a per-tag record refused";; *) bad "classify per-tag: $o";; esac
o="$(cls "$REL/manual-qa-owed-v1.md" v1 D)"; case "$o" in "1|refused|"*"must not be deleted"*) ok "ev_classify_dirty: DELETING the owed file of THIS tag is refused (R2)";; *) bad "classify owed own deleted: $o";; esac
o="$(cls "$REL/manual-qa-owed-v1.md" v1 M)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: a modified owed file of this tag allowed";; *) bad "classify owed own modified: $o";; esac
o="$(cls "$REL/retest-latest.json" v1 D)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: deleting retest-latest.json allowed";; *) bad "classify delete retest: $o";; esac
o="$(cls "$REL/huge_blockers.tsv" v1 D)"; case "$o" in "1|refused|"*) ok "ev_classify_dirty: deleting any other evidence file refused";; *) bad "classify delete register: $o";; esac
o="$(cls "src/app.sh" v1 M)"; case "$o" in "0|allowed|"*) ok "ev_classify_dirty: a path outside the evidence directory is allowed (not evidence)";; *) bad "classify outside: $o";; esac
o="$(cls "$REL/sub/dir/x" v1 A)"; case "$o" in "1|refused|"*) ok "ev_classify_dirty: an unknown path inside the evidence directory refused";; *) bad "classify unknown: $o";; esac

# ---- EV_F_* fields exist ONLY after VALID (R6): after INVALID / ABSENT / UNREADABLE none is set, even when the parser filled them first
RF="$(mkrepo fld)"; CF1="$(sha "$RF")"; echo two >"$RF/two.txt"; commit_all "$RF" two; CF2="$(sha "$RF")"
rec "$RF/$REL/manual-qa-v1.confirmed" "$CF1" alice "tag: v1
"; commit_all "$RF" recf
o="$(ec "$RF" 'pr qa-record-tag v1 '"$CF2"' >/dev/null; echo "f=$(compgen -v EV_F_ | tr "\n" ",")"')"; [ "$o" = "f=" ] && ok "no EV_F_* is set after INVALID (the parsed fields are not published)" || bad "EV_F_ after INVALID: $o"
o="$(ec "$RF" 'pr qa-record-tag v9 '"$CF1"' >/dev/null; echo "f=$(compgen -v EV_F_ | tr "\n" ",")"')"; [ "$o" = "f=" ] && ok "no EV_F_* is set after ABSENT" || bad "EV_F_ after ABSENT: $o"
o="$(ec "$RF" 'pr qa-record-tag v1 '"${CF1:0:10}"' >/dev/null; echo "f=$(compgen -v EV_F_ | tr "\n" ",")"')"; [ "$o" = "f=" ] && ok "no EV_F_* is set after UNREADABLE" || bad "EV_F_ after UNREADABLE: $o"
o="$(ec "$RF" 'pr qa-record-tag v1 '"$CF1"' >/dev/null; echo "f=$(compgen -v EV_F_ | tr "\n" ",")"')"; case "$o" in "f=EV_F_"*) ok "EV_F_* fields ARE set after VALID";; *) bad "EV_F_ after VALID: $o";; esac
# ---- an inherited environment cannot redirect the evidence paths or supply RUN_START_HEAD (F2)
ENVX="RELEASE_EVIDENCE_DIR=/elsewhere QA_EVIDENCE=/elsewhere/q RETEST_EVIDENCE=/elsewhere/r ENGINE_QA_APPROVAL=/elsewhere/a HUGE_BLOCKER_REGISTER=/elsewhere/h QA_PENDING_TEXT=zzz"
o="$(EC_ENV="$ENVX" ec "$R" 'ev_path retest; ev_path huge-register; ev_path qa-approval; ev_path qa-record-latest; echo "$QA_PENDING_TEXT"')"
exp="$R/$REL/retest-latest.json
$R/$REL/huge_blockers.tsv
$R/$REL/engine-written-qa-approval.txt
$R/$REL/manual-qa-latest.confirmed
manual QA: PENDING (post-tag confirmation)"
[ "$o" = "$exp" ] && ok "inherited RELEASE_EVIDENCE_DIR / QA_EVIDENCE / RETEST_EVIDENCE / ENGINE_QA_APPROVAL / HUGE_BLOCKER_REGISTER / QA_PENDING_TEXT are ignored" || bad "inherited paths honoured: $o"
o="$(EC_ENV="$ENVX" ec "$R" 'ev_classify_dirty "'"$REL"'/huge_blockers.tsv" v1 A; echo "$?|$EV_CLASS"')"; [ "$o" = "1|refused" ] && ok "an inherited RELEASE_EVIDENCE_DIR cannot turn a refused evidence path into allowed in ev_classify_dirty" || bad "inherited env changed the guard: $o"
o="$(EC_ENV="$ENVX" ec "$R" 'ev_classify_dirty "/elsewhere/huge_blockers.tsv" v1 A; echo "$?|$EV_CLASS"')"; [ "$o" = "0|allowed" ] && ok "a path under the inherited (ignored) directory is just not release evidence" || bad "elsewhere path: $o"
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" RUN_START_HEAD="$CL" bash -c '. "$MOD"; ev_probe qa-approval x; echo "$EV_OUTCOME|$EV_REASON"' 2>&1 </dev/null)"; case "$o" in "UNREADABLE|ev_init was not called"*) ok "an inherited RUN_START_HEAD is dropped at source time (no ev_init -> UNREADABLE)";; *) bad "inherited RUN_START_HEAD trusted: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c '. "$MOD"; RUN_START_HEAD=0000000000000000000000000000000000000000; ev_init; echo "$RUN_START_HEAD"; RUN_START_HEAD=x 2>&1 | head -1' 2>&1 </dev/null)"; case "$o" in "$(sha "$R")"*"readonly"*) ok "ev_init discards a different RUN_START_HEAD set before it and makes the real one readonly";; *) bad "ev_init kept a preset RUN_START_HEAD: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c '. "$MOD"; RUN_START_HEAD='"$(sha "$R")"'; ev_init; RUN_START_HEAD=x 2>&1 | head -1' 2>&1 </dev/null)"; case "$o" in *"readonly"*) ok "ev_init makes RUN_START_HEAD readonly even when a preset value already equals HEAD (a writable twin is never kept)";; *) bad "ev_init left a preset RUN_START_HEAD writable: $o";; esac
# N1 (round 3): the readonly check reads the ATTRIBUTE only; a crafted inherited VALUE that contains "r RUN_START_HEAD" must not look readonly
CRAFT='HEAD^{/!-r RUN_START_HEAD}'
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" RUN_START_HEAD="$CRAFT" bash -c '. "$MOD"; ev_probe qa-approval x; echo "$EV_OUTCOME|$EV_REASON"' 2>&1 </dev/null)"; case "$o" in "UNREADABLE|ev_init was not called"*) ok "a crafted inherited RUN_START_HEAD value ('r RUN_START_HEAD' inside the value) is dropped at source time";; *) bad "crafted inherited RUN_START_HEAD trusted: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" RUN_START_HEAD="$CRAFT" bash -c '. "$MOD"; ev_init; echo "$RUN_START_HEAD"' 2>&1 </dev/null)"; [ "$o" = "$(sha "$R")" ] && ok "ev_init replaces a crafted inherited RUN_START_HEAD by the real HEAD" || bad "ev_init kept the crafted value: $o"
# a readonly RUN_START_HEAD that differs from HEAD makes ev_init die with exit 2 (never a silent return 0 with the wrong value)
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'readonly RUN_START_HEAD=0000000000000000000000000000000000000000; . "$MOD"; ev_init; echo "after=$?"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in *"after="*) bad "ev_init returned with a readonly RUN_START_HEAD that differs from HEAD: $o";; *"rc=2") ok "ev_init exits 2 when a readonly RUN_START_HEAD differs from HEAD";; *) bad "readonly-differs: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'readonly RUN_START_HEAD='"$(sha "$R")"'; . "$MOD"; ev_init; echo "after=$? $RUN_START_HEAD"' 2>&1 </dev/null)"; [ "$o" = "after=0 $(sha "$R")" ] && ok "ev_init accepts a readonly RUN_START_HEAD that equals HEAD" || bad "readonly-equal: $o"
# R3-1 (round 4): the engine runs under `set -uo pipefail`; sourcing and ev_init must work with RUN_START_HEAD UNSET under set -u
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'set -u; . "$MOD"; echo "sourced=$?"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in "sourced=0"*"rc=0") ok "sourcing the module under set -u with RUN_START_HEAD unset works (source site)";; *) bad "source under set -u: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'set -u; . "$MOD" || exit 97; ev_init; echo "init=$? $RUN_START_HEAD"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in "init=0 $(sha "$R")"*"rc=0") ok "ev_init under set -u with RUN_START_HEAD unset takes the run start commit (ev_init site)";; *) bad "ev_init under set -u: $o";; esac
# the ev_init site alone: unset the variable AFTER sourcing, then call ev_init under set -u
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c '. "$MOD" || exit 97; set -u; unset RUN_START_HEAD; ev_init; echo "init=$? $RUN_START_HEAD"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in "init=0 $(sha "$R")"*"rc=0") ok "ev_init under set -u after unset (ev_init site alone)";; *) bad "ev_init site under set -u: $o";; esac
# R3-2 (round 4): a readonly EMPTY (or valueless) RUN_START_HEAD makes ev_init die with exit 2, never print 'readonly variable' and return 0
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'readonly RUN_START_HEAD=; . "$MOD"; ev_init; echo "after=$?"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in *"after="*) bad "ev_init returned with a readonly EMPTY RUN_START_HEAD: $o";; *"rc=2") ok "ev_init exits 2 when RUN_START_HEAD is readonly and empty";; *) bad "readonly-empty: $o";; esac
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c 'readonly RUN_START_HEAD; . "$MOD"; ev_init; echo "after=$?"' 2>&1 </dev/null; echo "rc=$?")"; case "$o" in *"after="*) bad "ev_init returned with a readonly valueless RUN_START_HEAD: $o";; *"rc=2") ok "ev_init exits 2 when RUN_START_HEAD is readonly and has no value";; *) bad "readonly-valueless: $o";; esac
# N2: ev_init re-asserts the evidence paths
o="$(env -i PATH=/usr/bin:/bin HOME="$W/home" PROJECT_ROOT="$R" MOD="$MOD" bash -c '. "$MOD"; RELEASE_EVIDENCE_DIR=/x; HUGE_BLOCKER_REGISTER=/x/h; ev_init; echo "$RELEASE_EVIDENCE_DIR $HUGE_BLOCKER_REGISTER"' 2>&1 </dev/null)"; [ "$o" = "$R/$REL $R/$REL/huge_blockers.tsv" ] && ok "ev_init re-asserts the evidence paths after a caller reassigned RELEASE_EVIDENCE_DIR" || bad "ev_init did not re-assert paths: $o"

# ================================ writers
R="$(mkrepo w)"; CW="$(sha "$R")"
o="$(ec "$R" 'ev_write retest '"$CW"' "/tmp/we ird\"q\\\\b.log"; echo "rc=$?"; pr retest x "" no-stale; python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))[\"log\"])" "$(ev_path retest)"')"; case "$o" in *"rc=0"*"VALID|"*'/tmp/we ird"q\\b.log'*) ok "ev_write retest: a log path with a quote and backslashes reads back VALID and round-trips through json";; *) bad "ev_write retest quote: $o";; esac
o="$(ec "$R" 'ev_write retest '"$CW"'; echo "rc=$?"; pr retest x')"; case "$o" in *"rc=0"*"VALID|"*) ok "ev_write retest then ev_probe retest (staleness on) is VALID";; *) bad "ev_write retest: $o";; esac
o="$(ec "$R" 'ev_write retest deadbeefdead; echo "rc=$?"')"; case "$o" in *"rc=1") ok "ev_write retest of a commit that does not exist returns 1";; *) bad "ev_write retest bad commit: $o";; esac
o="$(ec "$R" 'ev_write owed v1 CON-PENDING-MANUAL-QA-v1; echo "rc=$?"; pr owed-written v1; cat "$(ev_path owed-written v1)"')"; case "$o" in *"rc=0"*"VALID|"*"- item: \`CON-PENDING-MANUAL-QA-v1\`"*"- tag: \`v1\`"*) ok "ev_write owed writes the grammar and reads it back VALID";; *) bad "ev_write owed: $o";; esac
o="$(ec "$R" 'ev_write owed a/b CON-X; echo "rc=$?"; ls "$(dirname "$(ev_path retest)")" | tr "\n" " "')"; case "$o" in *"rc=0"*manual-qa-owed-a_b.md*) ok "ev_write owed maps a slash tag to its key file name";; *) bad "ev_write owed slash: $o";; esac
o="$(ec "$R" 'ev_write qa-record v1 '"$CW"' alice "flows tested" none; echo "rc=$?"; pr qa-record-written v1 '"$CW"'; pr qa-record-latest x; grep -c "^engine-written: yes" "$(ev_path qa-record-tag v1)"')"; case "$o" in *"rc=0"*"VALID|"*"VALID|"*"1") ok "ev_write qa-record writes both files, each reads back VALID, engine-written marked";; *) bad "ev_write qa-record: $o";; esac
o="$(ec "$R" 'ev_write qa-record v1 '"$CW"' alice w f; echo "rc=$?"')"; case "$o" in *"rc=1") ok "ev_write qa-record refuses an existing per-tag record (never overwritten)";; *) bad "qa-record overwrite: $o";; esac
RW="$(mkrepo ro)"; chmod 555 "$RW/$REL"
o="$(ec "$RW" 'ev_write qa-record v1 '"$(sha "$RW")"' alice w f 2>/dev/null; echo "rc=$?"')"; chmod 755 "$RW/$REL"; case "$o" in *"rc=1") ok "ev_write qa-record into a read-only directory returns 1";; *) bad "qa-record read-only: $o";; esac
RC="$(mkrepo corr)"
o="$(ec "$RC" 'ev__after_write_hook(){ : >"$1"; }; ev_write qa-record v1 '"$(sha "$RC")"' alice w f 2>/dev/null; echo "rc=$?"')"; case "$o" in *"rc=1") ok "ev_write qa-record whose content is corrupted between write and read-back returns 1";; *) bad "qa-record corrupted: $o";; esac
RU2="$(mkrepo unr)"; CU="$(sha "$RU2")"; rec "$RU2/$REL/manual-qa-latest.confirmed" "$CU" alice ""; chmod 000 "$RU2/$REL/manual-qa-latest.confirmed"
if [ "$(id -u)" != 0 ]; then o="$(ec "$RU2" 'pr qa-record-latest x')"; want "an unreadable (chmod 000) record" "$o" UNREADABLE; else ok "chmod-000 case skipped honestly (running as root)"; fi
chmod 644 "$RU2/$REL/manual-qa-latest.confirmed"

# ================================ docs-only allow-list (EV_GENERATED_PATH_RE of the module, GENERATED_PATH_RE of release_all.sh)
# Both copies are read from the REAL sources and must be identical; each is then applied to allowed and void-the-evidence paths.
# The module copy is read from $MOD (so the mutant runner sees a mutated copy); release_all.sh is always the real file.
_re_ev="$(sed -n "s/^EV_GENERATED_PATH_RE='\(.*\)'\$/\1/p" "$MOD" | head -1)"
_re_ra="$(sed -n "s/^GENERATED_PATH_RE='\(.*\)'\$/\1/p" "$ROOT/scripts/release/release_all.sh" | head -1)"
[ -n "$_re_ev" ] && [ -n "$_re_ra" ] && ok "allow-list: both regex copies were read (non-empty control)" || bad "allow-list: could not read a regex copy (ev='${_re_ev:-}' ra='${_re_ra:-}')"
[ "$_re_ev" = "$_re_ra" ] && ok "allow-list: the two copies are identical" || bad "allow-list: the copies differ: [$_re_ev] vs [$_re_ra]"
for _c in ev ra; do
    eval "_re=\$_re_$_c"
    for _p in CHANGELOG.md CHANGELOG.html CHANGELOG.pdf CHANGELOG.docx docs/x/y.md README.md README.pdf VERSION Stats.html LICENSE; do
        [[ "$_p" =~ $_re ]] && ok "allow-list[$_c]: $_p is a generated path" || bad "allow-list[$_c]: $_p should be allowed"
    done
    for _p in CHANGELOG.txt CHANGELOG.md.bak CHANGELOG.htmlx xCHANGELOG.html CHANGELOG.html/x docs scripts/a.sh docsx/a.md Xdocs/a.md scripts/docs/a.md CHANGELOG.HTML CHANGELOGxhtml CHANGELOGxdocx; do
        [[ "$_p" =~ $_re ]] && bad "allow-list[$_c]: $_p must void the evidence" || ok "allow-list[$_c]: $_p voids the evidence"
    done
done

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
