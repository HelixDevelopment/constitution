#!/usr/bin/env bash
# history_secret_scan.sh -- read-only full-history secret scan of one repository
# across ALL its remotes, with control needles planted INSIDE the scanned
# mirror. Never writes to any remote.
#
# Status: PROVISIONAL (§11.4.290). Tested only with a fake gitleaks
# (tests/security/test_history_secret_scan.sh). A run with the real gitleaks
# binary is a separate LIVE-class check (§11.4.289) and is owed.
#
# Steps:
#   1. WORK=mktemp -d under $SCRATCH (required). `git clone --mirror` of the
#      first URL, then `git fetch` of every other URL into refs/fetched/r<n>/*
#      (all branches + tags of every forge in ONE object store).
#   2. Control needles (§11.4.201(7)(b), §11.4.273), written into the SAME bare
#      mirror under refs/fetched/needle/*, so they cross the same path, options
#      and ref set as the real history:
#        pos    a fabricated github-pat-shaped token added in one commit and
#               deleted in the next (history only)       -> MUST be found
#        merge  a fabricated token present ONLY in a merge commit's diff (an
#               evil merge), deleted in the next commit  -> MUST be found
#               (proves the merge-diff option -m is really applied)
#        neg    a plain text file                        -> MUST NOT be found
#        attr   a fabricated token in a path the mirror's info/attributes marks
#               -diff (history only)                      -> MUST be found
#               (proves --text is really applied)
#        tconv  a fabricated token in a path whose diff driver has a textconv
#               that prints nothing (history only)        -> MUST be found
#               (proves --no-textconv is really applied)
#      Needle values are random per run and never printed.
#      A shallow mirror (a remote is a shallow clone) is BLIND (exit 3): its
#      older history cannot be scanned.
#   3. ONE scan: gitleaks git --redact --config <explicit toml>
#      --log-opts="--all -m --text --no-textconv --no-color --no-ext-diff"
#      over the mirror. Every GITLEAKS_* variable is removed from the
#      environment and the configuration is passed explicitly (default rules,
#      `useDefault = true`), so an ambient GITLEAKS_CONFIG cannot swap the
#      rules (round 2, F6). GIT_DIFF_OPTS, GIT_EXTERNAL_DIFF and GIT_PAGER are
#      unset as well.
#      Round 2 additions (F2, F3): refs that point straight at a blob or a tree
#      (refs/replace/* included) are wrapped in synthetic commits under
#      refs/fetched/noncommit/*, and every commit message and annotated-tag
#      message is written as files of a synthetic commit under
#      refs/fetched/messages/* (the "git log -p" diff shows messages only in
#      the header and never shows a tag object; whether real gitleaks scans
#      messages is UNCONFIRMED). Two more needles prove it: msgc (token in a
#      commit message) and msgt (token in an annotated-tag message); a miss is
#      BLIND (exit 3). A colliding ref under noncommit/ or messages/ is exit 7.
#      The scanner's own console output (file paths, commits, rule ids) goes
#      to a file inside $WORK, never to this script's stdout or stderr.
#      Only gitleaks exit 0 (no leak) or 1 (leaks) is accepted, with a JSON
#      array report consistent with that exit; anything else is SCANNER-ERROR.
#   4. The needle results are read from that same report; any needle failing
#      is BLIND. Needle findings are then removed; the rest goes to $OUT as a
#      value-free TSV (rule, file:line, commit, entropy) to classify by hand.
#   5. Optional exact-match pass (--keys-file F, mode 600 or stricter): every
#      variable the file defines, value >= 12 chars and not a placeholder, is
#      searched in every blob of the mirror. Values go to the matcher on a
#      pipe, never argv; output is variable NAMES + blob counts only
#      ($OUT.keys.tsv). Controls: a needle value MUST be found, a random value
#      MUST NOT; else BLIND. Values that are not searched (shorter than 12
#      characters, or a placeholder) are never silent: a note names the
#      variables and counts them (names only, never values).
#      The blob ids reach `git cat-file --batch` from a file in $WORK, not a
#      pipe written before the answers are read (CON-423: with a
#      few thousand blobs both pipes filled and both processes waited for
#      ever). Every reply is checked against the requested id; a missing or
#      malformed reply is exit 7, never a count.
#      --exact-only (needs --keys-file) skips step 3 and the scanner
#      needle checks: no gitleaks binary is needed, nf is 0, and only the
#      exact-match controls guard the result.
#   Known limit: a value shorter than 12 characters is NOT searched (too many
#      chance matches). Such variables are listed by NAME with their count in
#      the "not searched" note on every run (0 included), so a skip is never
#      silent; check them by another means.
#   6. cleanup: safe_rm_rf "$WORK" (scripts/lib/safe_rm.sh).
# Replace refs (CON-425): a refs/replace/<id> entry makes git tools show
#   another object in place of <id>, so a secret blob or commit can be hidden
#   behind a clean one; `git clone --mirror` copies refs/replace/*. The script
#   exports GIT_NO_REPLACE_OBJECTS=1 right after the git-env scrub, so EVERY git
#   call it makes (clone, fetch, the needle plumbing, the matcher's cat-file,
#   and the scanner's own git, which inherits the environment) reads the stored
#   objects. Every replace ref of the mirror and of each fetched remote
#   (fetched into refs/fetched/r<n>/replace/*) is listed in $OUT.replace.tsv
#   (ref, object id, type; ids only) and counted as a finding (exit 1): a
#   replace ref in a scanned history is something to classify by hand.
# Caller git config (CON-438): the caller's CONFIG sources are cleared too, not
#   only the repository-locating variables. A config can move the scan to
#   another repository -- `[url "file://<decoy>"] insteadOf = file://<real>` in
#   GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM, GIT_CONFIG_PARAMETERS or
#   GIT_CONFIG_COUNT/KEY_n/VALUE_n made the clone read the decoy and the run
#   reported a clean verdict (exit 0, value counted 0 times) about a repository
#   it was never asked about; GIT_ATTR_SOURCE reached the scanner's git log as
#   well (all measured on git 2.53.0). The script clears GIT_CONFIG_PARAMETERS,
#   GIT_ATTR_SOURCE, every GIT_CONFIG_KEY_n/VALUE_n and GIT_CONFIG_COUNT, and
#   exports GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
#   GIT_CONFIG_NOSYSTEM=1. A URL that only resolves through the caller's own
#   url.*.insteadOf therefore fails loudly (exit 7), never silently.
# Fetched-ref collisions (CON-436): `clone --mirror` copies remote #1's refs
#   verbatim, so remote #1 can already hold a ref inside the namespace a later
#   forced fetch of remote #N writes into (refs/fetched/r<N>/...). Measured:
#   remote #1 named refs/fetched/r1/heads/x, remote #2 had a branch x, the
#   forced fetch overwrote the ref and the commit reachable only from it was
#   never scanned -- findings=0 with exit 0 while the token sat in that commit.
#   The script refuses an occupied target namespace (exit 7, naming the held
#   ref and the remote) and refuses the same way a mirror that already holds a
#   ref under the needle namespace refs/fetched/needle/. The same class is
#   behind the shallow refusal below.
# Shallow source (CON-437): a remote that is itself a shallow clone makes the
#   mirror shallow and `git log --all` stops at the shallow commits, so the
#   history before the graft is never scanned while the needles (fresh root
#   commits) are still found -- a silent clean verdict for history the scan
#   cannot see. A shallow mirror is BLIND (exit 3), never a partial scan
#   reported as clean.
# Git attributes (CON-453, CON-438 class): git applies diff attributes to
#   the scanner's `git log -p`, so a path marked -diff (or binary, or a diff
#   driver with binary=true or a textconv) hides its added lines. The caller's
#   core.attributesFile (any config level), $XDG_CONFIG_HOME/git/attributes,
#   GIT_CONFIG_PARAMETERS/COUNT and GIT_ATTR_SOURCE all reached this scan and
#   gave exit 0 with the secret missed (measured with gitleaks 8.30.1, git
#   2.53.0). --text and --no-textconv, last in the log options, cancel the
#   effect whatever the source; the attr and tconv needles prove it on every run.
# Refs straight at a blob or tree (CON-585): `git log --all` reads COMMITS, so a ref that points at a
#   blob or a tree, a tag of one, or a chain of tags ending at one is skipped by the scanner, and a
#   secret stored that way was never read (measured: 0 findings, exit 0). Every ref of the mirror
#   that does not peel to a commit (replace refs excepted) is wrapped in a synthetic commit under
#   refs/fetched/noncommit/<n> (a blob under __noncommit_ref__/<12 hex of sha1 of the ref name>, a tree
#   as it is), so the scan reads it; each such ref is listed in $OUT.noncommit.tsv (ref, object id,
#   type; ids only) and counted as a finding (exit 1), like a replace ref. Two control needles
#   (a ref at a blob, a ref at a tree) must be found, else BLIND (exit 3).
# Scanner: gitleaks from $GITLEAKS or PATH (a pinned, pre-installed v8
# binary). Nothing is downloaded at run time; without it the exit is 4.
# URLs carrying credentials (http(s) with user info, or user:password@) are
# refused.
#
# Usage: SCRATCH=/abs/dir history_secret_scan.sh [--keys-file F [--exact-only]] URL [URL...]
#        OUT=/path/report.tsv may be set (default $SCRATCH/history_secret_scan_<date>.tsv)
# Exit: 0 no finding; 1 findings to classify (scanner findings, exact-match
#       hits, or replace refs); 2 usage; 3 BLIND (a control
#       needle failed); 4 no scanner; 5 missing prerequisite (git, jq,
#       python3, safe_rm.sh); 6 SCANNER-ERROR (exit not 0/1, report missing,
#       unparseable or inconsistent); 7 git or internal error.
set -euo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CON-425: read the stored objects, never a refs/replace/* replacement, in every git call of this
# script and of the processes it starts (python3 matcher, scanner). Set AFTER the scrub above, which
# clears a caller's value. git honours any value; measured on git 2.53.0 it also wins over
# core.useReplaceRefs=true (in -c, in GIT_CONFIG_PARAMETERS and in the repository config).
export GIT_NO_REPLACE_OBJECTS=1
# CON-438: no caller CONFIG source reaches any git call either. The list above is the
# REPOSITORY-LOCATING class; this is the CONFIG-SOURCE class, a separate one on purpose. A caller
# config can move the scan to another repository: with `[url "file://<decoy>"] insteadOf =
# file://<real>` in GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM, GIT_CONFIG_PARAMETERS or
# GIT_CONFIG_COUNT/KEY_n/VALUE_n the clone read the decoy and the run reported a CLEAN verdict
# (exit 0, value counted 0 times) about a repository it was never asked about (measured, git
# 2.53.0). GIT_ATTR_SOURCE selects the attribute source the scanner's `git log -p` reads, so it is
# cleared too; the scan's own --text --no-textconv keep attributes from hiding content whatever the
# source. An empty config file and no system file mean: no caller config at all. A URL that only
# resolves through the caller's own url.*.insteadOf now fails loudly (exit 7), never silently.
unset GIT_CONFIG_PARAMETERS GIT_ATTR_SOURCE
for _ge_c in $(compgen -v GIT_CONFIG_KEY_ || true) $(compgen -v GIT_CONFIG_VALUE_ || true); do unset "$_ge_c"; done; unset _ge_c GIT_CONFIG_COUNT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
# Round 2 (F6, class "ambient scanner setting"): gitleaks reads GITLEAKS_CONFIG and GITLEAKS_CONFIG_TOML from
# its environment when it gets no --config, so an inherited allow-list could suppress real findings while the
# needles (which sit in paths and shapes a config rarely allow-lists) still fire. Every GITLEAKS_* variable is
# removed (the scanner binary comes from GITLEAKS, which is a different name and is read below), and the scan
# gets one explicit --config (the default rules, written into $WORK). Whether gitleaks reads other variables
# is UNCONFIRMED. Same class as CON-589 in scripts/gitleaks/gitleaks_run_scan.sh. GIT_DIFF_OPTS,
# GIT_EXTERNAL_DIFF and GIT_PAGER are removed like the other git settings.
unset GIT_DIFF_OPTS GIT_EXTERNAL_DIFF GIT_PAGER
for _ge_g in $(compgen -v GITLEAKS_ || true); do unset "$_ge_g"; done; unset _ge_g
trap 'echo "ERROR: unexpected failure at line $LINENO" >&2; exit 7' ERR
fail(){ local c=$1; shift; echo "$*" >&2; exit "$c"; }

KEYS=""; EXACT_ONLY=0; declare -a URLS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --keys-file) [ $# -ge 2 ] || fail 2 "usage: --keys-file needs a file"; KEYS=$2; shift ;;
    --exact-only) EXACT_ONLY=1 ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 0 ;;
    -*) fail 2 "usage: unknown option $1" ;;
    *) URLS+=("$1") ;;
  esac; shift
done
[ ${#URLS[@]} -ge 1 ] || fail 2 "usage: need at least one remote URL"
[ "$EXACT_ONLY" = 0 ] || [ -n "$KEYS" ] || fail 2 "usage: --exact-only needs --keys-file"
[ -n "${SCRATCH:-}" ] || fail 2 "usage: set SCRATCH to an absolute scratch directory"
case "$SCRATCH" in /*) ;; *) fail 2 "usage: SCRATCH must be absolute" ;; esac
[ -d "$SCRATCH" ] || fail 2 "usage: SCRATCH is not a directory: $SCRATCH"
for u in "${URLS[@]}"; do
  if [[ "$u" =~ ^[Hh][Tt][Tt][Pp][Ss]?://[^/]*@ ]] || [[ "$u" =~ ^[A-Za-z][A-Za-z0-9+.-]*://[^/@]*:[^/@]*@ ]]; then
    fail 2 "usage: refused a URL that carries credentials (the URL is not printed)"
  fi
done
if [ -n "$KEYS" ]; then
  [ -f "$KEYS" ] && [ -r "$KEYS" ] || fail 2 "usage: keys file not readable"
  perm=$(stat -c '%a' "$KEYS"); [ "${perm: -2}" = 00 ] || fail 2 "usage: keys file is readable by group/others ($perm)"
fi

for t in git jq python3 mktemp stat; do command -v "$t" >/dev/null 2>&1 || fail 5 "missing prerequisite: $t"; done
SELF_DIR=$(cd "$(dirname "$0")" && pwd)
SAFE_RM="${SAFE_RM:-$SELF_DIR/../lib/safe_rm.sh}"
[ -f "$SAFE_RM" ] && [ -r "$SAFE_RM" ] || fail 5 "missing prerequisite: safe_rm.sh ($SAFE_RM)"
# shellcheck source=../lib/safe_rm.sh
. "$SAFE_RM" || fail 5 "missing prerequisite: safe_rm.sh did not load"
declare -F safe_rm_rf >/dev/null || fail 5 "missing prerequisite: safe_rm_rf not defined by $SAFE_RM"

GL="${GITLEAKS:-$(command -v gitleaks || true)}"
[ "$EXACT_ONLY" = 1 ] || { [ -n "$GL" ] && [ -x "$GL" ]; } || fail 4 "no scanner: install a pinned gitleaks v8 binary on PATH or set GITLEAKS (nothing is downloaded at run time)"

WORK=$(mktemp -d "$SCRATCH/hss.XXXXXX") || fail 7 "mktemp failed"
# shellcheck disable=SC2154  # _rc is assigned inside the trap string
trap '_rc=$?; trap - ERR; safe_rm_rf "${WORK:?}" || echo "WARNING: cleanup refused for $WORK" >&2; exit $_rc' EXIT
OUT="${OUT:-$SCRATCH/history_secret_scan_$(date +%F).tsv}"
M="$WORK/m.git"

git clone -q --mirror "${URLS[0]}" "$M" 2>"$WORK/git.err" || fail 7 "git error: clone of remote #1 failed"
i=0
for u in "${URLS[@]:1}"; do
  i=$((i+1))
  # CON-436: `clone --mirror` copies remote #1's refs VERBATIM, so remote #1 can already hold a ref in
  # the very namespace this forced fetch writes into. Measured: remote #1 named
  # refs/fetched/r1/heads/x, remote #2 had a branch x, the forced fetch overwrote the ref, and the
  # commit reachable only from it was never scanned -- findings=0 with exit 0, a clean verdict, while
  # the token sat in that commit (every control needle found; the same remote #1 alone gave exit 1).
  # A forced fetch into an occupied namespace can only hide history, so it is refused, never run.
  held=$(git -C "$M" for-each-ref --format='%(refname)' "refs/fetched/r$i/" 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"
  [ -z "$held" ] || fail 7 "git error: the mirror already holds $(printf '%s\n' "$held" | wc -l) ref(s) under refs/fetched/r$i/ (first: $(printf '%s\n' "$held" | head -1)): the forced fetch of remote #$((i+1)) would overwrite them, and a commit reachable only from an overwritten ref would never be scanned"
  git -C "$M" fetch -q --no-tags "$u" "+refs/heads/*:refs/fetched/r$i/heads/*" "+refs/tags/*:refs/fetched/r$i/tags/*" "+refs/replace/*:refs/fetched/r$i/replace/*" 2>"$WORK/git.err" \
    || fail 7 "git error: fetch of remote #$((i+1)) failed"
done

# ---- shallow mirror (CON-453): refused --------------------------------------------------
# Cloning or fetching from a shallow repository (a real one, or one whose .git/shallow names a
# commit it fully holds) makes the mirror shallow, and git log then stops at the shallow commits:
# older history is never scanned, while the needles (fresh root commits) are still found. So a
# shallow mirror is BLIND, never a scan of part of the history reported as clean.
[ ! -e "$M/shallow" ] || fail 3 "BLIND: the mirror is shallow (a remote is a shallow clone): history before the shallow commits cannot be scanned"
# Grafts: the mirror has no info/grafts (clone never copies it) and GIT_GRAFT_FILE is scrubbed.

# ---- replace refs (CON-425): listed and counted, never followed -------------------------------
RPL="$OUT.replace.tsv"
git -C "$M" for-each-ref --format='%(refname)%09%(objectname)%09%(objecttype)' refs/replace/ refs/fetched/ >"$WORK/refs.tsv" 2>"$WORK/git.err" \
  || fail 7 "git error: listing refs of the mirror failed"
awk -F'\t' '$1 ~ /^refs\/replace\// || $1 ~ /^refs\/fetched\/r[0-9]+\/replace\//' "$WORK/refs.tsv" > "$RPL"
rh=$(wc -l < "$RPL")
echo "replace refs: $rh -> $RPL (each would show another object in place of the one named; this scan read the stored objects; classify each)"

# ---- control needles inside the mirror ---------------------------------------------------------
# CON-436, second collision site: the needle refs below are created with update-ref, so a mirror that
# already holds a ref under refs/fetched/needle/ (remote #1 can name anything) would have it
# overwritten -- the same hiding effect in the other direction. Refused for the same reason.
held=$(git -C "$M" for-each-ref --format='%(refname)' refs/fetched/needle/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"
[ -z "$held" ] || fail 7 "git error: the mirror already holds $(printf '%s\n' "$held" | wc -l) ref(s) under refs/fetched/needle/ (first: $(printf '%s\n' "$held" | head -1)): the control needles would overwrite them, and a commit reachable only from an overwritten ref would never be scanned"
held=$(git -C "$M" for-each-ref --format='%(refname)' refs/fetched/messages/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"
[ -z "$held" ] || fail 7 "git error: the mirror already holds $(printf '%s\n' "$held" | wc -l) ref(s) under refs/fetched/messages/ (first: $(printf '%s\n' "$held" | head -1)): the message commit would overwrite them, and a commit reachable only from an overwritten ref would never be scanned"
held=$(git -C "$M" for-each-ref --format='%(refname)' refs/fetched/noncommit/ 2>"$WORK/git.err") || fail 7 "git error: listing refs of the mirror failed"
[ -z "$held" ] || fail 7 "git error: the mirror already holds $(printf '%s\n' "$held" | wc -l) ref(s) under refs/fetched/noncommit/ (first: $(printf '%s\n' "$held" | head -1)): the wrapper commits would overwrite them, and a commit reachable only from an overwritten ref would never be scanned"
export GIT_AUTHOR_NAME=hss-needle GIT_AUTHOR_EMAIL=needle@invalid GIT_COMMITTER_NAME=hss-needle GIT_COMMITTER_EMAIL=needle@invalid
export GIT_AUTHOR_DATE='2000-01-01T00:00:00Z' GIT_COMMITTER_DATE='2000-01-01T00:00:00Z'
rnd(){ python3 -I -c 'import secrets,string,sys;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(int(sys.argv[1]))))' "$1"; }
POS="ghp_$(rnd 36)"; MRG="ghp_$(rnd 36)"; NEGV="hss$(rnd 37)"; ATR="ghp_$(rnd 36)"; TCV="ghp_$(rnd 36)"
blob(){ printf '%s\n' "$1" | git -C "$M" hash-object -w --stdin; }
# ntree NAME=BLOB... -> a tree with the files under __hss_needle__/
ntree(){
  local sub e
  sub=$(for e in "$@"; do printf '100644 blob %s\t%s\n' "${e#*=}" "${e%%=*}"; done | git -C "$M" mktree)
  printf '040000 tree %s\t__hss_needle__\n' "$sub" | git -C "$M" mktree
}
EMPTY=$(git -C "$M" mktree </dev/null)
commit(){ local t=$1; shift; git -C "$M" commit-tree "$t" "$@" -m hss-needle; }
B_POS=$(blob "T=$POS"); B_MRG=$(blob "T=$MRG"); B_NEG=$(blob "hss negative control, nothing secret: plain text"); B_BASE=$(blob base); B_A=$(blob a); B_B=$(blob b)
p1=$(commit "$(ntree pos.env="$B_POS")"); p2=$(commit "$EMPTY" -p "$p1")
git -C "$M" update-ref refs/fetched/needle/pos "$p2"
git -C "$M" update-ref refs/fetched/needle/neg "$(commit "$(ntree neg.txt="$B_NEG")")"
# attribute needles: hidden by the mirror's own attributes and diff driver unless the scan
# passes --text (attr) and --no-textconv (tconv); the textconv command `true` prints nothing
mkdir -p "$M/info"
printf '%s\n' '__hss_needle__/attr.env -diff' '__hss_needle__/tconv.env diff=hssneedle' >> "$M/info/attributes"
git -C "$M" config diff.hssneedle.textconv true
B_ATR=$(blob "T=$ATR"); B_TCV=$(blob "T=$TCV")
a1=$(commit "$(ntree attr.env="$B_ATR" tconv.env="$B_TCV")"); a2=$(commit "$EMPTY" -p "$a1")
git -C "$M" update-ref refs/fetched/needle/attr "$a2"
x=$(commit "$(ntree base.txt="$B_BASE")")
y1=$(commit "$(ntree base.txt="$B_BASE" a.txt="$B_A")" -p "$x")
y2=$(commit "$(ntree base.txt="$B_BASE" b.txt="$B_B")" -p "$x")
mm=$(commit "$(ntree base.txt="$B_BASE" a.txt="$B_A" b.txt="$B_B" merge.env="$B_MRG")" -p "$y1" -p "$y2")
# non-commit needles (CON-585): a ref straight at a blob and a ref straight at a tree, both holding a token
NCB="ghp_$(rnd 36)"; NCT="ghp_$(rnd 36)"
git -C "$M" update-ref refs/fetched/needle/ncblob "$(blob "T=$NCB")"
git -C "$M" update-ref refs/fetched/needle/nctree "$(ntree nctree.env="$(blob "T=$NCT")")"
# message needles (F3): a token only in a commit message, a token only in an annotated tag message
MSGC="ghp_$(rnd 36)"; MSGT="ghp_$(rnd 36)"
git -C "$M" update-ref refs/fetched/needle/msgc "$(git -C "$M" commit-tree "$EMPTY" -m "T=$MSGC")"
MSGH="ghp_$(rnd 36)"
git -C "$M" update-ref refs/fetched/needle/msgh "$(git -C "$M" cat-file commit "$(git -C "$M" commit-tree "$EMPTY" -m hss-hdr)" | awk -v t="$MSGH" '{print} /^committer /&&!d{print "hsshdr " t; d=1}' | git -C "$M" hash-object -t commit -w --stdin)"
git -C "$M" update-ref refs/fetched/needle/msgt "$(printf 'object %s\ntype commit\ntag hssneedle\ntagger hss <n@invalid> 946684800 +0000\n\nT=%s\n' "$p2" "$MSGT" | git -C "$M" hash-object -t tag -w --stdin)"
git -C "$M" update-ref refs/fetched/needle/merge "$(commit "$(ntree base.txt="$B_BASE" a.txt="$B_A" b.txt="$B_B")" -p "$mm")"

# ---- refs straight at a blob or a tree (CON-585): wrapped in a commit, listed, counted ----------
NCR="$OUT.noncommit.tsv"; : > "$NCR"
git -C "$M" for-each-ref --format='%(refname)' >"$WORK/allrefs.txt" 2>"$WORK/git.err" || fail 7 "git error: listing refs of the mirror failed"
ncn=0
while IFS= read -r ref; do
  # Round 2 (F2): replace refs are NOT skipped any more: a replacement commit is reached through --all, but a
  # replacement blob or tree (a replace ref whose target does not peel to a commit) was never read.
  case "$ref" in refs/fetched/noncommit/*|refs/fetched/messages/*) continue ;; esac
  if git -C "$M" rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1; then continue; fi
  nty=$(git -C "$M" cat-file -t "$ref^{}" 2>"$WORK/git.err") || fail 7 "git error: cannot peel $ref"
  nid=$(git -C "$M" rev-parse "$ref^{}" 2>"$WORK/git.err") || fail 7 "git error: cannot peel $ref"
  case "$nty" in
    blob) nh=$(printf '%s' "$ref" | sha1sum | cut -c1-12)
          nsub=$(printf '100644 blob %s\t%s\n' "$nid" "$nh" | git -C "$M" mktree)
          ntr=$(printf '040000 tree %s\t__noncommit_ref__\n' "$nsub" | git -C "$M" mktree) ;;
    tree) ntr=$nid ;;
    *) fail 7 "git error: $ref peels to a $nty, neither a commit, a tree nor a blob" ;;
  esac
  ncn=$((ncn+1))
  git -C "$M" update-ref "refs/fetched/noncommit/$ncn" "$(commit "$ntr")"
  case "$ref" in refs/fetched/needle/*) ;; *) printf '%s\t%s\t%s\n' "$ref" "$nid" "$nty" >> "$NCR" ;; esac
done < "$WORK/allrefs.txt"
nch=$(wc -l < "$NCR")

# ---- commit messages and annotated-tag messages (F3) -------------------------------------------
# `git log -p` prints no tag object and a message is no diff line; whether gitleaks scans commit messages is
# UNCONFIRMED. So the messages are written into two files of a synthetic commit (refs/fetched/messages/1) the
# scan reads like any other added lines: __messages__/commits.txt (every commit message of every ref) and
# __messages__/tags.txt (every tag object, chains included). The needles go through the same function into
# __hss_needle__/msgc.txt and msgt.txt and must be found, else BLIND.
TAGCHAIN_MAX=1000
msgdump(){ # OUTC OUTT REFLISTFILE REV-ARGS... : RAW commit objects of REV-ARGS (every header and the message), tag objects behind the refs in REFLISTFILE
  # Round 3 (R2-1, R2-2): `git log %B` showed the message body only (author, committer, extra headers and mergetag
  # headers were not read), and a tag chain deeper than 100 was cut silently. The commit objects are read raw
  # (`git cat-file --batch`), every listed object must be a commit and the counts must match, git may write nothing to
  # stderr, and a tag chain past TAGCHAIN_MAX is BLIND (exit 3), never clean.
  local oc=$1 ot=$2 rl=$3 t o d n; shift 3
  git -C "$M" rev-list "$@" >"$WORK/revs.lst" 2>"$WORK/git.err" || fail 7 "git error: listing commits failed"
  n=$(wc -l < "$WORK/revs.lst")
  git -C "$M" cat-file --batch-check='%(objecttype)' <"$WORK/revs.lst" >"$WORK/types.lst" 2>>"$WORK/git.err" || fail 7 "git error: typing the listed commits failed"
  [ "$(wc -l < "$WORK/types.lst")" = "$n" ] && [ "$(grep -c -x commit "$WORK/types.lst" || true)" = "$n" ] || fail 7 "git error: a listed object is missing or is not a commit"
  git -C "$M" cat-file --batch <"$WORK/revs.lst" >"$oc" 2>>"$WORK/git.err" || fail 7 "git error: reading commit objects failed"
  [ ! -s "$WORK/git.err" ] || fail 7 "git error: git wrote to stderr while reading commit objects"
  : > "$ot"
  while read -r t o _; do
    [ "$t" = tag ] || continue
    d=0
    while [ "$t" = tag ]; do
      [ "$d" -lt "$TAGCHAIN_MAX" ] || fail 3 "BLIND: a tag chain is longer than $TAGCHAIN_MAX: the inner tag messages cannot be read in full"
      git -C "$M" cat-file -p "$o" >>"$ot" 2>"$WORK/git.err" || fail 7 "git error: cannot read tag object $o"
      o=$(git -C "$M" cat-file -p "$o" | sed -n 's/^object //p;/^$/q' | head -1)
      [ -n "$o" ] || fail 7 "git error: a tag object names no target"
      t=$(git -C "$M" cat-file -t "$o" 2>"$WORK/git.err") || fail 7 "git error: cannot type $o"
      d=$((d+1))
    done
  done < "$rl"
}
git -C "$M" for-each-ref --format='%(objecttype) %(objectname) %(refname)' >"$WORK/refs3.txt" 2>"$WORK/git.err" || fail 7 "git error: listing refs of the mirror failed"
grep -v -e ' refs/fetched/needle/' -e ' refs/fetched/noncommit/' -e ' refs/fetched/messages/' "$WORK/refs3.txt" > "$WORK/refs_real.txt" || true
grep -e ' refs/fetched/needle/msgt$' "$WORK/refs3.txt" > "$WORK/refs_needle.txt" || true
msgdump "$WORK/msg_c.txt" "$WORK/msg_t.txt" "$WORK/refs_real.txt" --exclude='refs/fetched/needle/*' --exclude='refs/fetched/noncommit/*' --exclude='refs/fetched/messages/*' --all
msgdump "$WORK/msgn_c.txt" "$WORK/msgn_t.txt" "$WORK/refs_needle.txt" -1 refs/fetched/needle/msgc
: > "$WORK/refs_none.txt"
msgdump "$WORK/msgn_h.txt" "$WORK/msgn_ht.txt" "$WORK/refs_none.txt" -1 refs/fetched/needle/msgh
git -C "$M" update-ref refs/fetched/messages/1 "$(commit "$(printf '040000 tree %s\t__messages__\n' "$(printf '100644 blob %s\tcommits.txt\n100644 blob %s\ttags.txt\n' "$(git -C "$M" hash-object -w --stdin < "$WORK/msg_c.txt")" "$(git -C "$M" hash-object -w --stdin < "$WORK/msg_t.txt")" | git -C "$M" mktree)" | git -C "$M" mktree)")"
git -C "$M" update-ref refs/fetched/needle/msgfiles "$(commit "$(ntree msgc.txt="$(git -C "$M" hash-object -w --stdin < "$WORK/msgn_c.txt")" msgt.txt="$(git -C "$M" hash-object -w --stdin < "$WORK/msgn_t.txt")" msgh.txt="$(git -C "$M" hash-object -w --stdin < "$WORK/msgn_h.txt")")")"
NCF="__noncommit_ref__/$(printf '%s' refs/fetched/needle/ncblob | sha1sum | cut -c1-12)"
echo "non-commit refs: $nch -> $NCR (each points straight at a blob or a tree; wrapped in a commit so this scan read it; classify each)"

# ---- the one scan -----------------------------------------------------------------------------
nf=0
if [ "$EXACT_ONLY" = 1 ]; then
  echo "scanner not run (--exact-only): only the exact-match controls guard this run"
else
REP="$WORK/scan.json"
# one explicit configuration (F6): the default rules, written here, so no inherited or project file decides
printf '[extend]\nuseDefault = true\n' > "$WORK/hss_gitleaks.toml"
grc=0; "$GL" git --config "$WORK/hss_gitleaks.toml" --redact --no-banner --log-opts="--all -m --text --no-textconv --no-color --no-ext-diff" -f json -r "$REP" "$M" >"$WORK/gl.out" 2>&1 || grc=$?
case "$grc" in 0|1) ;; *) fail 6 "SCANNER-ERROR: gitleaks exited $grc" ;; esac
[ -s "$REP" ] || fail 6 "SCANNER-ERROR: no report written"
len=$(jq -e 'if type=="array" then length else error("not an array") end' "$REP" 2>/dev/null) || fail 6 "SCANNER-ERROR: report is not a JSON array"
if { [ "$grc" = 0 ] && [ "$len" -gt 0 ]; } || { [ "$grc" = 1 ] && [ "$len" -eq 0 ]; }; then
  fail 6 "SCANNER-ERROR: exit $grc inconsistent with $len findings"
fi
npos=$(jq '[.[]|select(.File=="__hss_needle__/pos.env")]|length' "$REP")
nmrg=$(jq '[.[]|select(.File=="__hss_needle__/merge.env")]|length' "$REP")
nneg=$(jq '[.[]|select(.File=="__hss_needle__/neg.txt")]|length' "$REP")
natr=$(jq '[.[]|select(.File=="__hss_needle__/attr.env")]|length' "$REP")
ntcv=$(jq '[.[]|select(.File=="__hss_needle__/tconv.env")]|length' "$REP")
[ "$npos" -ge 1 ] || fail 3 "BLIND: the history needle was not found (the scan did not see deleted history)"
[ "$nmrg" -ge 1 ] || fail 3 "BLIND: the merge-only needle was not found (merge diffs were not scanned)"
[ "$nneg" -eq 0 ] || fail 3 "BLIND: the negative needle was flagged (the scanner flags everything)"
[ "$natr" -ge 1 ] || fail 3 "BLIND: the -diff attribute needle was not found (git attributes hide content from this scan)"
nncb=$(jq --arg f "$NCF" '[.[]|select(.File==$f)]|length' "$REP")
nnct=$(jq '[.[]|select(.File=="__hss_needle__/nctree.env")]|length' "$REP")
[ "$nncb" -ge 1 ] || fail 3 "BLIND: the non-commit blob needle was not found (a ref straight at a blob is not read by this scan)"
[ "$nnct" -ge 1 ] || fail 3 "BLIND: the non-commit tree needle was not found (a ref straight at a tree is not read by this scan)"
[ "$ntcv" -ge 1 ] || fail 3 "BLIND: the textconv needle was not found (a diff driver textconv hides content from this scan)"
nmsc=$(jq '[.[]|select(.File=="__hss_needle__/msgc.txt")]|length' "$REP")
nmst=$(jq '[.[]|select(.File=="__hss_needle__/msgt.txt")]|length' "$REP")
[ "$nmsc" -ge 1 ] || fail 3 "BLIND: the commit-message needle was not found (commit messages are not read by this scan)"
[ "$nmst" -ge 1 ] || fail 3 "BLIND: the tag-message needle was not found (annotated tag messages are not read by this scan)"
nmsh=$(jq '[.[]|select(.File=="__hss_needle__/msgh.txt")]|length' "$REP")
[ "$nmsh" -ge 1 ] || fail 3 "BLIND: the commit-header needle was not found (extra commit headers are not read by this scan)"
jq -r --arg f "$NCF" '.[]|select((.File|startswith("__hss_needle__/")|not) and .File != $f)|[.RuleID,"\(.File):\(.StartLine)",(.Commit//""|.[0:12]),(.Entropy|tostring)]|@tsv' "$REP" | sort -u > "$OUT"
nf=$(wc -l < "$OUT")
echo "needles: history=$npos merge=$nmrg negative=$nneg attr=$natr textconv=$ntcv noncommit-blob=$nncb noncommit-tree=$nnct commit-message=$nmsc commit-header=$nmsh tag-message=$nmst (control OK)"
echo "findings=$nf -> $OUT (classify each: fixture vs real)"
fi

# ---- optional exact-match pass ----------------------------------------------------------------
kh=0
if [ -n "$KEYS" ]; then
  KOUT="$OUT.keys.tsv"
  # NAME\0VALUE\0 pairs on a pipe (printf builtin); the two controls first.
  if ! { printf '%s\0%s\0%s\0%s\0' __HSS_CONTROL_PRESENT__ "$POS" __HSS_CONTROL_ABSENT__ "$NEGV"
         env -i KF="$KEYS" bash --noprofile --norc -c '
           before=$(compgen -v | sort); set +u; . "$KF" >/dev/null 2>&1
           for n in $(comm -13 <(echo "$before") <(compgen -v | sort)); do
             case "$n" in before|n|BASH_*|_|PIPESTATUS|FUNCNAME|LINENO|RANDOM|SECONDS|SRANDOM|EPOCH*|COLUMNS|LINES) continue ;; esac
             printf "%s\0%s\0" "$n" "${!n}"
           done'
       } | python3 -I -c '
import subprocess, sys
raw = sys.stdin.buffer.read().split(b"\0")
pairs = [(raw[i].decode(), raw[i + 1]) for i in range(0, len(raw) - 1, 2)]
bad = (b"YOUR", b"CHANGE", b"placeholder", b"xxxx")
vals, short, place = [], [], []
for n, v in pairs:
    if n.startswith("__HSS_CONTROL_"):
        vals.append((n, v))
    elif len(v) < 12:
        short.append(n)
    elif any(b in v for b in bad):
        place.append(n)
    else:
        vals.append((n, v))
cnt = {n: 0 for n, _ in vals}
ids = subprocess.run(["git", "-C", sys.argv[1], "cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)"],
                     capture_output=True, check=True).stdout.split(b"\n")
blobs = [l.split()[0] for l in ids if l.endswith(b" blob")]
# The requests come from a regular file, never from a pipe this process
# writes before it reads the answers: git reads requests while we read
# answers, so neither side can block the other (CON-423).
with open(sys.argv[2], "wb") as f:
    f.write(b"".join(b + b"\n" for b in blobs))
def bad_reply(p):
    sys.stderr.write("exact-match: unexpected reply from git cat-file --batch\n")
    p.kill(); p.wait(); sys.exit(7)
with open(sys.argv[2], "rb") as req:
    p = subprocess.Popen(["git", "-C", sys.argv[1], "cat-file", "--batch"], stdin=req, stdout=subprocess.PIPE)
for b in blobs:
    hdr = p.stdout.readline().split()
    if len(hdr) != 3 or hdr[0] != b or hdr[1] != b"blob" or not hdr[2].isdigit():
        bad_reply(p)
    size = int(hdr[2]); data = p.stdout.read(size)
    if len(data) != size or p.stdout.read(1) != b"\n":
        bad_reply(p)
    for n, v in vals:
        if v in data:
            cnt[n] += 1
if p.stdout.read(1) != b"" or p.wait() != 0:
    sys.exit(7)
for n in cnt:
    print("%s\t%d" % (n, cnt[n]))
print("__HSS_SKIP_SHORT__\t%d\t%s" % (len(short), ",".join(short)))
print("__HSS_SKIP_PLACE__\t%d\t%s" % (len(place), ",".join(place)))' "$M" "$WORK/blob_ids" > "$WORK/keys.tsv"; then
    fail 7 "git error: exact-match pass failed"
  fi
  [ "$(awk -F'\t' '$1=="__HSS_CONTROL_PRESENT__"{print $2}' "$WORK/keys.tsv")" -ge 1 ] || fail 3 "BLIND: exact-match control value was not found"
  [ "$(awk -F'\t' '$1=="__HSS_CONTROL_ABSENT__"{print $2}' "$WORK/keys.tsv")" -eq 0 ] || fail 3 "BLIND: exact-match negative control was found"
  grep -v '^__HSS_' "$WORK/keys.tsv" > "$KOUT" || true
  kh=$(awk -F'\t' '$2>0' "$KOUT" | wc -l)
  echo "exact-match: $(wc -l < "$KOUT") variables searched, $kh found in a blob -> $KOUT (names + counts only)"
  ss=$(awk -F'\t' '$1=="__HSS_SKIP_SHORT__"{print $2" shorter than 12 characters ("$3")"}' "$WORK/keys.tsv")
  sp=$(awk -F'\t' '$1=="__HSS_SKIP_PLACE__"{print $2" placeholder ("$3")"}' "$WORK/keys.tsv")
  echo "exact-match note: not searched: $ss, $sp"
fi
if [ "$nf" -gt 0 ] || [ "$kh" -gt 0 ] || [ "$rh" -gt 0 ] || [ "$nch" -gt 0 ]; then exit 1; fi
exit 0
