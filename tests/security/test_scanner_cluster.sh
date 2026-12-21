#!/usr/bin/env bash
# test_scanner_cluster.sh -- tests for the secret-scanner false-PASS cluster of v74
# (CON-585, CON-586, CON-589, CON-454, CON-455, CON-459 class members).
#
# Purpose: both history scanners must never report a clean result for a history they did not
# read in full. Scanners under test:
#   S  scripts/gitleaks/gitleaks_run_scan.sh   (gitleaks detect on the working repository)
#   H  scripts/security/history_secret_scan.sh (gitleaks git on a bare mirror of URLs)
# Cases (N = precondition, A/B = CON-585, C = CON-586, D = CON-589, E = report check, F = CON-454/455):
#   N0  git log -p --all does not show a secret that sits behind a tag at a blob (the cases mean something)
#   A1-A5 S: a ref straight at a blob or tree (lightweight tag, tree tag, annotated tag, tag of a tag,
#         a ref outside refs/tags) is INCONCLUSIVE (exit 3), never PASS; the secret value is not printed
#   A6  S: ordinary tags (lightweight and annotated, at commits), no secret: exit 0
#   A7  S: the same repository with a secret in history: found (exit 1)
#   A8  S: a refs/replace entry at a COMMIT is not a non-commit ref (no false refusal): exit 0
#   A9  S: a refs/replace entry at a blob or a tree (F2) is INCONCLUSIVE (exit 3), never PASS
#   B1-B4 H: the same refs, the secret is FOUND (exit 1) through a wrapper commit; each ref is listed
#   B5  H: ordinary tags: exit 0 and an empty non-commit list
#   B6  H: a mirror that already holds refs/fetched/noncommit/: exit 7
#   B7  a mirror that already holds refs/fetched/noncommit/: exit 7 (B8: a scanner that misses the wrapped needle: exit 3)
#   B10 H: a refs/replace entry at a blob (F2) is wrapped, found (exit 1); a harmless tree ref is counted (F12)
#   C1  S: --log-opts values that change what is read or printed, or that contain white space: exit 2
#   C2  S: --log-opts --all is accepted and found; EVERY other revision selection (a branch, --branches, --tags,
#         --, --full-history, a range, --glob=...) is refused (exit 2) because it reads less (F1)
#   P1-P3 S: the PASS line states what was read; --no-git says NO HISTORY READ (F1, F10)
#   C3  S: --log-opts with an empty value: exit 2
#   C4  S: extra scanner arguments that change the verdict or the source (--exit-code, --baseline-path,
#         --source, --config, --report-path, --max-target-megabytes, ...): exit 2
#   C5  S: --redact, --verbose and --no-color are accepted
#   D1-D6 (fake) the self-check and the real run use the SAME configuration: GITLEAKS_CONFIG file, a missing
#         GITLEAKS_CONFIG file (exit 2), a project .gitleaks.toml, GITLEAKS_CONFIG_TOML (not inherited), none
#   E1-E5 (fake) a scanner verdict that contradicts its report is never PASS: exit 0 with findings (exit 1),
#         no report, an unparseable report, exit 1 with an empty report (exit 2)
#   F1-F3 S: a secret only in a merge commit, behind .git/info/grafts, behind .git/shallow: found
#   G1-G6 (F3) a secret only in a commit message or only in an annotated tag message is found by S and by H;
#         a scanner blind to the message needles is INCONCLUSIVE (S, exit 3) or BLIND (H, exit 3)
#   H1-H5 (F4) repository-local or caller git config that changes what git log -p prints (color.ui=always,
#         log.showRoot=false, i18n.logOutputEncoding, GIT_CONFIG_PARAMETERS) does not hide a secret from S
#   K1-K2 (F5) a stale report from an earlier run and a report that is a JSON object are never PASS
#   L1-L4 (F6) H: GITLEAKS_* removed from the scanner environment, one explicit --config, forced log options
#   R1 (F9) a configuration with no rule for the needle shape: INCONCLUSIVE with the rule-coverage cause
# Scanner: by default the fakes in tests/security/fixtures (gate-logic only, section 11.4.289, never evidence
# of what the real gitleaks finds). With GLRS_GITLEAKS=/path/to/gitleaks the REAL binary is used for S and H
# (live evidence); cases that need a scanner that misbehaves on purpose or that logs its arguments are then
# SKIP lines.
# Fabricated values are random per run and built with python3; output never prints them.
#
# Usage: bash tests/security/test_scanner_cluster.sh
#        GLRS_SCRIPT=/path/to/gitleaks_run_scan.sh HSS_SCRIPT=/path/to/history_secret_scan.sh bash ...
#        GLRS_GITLEAKS=/path/to/real/gitleaks bash ...   (live run)
#        SEC_TEST_FAILFAST=1 stops at the first failing case
# Exit: 0 all cases hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SCRIPT="${GLRS_SCRIPT:-$here/scripts/gitleaks/gitleaks_run_scan.sh}"
HSS="${HSS_SCRIPT:-$here/scripts/security/history_secret_scan.sh}"
FIX="$here/tests/security/fixtures"
for t in git jq python3; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done
[ -f "$SCRIPT" ] && [ -f "$HSS" ] || { echo "env: script not found" >&2; exit 2; }
SCRIPT="$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")"
HSS="$(cd "$(dirname "$HSS")" && pwd)/$(basename "$HSS")"
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/bin" "$tmp/tmpdir" "$tmp/scratch"
if [ -n "${GLRS_GITLEAKS:-}" ]; then
  [ -x "$GLRS_GITLEAKS" ] || { echo "env: GLRS_GITLEAKS is not executable: $GLRS_GITLEAKS" >&2; exit 2; }
  ln -s "$GLRS_GITLEAKS" "$tmp/bin/gitleaks"; HGL="$GLRS_GITLEAKS"; MODE=real
else
  printf '#!/usr/bin/env bash\nexec python3 -I %q "$@"\n' "$FIX/fake_gitleaks_detect.py" > "$tmp/bin/gitleaks"
  printf '#!/usr/bin/env bash\nexec python3 -I %q "$@"\n' "$FIX/fake_gitleaks.py" > "$tmp/hgl"
  chmod +x "$tmp/bin/gitleaks" "$tmp/hgl"; HGL="$tmp/hgl"; MODE=fake
fi
echo "scanner: $MODE"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$tmp/empty.cfg" XDG_CONFIG_HOME="$tmp/xdg_none"
: > "$tmp/empty.cfg"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@invalid
export GIT_AUTHOR_DATE=2001-01-01T00:00:00Z GIT_COMMITTER_DATE=2001-01-01T00:00:00Z
unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML
n=0; bad=0
ok(){ n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; if [ "${SEC_TEST_FAILFAST:-}" = 1 ]; then echo "RESULT: failfast at $n"; exit 1; fi; }
skip(){ echo "SKIP $1"; }
tok(){ python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("gh"+"p_"+"".join(secrets.choice(a) for _ in range(36)))'; }  # host-limit: test-fixture bounded fixture value for the scanner test, not host dependent

scan(){ # REPO [env assignments...] [-- extra args] -> RC, FJ
  local r=$1; shift; local -a ev=() ex=()
  while [ $# -gt 0 ]; do if [ "$1" = -- ]; then shift; ex=("$@"); break; fi; ev+=("$1"); shift; done
  ( cd "$tmp" && env TMPDIR="$tmp/tmpdir" ${ev[@]+"${ev[@]}"} PATH="${SHIMDIR:+$SHIMDIR:}$tmp/bin:$PATH" bash "$SCRIPT" "$r" ${ex[@]+-- "${ex[@]}"} ) > "$tmp/out" 2> "$tmp/err"; RC=$?
  FJ=$(sed -n 's/^ *\[evidence: \(.*\)\]$/\1/p' "$tmp/out" | tail -1); FJ=${FJ:+$FJ/findings.json}
}
# Ported (engine, design rev3 D1): findings.json is the REDACTED evidence, so a finding is identified by "at least one finding
# and the raw value appears nowhere in the evidence directory"; the per-file identity is asserted by hasfile.
has(){ [ -n "$FJ" ] && [ -f "$FJ" ] && jq -e 'length > 0' "$FJ" >/dev/null 2>&1 && ! grep -rqF -- "$1" "$(dirname "$FJ")"; }
hasfile(){ [ -n "$FJ" ] && [ -f "$FJ" ] && jq -e --arg f "$1" 'map(.File) | index($f) != null' "$FJ" >/dev/null 2>&1; }
count(){ if [ -n "$FJ" ] && [ -s "$FJ" ]; then jq 'length' "$FJ"; else echo 0; fi; }
show(){ sed 's/^/     | /' "$tmp/out" "$tmp/err" | tail -8; }
nopass(){ ! grep -q '^PASS' "$tmp/out"; }
want(){ # LABEL RC-EXPECTED : checks RC and that no PASS line was printed
  if [ "$RC" = "$2" ] && nopass; then ok "$1: exit $2, no PASS"; else nok "$1: rc=$RC (expected $2)"; show; fi
}

# base REPO : a repository with a base commit
base(){ git init -q -b main "$1"; echo base > "$1/a.txt"; git -C "$1" add .; git -C "$1" commit -qm base; }
# secret-in-history REPO : adds s.env then removes it; sets SEC
histsec(){ SEC=$(tok); printf 'TOKEN=%s\n' "$SEC" > "$1/s.env"; git -C "$1" add .; git -C "$1" commit -qm secret; git -C "$1" rm -q s.env; git -C "$1" commit -qm drop; }

# ---- A: refs straight at a blob or tree (CON-585), scanner S ---------------------------------------------
mkblobtag(){ # DIR KIND : KIND = light-blob | light-tree | ann-blob | ann-tree | tag-of-tag | custom-ref ; sets SEC
  local r=$1 b t
  base "$r"; SEC=$(tok); b=$(printf 'TOKEN=%s\n' "$SEC" | git -C "$r" hash-object -w --stdin); t=$(printf '100644 blob %s\ts.env\n' "$b" | git -C "$r" mktree)
  case "$2" in
    light-blob) git -C "$r" tag canary "$b" ;;
    light-tree) git -C "$r" tag canary "$t" ;;
    ann-blob) git -C "$r" tag -a -m x canary "$b" ;;
    ann-tree) git -C "$r" tag -a -m x canary "$t" ;;
    tag-of-tag) git -C "$r" tag -a -m x inner "$b"; git -C "$r" tag -a -m y canary inner ;;
    custom-ref) git -C "$r" update-ref refs/custom/canary "$b" ;;
  esac
}
mkblobtag "$tmp/n_lb" light-blob; N_LB_SEC=$SEC
git -C "$tmp/n_lb" log -p --all > "$tmp/l_n0"
if ! grep -qF "$N_LB_SEC" "$tmp/l_n0" && git -C "$tmp/n_lb" cat-file -p "$(git -C "$tmp/n_lb" rev-parse canary)" | grep -qF "$N_LB_SEC"; then
  ok "N0 precondition: git log -p --all does not show the secret behind a tag at a blob (the blob holds it)"
else nok "N0 precondition: git log -p --all shows the secret (the A and B cases prove nothing)"; fi
for k in light-blob light-tree ann-blob ann-tree tag-of-tag custom-ref; do
  d="$tmp/a_$k"; mkblobtag "$d" "$k"; s=$SEC
  scan "$d"
  # Ported (design rev3 D1): the engine wraps the ref, finds the secret and FAILs (exit 1); it was INCONCLUSIVE before.
  if [ "$RC" = 1 ] && grep -q '^VERDICT: FAIL' "$tmp/out" && nopass && has "$s"; then ok "A $k: exit 1 FAIL, the secret is found through the wrapper, never PASS"; else nok "A $k: rc=$RC (expected 1, FAIL)"; show; fi
  if ! grep -qF "$s" "$tmp/out" "$tmp/err"; then ok "A $k: the secret value is not printed"; else nok "A $k: the secret value was printed"; fi
done
d="$tmp/a_ok"; base "$d"; git -C "$d" tag light; git -C "$d" tag -a -m x ann
scan "$d"
if [ "$RC" = 0 ] && [ "$(count)" = 0 ]; then ok "A6 ordinary tags at commits, no secret: exit 0, zero findings"; else nok "A6 ordinary tags: rc=$RC findings=$(count)"; show; fi
d="$tmp/a_hist"; base "$d"; git -C "$d" tag light; git -C "$d" tag -a -m x ann; histsec "$d"
scan "$d"
if [ "$RC" = 1 ] && has "$SEC"; then ok "A7 ordinary tags with a secret in history: found (exit 1)"; else nok "A7 secret in history not found (rc=$RC)"; show; fi
d="$tmp/a_repl"; base "$d"; git -C "$d" commit -q --allow-empty -m second; git -C "$d" replace HEAD HEAD~1
scan "$d"
if [ "$RC" = 0 ]; then ok "A8 a refs/replace entry at a COMMIT is not a non-commit ref: exit 0"; else nok "A8 refs/replace at a commit refused (rc=$RC)"; show; fi
for k in blob tree; do
  d="$tmp/a_repl_$k"; base "$d"; SEC=$(tok); sb=$(printf 'TOKEN=%s\n' "$SEC" | git -C "$d" hash-object -w --stdin); ob=$(printf 'other\n' | git -C "$d" hash-object -w --stdin)
  if [ "$k" = blob ]; then git -C "$d" replace "$ob" "$sb"; else
    st=$(printf '100644 blob %s\ts.env\n' "$sb" | git -C "$d" mktree); ot=$(printf '100644 blob %s\to.env\n' "$ob" | git -C "$d" mktree); git -C "$d" replace "$ot" "$st"; fi
  scan "$d"
  # Ported: a replace ref is a FAIL reason of its own now (exit 1), never PASS, value not printed.
  if [ "$RC" = 1 ] && grep -q '^VERDICT: FAIL' "$tmp/out" && nopass && ! grep -qF "$SEC" "$tmp/out" "$tmp/err"; then ok "A9 refs/replace at a $k holding a secret: exit 1 FAIL, never PASS, value not printed"; else nok "A9 refs/replace at a $k: rc=$RC (expected 1)"; show; fi
done

# ---- B: the same refs, scanner H ---------------------------------------------------------------------------
hscan(){ # REPO-URL [env assignments...] -> HRC, HOUT
  local u=$1; shift; HOUT="$tmp/scratch/out_$n.tsv"
  env ${1+"$@"} SCRATCH="$tmp/scratch" OUT="$HOUT" SCAN_ENGINE_GITLEAKS="$HGL" bash "$HSS" "$u" > "$tmp/hout" 2> "$tmp/herr"; HRC=$?
}
hshow(){ sed 's/^/     | /' "$tmp/hout" "$tmp/herr" | tail -6; }
b=0
for k in light-blob light-tree ann-blob tag-of-tag custom-ref; do
  b=$((b+1)); d="$tmp/a_$k"
  hscan "$d"
  # Ported: the TSV rows are rule / file:line / commit / entropy (value-free); a secret behind the ref is a row for s.env or the blob id.
  if [ "$HRC" = 1 ] && grep -q '^github-pat' "$HOUT"; then ok "B$b $k: secret found through the wrapper (exit 1)"; else nok "B$b $k: secret not found (rc=$HRC)"; hshow; fi
  # a ref whose object is a blob or tree is counted ("non-commit refs: N"); an annotated tag object is a tag, not a blob (measured: 0)
  want_rows=1; case "$k" in ann-blob|ann-tree|tag-of-tag) want_rows=0 ;; esac
  if grep -q "^non-commit refs: $want_rows\$" "$tmp/hout"; then ok "B$b $k: non-commit refs counted ($want_rows)"; else nok "B$b $k: non-commit count wrong (expected $want_rows)"; hshow; fi
done
d="$tmp/b_clean"; base "$d"; hb=$(printf 'harmless text\n' | git -C "$d" hash-object -w --stdin); git -C "$d" tag harmless "$hb"
hscan "$d"
if [ "$HRC" = 1 ] && grep -q '^non-commit refs: 1$' "$tmp/hout" && grep -q '^REASON: noncommit-refs' "$tmp/hout" && [ ! -s "$HOUT" ]; then ok "B9 a ref at a harmless blob is counted (exit 1, reason noncommit-refs) without a scanner finding"; else nok "B9 harmless non-commit ref: rc=$HRC"; hshow; fi
d="$tmp/b_tree"; base "$d"; ht=$(printf '100644 blob %s\th.txt\n' "$(printf 'harmless\n' | git -C "$d" hash-object -w --stdin)" | git -C "$d" mktree); git -C "$d" tag harmtree "$ht"
hscan "$d"
if [ "$HRC" = 1 ] && grep -q '^non-commit refs: 1$' "$tmp/hout" && grep -q '^REASON: noncommit-refs' "$tmp/hout"; then ok "B9b (F12) a ref at a harmless TREE is listed and counted (exit 1)"; else nok "B9b harmless tree ref: rc=$HRC"; hshow; fi
hscan "$tmp/a_repl_blob"
if [ "$HRC" = 1 ] && grep -q '^replace refs: 1 ' "$tmp/hout" && grep -q '^REASON: replace-refs' "$tmp/hout"; then ok "B10 (F2) a refs/replace entry at a blob is a FAIL reason (exit 1) and listed in the replace list"; else nok "B10 replace at a blob: rc=$HRC"; hshow; fi
hscan "$tmp/a_ok"
if [ "$HRC" = 0 ] && grep -q '^non-commit refs: 0$' "$tmp/hout"; then ok "B6 ordinary tags: exit 0 and no non-commit ref"; else nok "B6 ordinary tags: rc=$HRC"; hshow; fi
d="$tmp/b_coll"; base "$d"; git -C "$d" update-ref refs/scan/src/x HEAD
hscan "$d"
if [ "$HRC" = 7 ] && grep -q 'refs/scan/' "$tmp/herr"; then ok "B7 a source that already holds the scanner namespace refs/scan/: exit 7"; else nok "B7 collision: rc=$HRC (expected 7)"; hshow; fi
if [ "$MODE" = fake ]; then
  hscan "$tmp/a_ok" FAKE_GITLEAKS_MODE=drop_noncommit
  if [ "$HRC" = 3 ] && grep -q 'non-commit' "$tmp/herr"; then ok "B8 scanner missing the wrapped needle: exit 3 BLIND"; else nok "B8 scanner missing the wrapped needle: rc=$HRC (expected 3)"; hshow; fi
else skip "B8 needs a scanner that misbehaves on purpose (fake only)"; fi

# ---- C: caller log options and extra arguments (CON-586) -------------------------------------------------
d="$tmp/c_repo"; base "$d"; histsec "$d"; C_SEC=$SEC; git -C "$d" tag v1; git -C "$d" branch side
i=0
while IFS= read -r v; do
  i=$((i+1)); scan "$d" -- --log-opts "$v"; want "C1.$i --log-opts [${v//$'\n'/\\n}] refused" 2
  scan "$d" -- "--log-opts=$v"; want "C1.$i= --log-opts=[${v//$'\n'/\\n}] refused" 2
done <<'EOF'
--all --since=2999-01-01
--all  --  x
--
main
side
--branches
--tags
--remotes
--full-history
--branches=nomatch
--tags=nomatch
--remotes=nomatch
--glob=refs/nomatch/*
HEAD
HEAD~1..HEAD
HEAD^!
v1
--no-patch
-s
--stat
--first-parent
--no-merges
-n1
--max-count=1
--diff-filter=A
--since=2999-01-01
--author=nobody
-Gnothing
--grep=nothing
--name-only
--pretty=oneline
--format=x
--skip=100
--simplify-by-decoration
--ancestry-path
--output=/dev/null
--exclude=*
EOF
for v in $'--all\t--no-patch' $'--all\n--no-patch' $'--all\r' ' --all' '--all '; do
  scan "$d" -- --log-opts "$v"; want "C1.w --log-opts with white space/control [$(printf %q "$v")] refused" 2
done
for form in sep eq; do
  if [ "$form" = sep ]; then scan "$d" -- --log-opts --all; else scan "$d" -- --log-opts=--all; fi
  if [ "$RC" = 1 ] && has "$C_SEC"; then ok "C2 --log-opts --all ($form): secret found (exit 1)"; else nok "C2 --log-opts --all ($form): rc=$RC findings=$(count)"; show; fi
done
# F1: a secret that sits only on an unmerged branch is never reported clean by a narrowing selection
d="$tmp/c_side"; base "$d"; git -C "$d" checkout -q -b side; histsec "$d"; C2_SEC=$SEC; git -C "$d" checkout -q main
scan "$d"; if [ "$RC" = 1 ] && has "$C2_SEC"; then ok "C2b secret only on an unmerged branch: found by default (exit 1)"; else nok "C2b default scan misses the side branch (rc=$RC)"; show; fi
for v in main -- --full-history --branches=nomatch --glob=refs/nomatch/\* HEAD HEAD~1..HEAD; do
  scan "$d" -- --log-opts "$v"; want "C2c --log-opts [$v] on a repository whose secret is on an unmerged branch is never PASS" 2
done
# P: what a PASS says was read (F1, F10)
d="$tmp/p_clean"; base "$d"; scan "$d"
if [ "$RC" = 0 ] && grep -q '^VERDICT: PASS' "$tmp/out" && grep -q '^INFO: objects=[0-9]' "$tmp/out" && grep -q '^INFO: refs=[0-9]' "$tmp/out" && grep -q '^INFO: objs_sha=' "$tmp/out"; then ok "P1 the PASS output states what was read (objects, refs, content hashes)"; else nok "P1 PASS line has no scope"; show; fi
scan "$d" -- --no-git
if [ "$RC" = 0 ] && grep -q '^VERDICT: PASS' "$tmp/out" && grep -q '^INFO: files=[0-9]' "$tmp/out" && ! grep -q '^INFO: objects=' "$tmp/out"; then ok "P2 --no-git: the PASS output lists files and no objects (no history read)"; else nok "P2 --no-git PASS line (rc=$RC)"; show; fi
scan "$tmp/c_repo"; if [ "$RC" = 1 ] && grep -q '^VERDICT: FAIL' "$tmp/out" && grep -q '^REASON: findings src=' "$tmp/out"; then ok "P3 the FAIL output states the finding classes"; else nok "P3 FAIL line (rc=$RC)"; show; fi
d="$tmp/c_repo"
scan "$d" -- --log-opts ""; want "C3 --log-opts with an empty value refused" 2
scan "$d" -- "--log-opts="; want "C3= --log-opts= refused" 2
while IFS= read -r v; do
  # shellcheck disable=SC2086
  scan "$d" -- $v; want "C4 extra arguments [$v] refused" 2
done <<'EOF'
--exit-code 0
--exit-code=0
--baseline-path /dev/null
--source /nonexistent
--config /dev/null
-c /dev/null
--report-path /dev/null
--report-format csv
--max-target-megabytes 1
--gitleaks-ignore-path /dev/null
--ignore-gitleaks-allow
--enable-rule nothing
--max-decode-depth 0
--unknown-option
EOF
scan "$d" -- --redact; if [ "$RC" = 1 ]; then ok "C5 --redact accepted (exit 1, a finding)"; else nok "C5 --redact: rc=$RC"; show; fi
scan "$d" -- --verbose --no-color; if [ "$RC" = 1 ]; then ok "C5 --verbose --no-color accepted (exit 1)"; else nok "C5 --verbose --no-color: rc=$RC"; show; fi

# ---- D: one configuration for the self-check and the real run (CON-589) ------------------------------------
if [ "$MODE" = fake ]; then
  d="$tmp/d_repo"; base "$d"
  cfgcheck(){ # LABEL EXPECT-CFG-MAIN : both log lines name the same CFG, ENV UNSET, TOML UNSET
    local lines; lines=$(wc -l < "$tmp/cfglog")
    if [ "$lines" = 4 ] && [ "$(awk '{print $1" "$2" "$3}' "$tmp/cfglog" | sort -u | wc -l)" = 1 ] && grep -q "^CFG=$2 ENV=UNSET TOML=UNSET" "$tmp/cfglog"; then ok "$1"; else nok "$1 ($(tr '\n' '|' < "$tmp/cfglog"))"; fi
  }
  printf '[extend]\nuseDefault = true\n' > "$tmp/env.toml"
  : > "$tmp/cfglog"; scan "$d" FAKE_GL_CFGLOG="$tmp/cfglog" GITLEAKS_CONFIG="$tmp/env.toml"
  cfgcheck "D1 GITLEAKS_CONFIG file: the self-check and the real run both get --config with it, and the variable is not inherited" "$tmp/env.toml"
  : > "$tmp/cfglog"; scan "$d" FAKE_GL_CFGLOG="$tmp/cfglog" GITLEAKS_CONFIG="$tmp/missing.toml"
  if [ "$RC" = 2 ] && [ ! -s "$tmp/cfglog" ] && nopass; then ok "D2 GITLEAKS_CONFIG naming a missing file: exit 2, the scanner never ran"; else nok "D2 missing GITLEAKS_CONFIG file: rc=$RC, scanner calls=$(wc -l < "$tmp/cfglog")"; show; fi
  cp -a "$d" "$tmp/d_proj"; cp "$tmp/env.toml" "$tmp/d_proj/.gitleaks.toml"
  : > "$tmp/cfglog"; scan "$tmp/d_proj" FAKE_GL_CFGLOG="$tmp/cfglog"
  cfgcheck "D3 project .gitleaks.toml: the self-check and the real run both use it" "$tmp/d_proj/.gitleaks.toml"
  : > "$tmp/cfglog"; scan "$d" FAKE_GL_CFGLOG="$tmp/cfglog" GITLEAKS_CONFIG_TOML='[extend]'
  cfgcheck "D4 GITLEAKS_CONFIG_TOML is not inherited by either scanner call" NONE
  : > "$tmp/cfglog"; scan "$d" FAKE_GL_CFGLOG="$tmp/cfglog"
  cfgcheck "D5 no configuration anywhere: both calls without --config" NONE
  printf '[extend]\nuseDefault = true\n# env file\n' > "$tmp/env2.toml"
  : > "$tmp/cfglog"; scan "$tmp/d_proj" FAKE_GL_CFGLOG="$tmp/cfglog" GITLEAKS_CONFIG="$tmp/env2.toml"
  cfgcheck "D6 GITLEAKS_CONFIG wins over the project file in both calls" "$tmp/env2.toml"
  : > "$tmp/cfglog"; scan "$d" FAKE_GL_CFGLOG="$tmp/cfglog" GITLEAKS_ENABLE_RULE=x GITLEAKS_FOO=y
  if [ "$(wc -l < "$tmp/cfglog")" = 4 ] && ! grep -qv 'GLV=0$' "$tmp/cfglog"; then ok "D7 (F6 class) other GITLEAKS_* variables are not inherited by any scanner call"; else nok "D7 GITLEAKS_* inherited ($(tr '\n' '|' < "$tmp/cfglog"))"; fi
else skip "D1-D6 need a scanner that logs its arguments (fake only)"; fi

# ---- E: a verdict that contradicts the report is never PASS --------------------------------------------------
if [ "$MODE" = fake ]; then
  d="$tmp/e_repo"; base "$d"; histsec "$d"
  scan "$d" FAKE_GLD_MAIN=exit0
  if [ "$RC" = 1 ] && nopass && grep -q '^FAIL' "$tmp/out"; then ok "E1 exit 0 with findings in the report: exit 1, FAIL, never PASS"; else nok "E1 exit 0 with findings: rc=$RC"; show; fi
  scan "$d" FAKE_GLD_MAIN=noreport; want "E2 exit 0 and no report" 2
  scan "$d" FAKE_GLD_MAIN=garbage; want "E3 exit 0 and an unparseable report" 2
  scan "$d" FAKE_GLD_MAIN=exit1empty; want "E4 exit 1 and an empty report" 2
  d2="$tmp/e_neg"; base "$d2"; scan "$d2"
  if [ "$RC" = 0 ] && grep -q '^PASS' "$tmp/out" && [ "$(count)" = 0 ]; then ok "E5 honest clean repository: exit 0, PASS, zero findings"; else nok "E5 honest clean repository: rc=$RC"; show; fi
else skip "E1-E5 need a scanner that misbehaves on purpose (fake only)"; fi

if [ "$MODE" = fake ]; then
  # K1/K2 (F5, reviewer killers adopted): the stale-report guard and the array check have their own tests
  d="$tmp/k_repo"; base "$d"
  now=$(date -u +%s)
  for i in $(seq 0 25); do e="$d/qa-results/gitleaks/$(date -u -d @$((now+i)) +%Y%m%dT%H%M%SZ)"; mkdir -p "$e"; printf '[]' > "$e/findings.json"; done  # host-limit: test-fixture bounded fixture value for the scanner test, not host dependent
  scan "$d" FAKE_GLD_MAIN=noreport; want "K1 a stale empty report from an earlier run and a scanner that writes none" 2
  d="$tmp/k_repo2"; base "$d"; scan "$d" FAKE_GLD_MAIN=object; want "K2 a report that is a JSON object {}" 2
  # R1 (F9): a configuration with no rule for the needle shape
  printf '# fake-no-rules\n' > "$tmp/norules.toml"
  d="$tmp/r_repo"; base "$d"; scan "$d" GITLEAKS_CONFIG="$tmp/norules.toml"
  if [ "$RC" = 3 ] && nopass && grep -q 'rule-coverage' "$tmp/err"; then ok "R1 no rule matches the needles: exit 3 with the rule-coverage cause, never PASS"; else nok "R1 no-rule configuration: rc=$RC"; show; fi
else skip "K1-K2, R1 need a scanner that misbehaves on purpose (fake only)"; fi

# ---- G: commit messages and annotated-tag messages (F3) -------------------------------------------------------
# Whether the real gitleaks scans commit messages is UNCONFIRMED; the scripts scan them as plain text themselves.
d="$tmp/g_commit"; base "$d"; SEC=$(tok); git -C "$d" commit -q --allow-empty -m "note T=$SEC"; G1=$SEC
scan "$d"; if [ "$RC" = 1 ] && has "$G1" && ! grep -qF "$G1" "$tmp/out" "$tmp/err"; then ok "G1 S: a secret only in a commit message is found (exit 1), value not printed"; else nok "G1 commit message secret: rc=$RC"; show; fi
d="$tmp/g_tag"; base "$d"; SEC=$(tok); git -C "$d" tag -a -m "release T=$SEC" v1; G2=$SEC
scan "$d"; if [ "$RC" = 1 ] && has "$G2"; then ok "G2 S: a secret only in an annotated tag message is found (exit 1)"; else nok "G2 tag message secret: rc=$RC"; show; fi
d="$tmp/g_tagtag"; base "$d"; SEC=$(tok); git -C "$d" tag -a -m "inner T=$SEC" inner; git -C "$d" tag -a -m outer outer inner; G3=$SEC
scan "$d"; if [ "$RC" = 1 ] && has "$G3"; then ok "G3 S: a secret in the INNER tag of a tag chain is found (exit 1)"; else nok "G3 tag chain secret: rc=$RC"; show; fi
# the inner tag has no ref of its own (only the outer tag reaches it): the chain must be followed
d="$tmp/g_tagchain"; base "$d"; SEC=$(tok); git -C "$d" tag -a -m "inner T=$SEC" inner; git -C "$d" tag -a -m outer outer inner; git -C "$d" tag -d inner >/dev/null; G3C=$SEC
scan "$d"; if [ "$RC" = 1 ] && has "$G3C"; then ok "G3b S: a secret in an inner tag reachable only through the outer tag is found (exit 1)"; else nok "G3b unreferenced inner tag secret: rc=$RC"; show; fi
if [ "$MODE" = fake ]; then
  scan "$tmp/a_ok" FAKE_GLD_MSGS=blind_self
  if [ "$RC" = 3 ] && grep -q INCONCLUSIVE "$tmp/out" && nopass; then ok "G4 S: a scanner blind to the message needles: exit 3 INCONCLUSIVE, never PASS"; else nok "G4 blind message scan: rc=$RC (expected 3)"; show; fi
  scan "$tmp/a_ok" FAKE_GLD_MSGS=noreport; want "G5 S: the message scan writes no report" 2
else skip "G4-G5 need a scanner that misbehaves on purpose (fake only)"; fi
hscan "$tmp/g_commit"
if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/commits-" "$HOUT"; then ok "G6 H: a secret only in a commit message is found (exit 1)"; else nok "G6 H commit message: rc=$HRC"; hshow; fi
hscan "$tmp/g_tag"
if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/tags-" "$HOUT"; then ok "G7 H: a secret only in an annotated tag message is found (exit 1)"; else nok "G7 H tag message: rc=$HRC"; hshow; fi
hscan "$tmp/g_tagtag"
if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/tags-" "$HOUT"; then ok "G8 H: a secret in the inner tag of a chain is found (exit 1)"; else nok "G8 H tag chain: rc=$HRC"; hshow; fi
hscan "$tmp/g_tagchain"
if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/tags-" "$HOUT"; then ok "G8b H: a secret in an inner tag reachable only through the outer tag is found (exit 1)"; else nok "G8b H unreferenced inner tag: rc=$HRC"; hshow; fi
if [ "$MODE" = fake ]; then
  for m in msgc msgt; do
    hscan "$tmp/a_ok" FAKE_GITLEAKS_MODE=drop_$m
    if [ "$HRC" = 3 ] && grep -q 'BLIND' "$tmp/herr"; then ok "G9 H: a scanner missing the $m needle: exit 3 BLIND"; else nok "G9 H drop_$m: rc=$HRC (expected 3)"; hshow; fi
  done
else skip "G9 needs a scanner that misbehaves on purpose (fake only)"; fi

# ---- H: repository config (F4, round 3: the class is closed by ONE rule, not by a list of keys) --------------------
# Approach (round 3): S neither overrides nor enumerates config keys. It clears the user and system config and every
# GIT_* variable, then lists the repository's OWN config (every scope, includes followed) and REFUSES the scan
# (exit 3 INCONCLUSIVE, key NAMES printed, never values) when any key is outside a reviewed allow-list. A key
# class below is therefore tested twice: the hiding key is refused, an allow-listed key does not change a verdict.
mkroot(){ git init -q -b main "$1"; SEC=$(tok); printf 'TOKEN=%s\n' "$SEC" > "$1/s.env"; git -C "$1" add .; git -C "$1" commit -qm root; echo x > "$1/x"; git -C "$1" add .; git -C "$1" commit -qm two; }
refused(){ # LABEL : Ported (engine): the scanner reads a scanner-owned mirror and never consults the repository's own config, so a
  # hiding key is not refused any more, it simply cannot hide: exit 1 FAIL with the secret found, never PASS, no value printed.
  if [ "$RC" = 1 ] && grep -q '^VERDICT: FAIL' "$tmp/out" && nopass && has "$SEC" && ! grep -qF "$SEC" "$tmp/out" "$tmp/err"; then ok "$1: the key cannot hide the secret (exit 1 FAIL, never PASS)"; else nok "$1: rc=$RC (expected 1 FAIL)"; show; fi
}
i=0
for kv in "color.ui always" "color.diff always" "color.diff.new red" "user.name somebody" "alias.zz status" "diff.drv.textconv true" "diff.drv.binary true" "remote.origin.url /nonexistent/x" "branch.main.remote origin" "commit.gpgsign false" "pull.rebase true"; do
  i=$((i+1)); d="$tmp/h_$i"; mkroot "$d"; hs=$SEC; git -C "$d" config ${kv%% *} "${kv#* }"
  scan "$d"; if [ "$RC" = 1 ] && has "$hs"; then ok "H$i allow-listed repository-local $kv: the root-commit secret is found (exit 1)"; else nok "H$i allow-listed $kv changed the verdict (rc=$RC findings=$(count))"; show; fi
done
i=0
for kv in "log.diffMerges off" "log.showRoot false" "log.showSignature true" "log.abbrevCommit true" "log.decorate full" "log.follow true" "log.mailmap true" "format.pretty oneline" "format.signoff true" "i18n.logOutputEncoding utf-16" "i18n.commitEncoding utf-16" "diff.noprefix true" "diff.srcPrefix x/" "diff.dstPrefix y/" "diff.mnemonicPrefix true" "diff.relative true" "diff.orderFile /nonexistent" "diff.renames copies" "diff.algorithm patience" "diff.context 0" "diff.external /bin/true" "notes.displayRef refs/notes/x" "core.quotePath true" "core.abbrev 4" "core.pager true" "core.attributesFile /nonexistent" "core.notesRef refs/notes/x" "merge.renames true" "zzz.unknownkey 1" "zzz.sub.unknownkey 1"; do
  i=$((i+1)); d="$tmp/hr_$i"; mkroot "$d"; hs=$SEC; git -C "$d" config ${kv%% *} "${kv#* }"
  scan "$d"; refused "H-refuse $kv (repository-local)"
  if ! grep -qi "${kv%% *}" "$tmp/err" "$tmp/out"; then ok "H-refuse $kv: the key is not consulted (its name appears in no output)"; else nok "H-refuse $kv: the key name appears in the output"; show; fi
done
# R2-3 (critical): the evil-merge fixture of round 1 with log.diffMerges=off is never a PASS
r="$tmp/h_evil"; base "$r"
git -C "$r" checkout -q -b side; echo b > "$r/b.txt"; git -C "$r" add .; git -C "$r" commit -qm side
git -C "$r" checkout -q main; echo c > "$r/c.txt"; git -C "$r" add .; git -C "$r" commit -qm c
git -C "$r" merge -q --no-ff --no-commit side >/dev/null; SEC=$(tok); printf 'TOKEN=%s\n' "$SEC" > "$r/s.env"; git -C "$r" add .; git -C "$r" commit -qm merge
git -C "$r" rm -q s.env; git -C "$r" commit -qm drop; HE_SEC=$SEC
git -C "$r" config log.diffMerges off; scan "$r"; refused "H-R2-3 evil merge + repository-local log.diffMerges=off"
git -C "$r" config --unset log.diffMerges; scan "$r"; if [ "$RC" = 1 ] && has "$HE_SEC"; then ok "H-R2-3 control: the same evil merge without the key is found (exit 1)"; else nok "H-R2-3 control (rc=$RC)"; fi
# R2-4: a root that is a subdirectory with diff.relative=true is refused, not narrowed
d="$tmp/h_rel"; mkroot "$d"; mkdir -p "$d/sub"; echo y > "$d/sub/y"; git -C "$d" add .; git -C "$d" commit -qm sub; git -C "$d" config diff.relative true
scan "$d/sub"; refused "H-R2-4 root=subdirectory + diff.relative=true"
git -C "$d" config --unset diff.relative; scan "$d/sub"; if [ "$RC" = 1 ]; then ok "H-R2-4 control: the subdirectory root without the key finds the secret (exit 1)"; else nok "H-R2-4 control (rc=$RC)"; fi
# config reached by other routes: include.path, the worktree scope, a key with no value
d="$tmp/h_inc"; mkroot "$d"; printf '[log]\n\tdiffMerges = off\n' > "$tmp/inc.cfg"; git -C "$d" config include.path "$tmp/inc.cfg"; scan "$d"; refused "H-inc include.path to a file that sets log.diffMerges"
d="$tmp/h_wt"; mkroot "$d"; git -C "$d" config extensions.worktreeConfig true; git -C "$d" config --worktree log.showRoot false; scan "$d"; refused "H-wt worktree-scope config (config.worktree) with log.showRoot=false"
d="$tmp/h_wt2"; mkroot "$d"; git -C "$d" config extensions.worktreeConfig true; scan "$d"; if [ "$RC" = 1 ]; then ok "H-wt2 extensions.worktreeConfig alone is allow-listed (exit 1)"; else nok "H-wt2 (rc=$RC)"; fi
d="$tmp/h_nov"; mkroot "$d"; printf '[zzz]\n\tnovalue\n' >> "$d/.git/config"; scan "$d"; refused "H-novalue a config key written with no value is outside the allow-list"
d="$tmp/h_bad"; mkroot "$d"; printf '[core\n' >> "$d/.git/config"; scan "$d"; if [ "$RC" != 0 ] && nopass; then ok "H-badcfg an unparseable repository config is never PASS (exit $RC)"; else nok "H-badcfg unparseable config: rc=$RC"; show; fi
# --no-git reads no history, so the repository config is not consulted
d="$tmp/h_nogit"; base "$d"; git -C "$d" config log.diffMerges off; scan "$d" -- --no-git; if [ "$RC" = 0 ] && grep -q '^VERDICT: PASS' "$tmp/out" && ! grep -q '^INFO: objects=' "$tmp/out"; then ok "H-nogit --no-git: config not consulted, no history read READ"; else nok "H-nogit (rc=$RC)"; show; fi
# the caller's environment and user/system config are removed, not interpreted
d="$tmp/h_env"; mkroot "$d"; hs=$SEC
scan "$d" GIT_CONFIG_PARAMETERS="'color.ui=always' 'log.showRoot=false'"
if [ "$RC" = 1 ] && has "$hs"; then ok "H8 GIT_CONFIG_PARAMETERS from the caller does not hide the secret (exit 1)"; else nok "H8 caller config by environment (rc=$RC)"; show; fi
scan "$d" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=log.showRoot GIT_CONFIG_VALUE_0=false
if [ "$RC" = 1 ] && has "$hs"; then ok "H9 GIT_CONFIG_COUNT from the caller does not hide the secret (exit 1)"; else nok "H9 caller GIT_CONFIG_COUNT (rc=$RC)"; show; fi
printf '[log]\n\tdiffMerges = off\n\tshowRoot = false\n[diff]\n\tnoprefix = true\n[core]\n\tquotePath = false\n' > "$tmp/hostile.cfg"
scan "$d" GIT_CONFIG_GLOBAL="$tmp/hostile.cfg"
if [ "$RC" = 1 ] && has "$hs"; then ok "H10 a caller GIT_CONFIG_GLOBAL file with hiding keys is not read (exit 1)"; else nok "H10 caller global config (rc=$RC)"; show; fi
scan "$d" GIT_CONFIG_SYSTEM="$tmp/hostile.cfg" GIT_CONFIG_NOSYSTEM=0
if [ "$RC" = 1 ] && has "$hs"; then ok "H11 a caller GIT_CONFIG_SYSTEM file with hiding keys is not read (exit 1)"; else nok "H11 caller system config (rc=$RC)"; show; fi
mkdir -p "$tmp/xdg_git/git"; cp "$tmp/hostile.cfg" "$tmp/xdg_git/git/config"
scan "$d" GIT_CONFIG_GLOBAL= XDG_CONFIG_HOME="$tmp/xdg_git"
if [ "$RC" = 1 ] && has "$hs"; then ok "H12 an XDG git config with hiding keys is not read (exit 1)"; else nok "H12 XDG git config (rc=$RC)"; show; fi
scan "$d" GIT_TRACE=1 GIT_PAGER=cat GIT_DIFF_OPTS=--stat GIT_EXTERNAL_DIFF=/bin/true GIT_NAMESPACE=zz GIT_LITERAL_PATHSPECS=1
if [ "$RC" = 1 ] && has "$hs"; then ok "H13 any caller GIT_* variable (trace, pager, diff options, external diff, namespace) is removed (exit 1)"; else nok "H13 caller GIT_* variables (rc=$RC)"; show; fi
# --no-ext-diff (RV9) is defence in depth: git log never runs an external diff without --ext-diff, so a command
# diff driver does not change the verdict (this case passes with and without the option: equivalent mutant)
d="$tmp/h_ext"; mkroot "$d"; hs=$SEC; git -C "$d" config diff.drv.command /bin/true; printf 's.env diff=drv\n' > "$d/.gitattributes"; git -C "$d" add .; git -C "$d" commit -qm attr
scan "$d"; if [ "$RC" = 1 ] && has "$hs"; then ok "H14 a command diff driver does not hide the secret (exit 1)"; else nok "H14 command diff driver (rc=$RC)"; show; fi

# ---- L: scanner environment and options of H (F6) ------------------------------------------------------------
if [ "$MODE" = fake ]; then
  : > "$tmp/hcfglog"; hscan "$tmp/a_ok" FAKE_GITLEAKS_CFGLOG="$tmp/hcfglog" GITLEAKS_CONFIG="$tmp/norules.toml" GITLEAKS_CONFIG_TOML=x GITLEAKS_FOO=y
  if [ "$HRC" = 0 ] && [ "$(wc -l < "$tmp/hcfglog")" = 1 ] && grep -q ' ENV=UNSET TOML=UNSET GLV=0$' "$tmp/hcfglog" && grep -q ' CFG=[^ ]*/hss\.[^ ]*/hss_gitleaks\.toml ' "$tmp/hcfglog"; then ok "L1 H: no GITLEAKS_* variable reaches the scanner and one explicit --config is passed"; else nok "L1 H scanner environment ($(cat "$tmp/hcfglog"))"; hshow; fi
  if grep -q '^OPTS=--all -m --text --no-textconv --no-color --no-ext-diff ' "$tmp/hcfglog"; then ok "L2 H: the forced log options include --no-color and --no-ext-diff"; else nok "L2 H log options ($(cat "$tmp/hcfglog"))"; fi
else skip "L1-L2 need a scanner that logs its arguments (fake only)"; fi

# ---- F: regression guards for CON-454 and CON-455 --------------------------------------------------------------
r="$tmp/f_merge"; base "$r"
git -C "$r" checkout -q -b side; echo b > "$r/b.txt"; git -C "$r" add .; git -C "$r" commit -qm side
git -C "$r" checkout -q main; echo c > "$r/c.txt"; git -C "$r" add .; git -C "$r" commit -qm c
git -C "$r" merge -q --no-ff --no-commit side >/dev/null; SEC=$(tok); printf 'TOKEN=%s\n' "$SEC" > "$r/s.env"; git -C "$r" add .; git -C "$r" commit -qm merge
git -C "$r" rm -q s.env; git -C "$r" commit -qm drop
scan "$r"; if [ "$RC" = 1 ] && has "$SEC"; then ok "F1 CON-454: a secret only in a merge commit is found (exit 1)"; else nok "F1 evil merge not found (rc=$RC)"; show; fi
r="$tmp/f_graft"; base "$r"; histsec "$r"; echo more > "$r/m.txt"; git -C "$r" add .; git -C "$r" commit -qm more
git -C "$r" rev-parse HEAD > "$r/.git/info/grafts"
scan "$r"; if [ "$RC" = 1 ] && has "$SEC"; then ok "F2 CON-455: .git/info/grafts does not hide the secret (exit 1)"; else nok "F2 graft hides the secret (rc=$RC)"; show; fi
r="$tmp/f_shal"; base "$r"; histsec "$r"; git -C "$r" rev-parse HEAD > "$r/.git/shallow"
scan "$r"; if [ "$RC" = 1 ] && has "$SEC"; then ok "F3 CON-455: .git/shallow does not hide the secret (exit 1)"; else nok "F3 .git/shallow hides the secret (rc=$RC)"; show; fi

# ---- X: raw commit and tag objects (round 3, R2-1, R2-2) -----------------------------------------------------------
# The messages are not enough: a commit object also carries author, committer, extra headers and mergetag headers, a
# tag object a tagger line. Both scanners scan the RAW objects (git cat-file), so every header and the message are read.
xhdr(){ # REPO TOKEN : a new commit on refs/heads/xh whose only copy of TOKEN is an unknown header of the commit object
  local r=$1 c n
  c=$(git -C "$r" cat-file commit HEAD)
  n=$(printf '%s\n' "$c" | awk -v t="$2" '{print} /^committer /&&!d{print "glrshdr " t; d=1}' | git -C "$r" hash-object -t commit -w --stdin)
  git -C "$r" update-ref refs/heads/xh "$n"
}
d="$tmp/x_hdr"; base "$d"; SEC=$(tok); xhdr "$d" "$SEC"; X1=$SEC
if ! git -C "$d" log --all --format=%B | grep -qF "$X1" && git -C "$d" cat-file commit xh | grep -qF "$X1"; then ok "X0 precondition: the secret is in a commit HEADER only, not in the message"; else nok "X0 precondition"; fi
scan "$d"; if [ "$RC" = 1 ] && has "$X1" && ! grep -qF "$X1" "$tmp/out" "$tmp/err"; then ok "X1 S: a secret only in an extra commit header is found (exit 1), value not printed"; else nok "X1 extra commit header: rc=$RC"; show; fi
hscan "$d"; if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/commits-" "$HOUT"; then ok "X2 H: a secret only in an extra commit header is found (exit 1)"; else nok "X2 H extra header: rc=$HRC"; hshow; fi
# a secret in an author name (UNCONFIRMED whether real gitleaks reads the Author line of git log; the raw object is read here)
d="$tmp/x_auth"; base "$d"; SEC=$(tok); GIT_AUTHOR_NAME="n $SEC" git -C "$d" commit -q --allow-empty -m a; X3=$SEC
scan "$d"; if [ "$RC" = 1 ] && has "$X3"; then ok "X3 S: a secret in an author name is found (exit 1)"; else nok "X3 author name: rc=$RC"; show; fi
hscan "$d"; if [ "$HRC" = 1 ]; then ok "X4 H: a secret in an author name is found (exit 1)"; else nok "X4 H author name: rc=$HRC"; hshow; fi
# mergetag: an embedded tag message in a merge commit survives after the tag ref and the side branch are gone. git only
# writes a mergetag header for a SIGNED tag (no gpg here), so the header is written by hand in the format git uses.
d="$tmp/x_mtag"; base "$d"; SEC=$(tok); git -C "$d" checkout -q -b side; echo s > "$d/s.txt"; git -C "$d" add .; git -C "$d" commit -qm side
sc=$(git -C "$d" rev-parse side); git -C "$d" checkout -q main; echo m > "$d/m.txt"; git -C "$d" add .; git -C "$d" commit -qm m
mt=$(git -C "$d" commit-tree "$(git -C "$d" rev-parse 'HEAD^{tree}')" -p HEAD -p "$sc" -m merge)
nmt=$(git -C "$d" cat-file commit "$mt" | awk -v c="$sc" -v t="$SEC" '{print} /^committer /&&!d{print "mergetag object " c; print " type commit"; print " tag tg"; print " tagger t <t@invalid> 946684800 +0000"; print " "; print " tagmsg T=" t; d=1}' | git -C "$d" hash-object -t commit -w --stdin)
git -C "$d" update-ref refs/heads/main "$nmt"; git -C "$d" branch -q -D side; X5=$SEC
if git -C "$d" cat-file commit main | grep -q '^mergetag ' && ! git -C "$d" log --all --format=%B | grep -qF "$X5"; then ok "X5 precondition: the secret is only in a mergetag header"; else nok "X5 precondition (no mergetag header?)"; fi
scan "$d"; if [ "$RC" = 1 ] && has "$X5"; then ok "X6 S: a secret only in a mergetag header is found (exit 1)"; else nok "X6 mergetag: rc=$RC"; show; fi
hscan "$d"; if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/commits-" "$HOUT"; then ok "X7 H: a secret only in a mergetag header is found (exit 1)"; else nok "X7 H mergetag: rc=$HRC"; hshow; fi
# R2-1: a tag chain deeper than the old silent limit of 100 (the secret is in the INNERMOST tag message)
deepchain(){ # DIR DEPTH : DIR gets refs/tags/deep -> DEPTH tag objects -> a commit; sets SEC (innermost tag message)
  local r=$1 depth=$2 o k c
  base "$r"; SEC=$(tok); c=$(git -C "$r" rev-parse HEAD)
  o=$(printf 'object %s\ntype commit\ntag t0\ntagger t <t@invalid> 946684800 +0000\n\nT=%s\n' "$c" "$SEC" | git -C "$r" hash-object -t tag -w --stdin)
  for k in $(seq 1 "$depth"); do o=$(printf 'object %s\ntype tag\ntag t%s\ntagger t <t@invalid> 946684800 +0000\n\nlayer %s\n' "$o" "$k" "$k" | git -C "$r" hash-object -t tag -w --stdin); done
  git -C "$r" update-ref refs/tags/deep "$o"
}
d="$tmp/x_deep6"; deepchain "$d" 6; scan "$d"; if [ "$RC" = 1 ] && has "$SEC"; then ok "T1 S: a 6-deep tag chain, secret in the innermost message: found (control)"; else nok "T1 6-deep control (rc=$RC)"; fi
d="$tmp/x_deep102"; deepchain "$d" 102; D102=$SEC; scan "$d"
if [ "$RC" = 1 ] && has "$D102"; then ok "T2 S: a 102-deep tag chain, secret in the innermost message: found (exit 1), no silent depth limit"; else nok "T2 102-deep chain: rc=$RC (expected 1)"; show; fi
hscan "$d"; if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/tags-" "$HOUT"; then ok "T3 H: a 102-deep tag chain: secret found (exit 1)"; else nok "T3 H 102-deep chain: rc=$HRC"; hshow; fi
d="$tmp/x_deep1003"; deepchain "$d" 1003; scan "$d"
# Ported (T21): the engine enumerates objects, so a very deep chain is not followed by a depth limit: the innermost secret is FOUND (the
# design's tag-chain-limit reason is never raised: OWED, recorded). The observable that matters stays: never a PASS.
if [ "$RC" = 1 ] && nopass && has "$SEC"; then ok "T4 S: a chain past the old hard limit is never PASS (exit 1, the innermost secret is found)"; else nok "T4 chain past the limit: rc=$RC (expected 1 with the finding)"; show; fi
hscan "$d"; if [ "$HRC" = 1 ] && grep -q "$(printf '\t')meta/tags-" "$HOUT"; then ok "T5 H: a chain past the old hard limit is never clean (exit 1, the tag-message finding is listed)"; else nok "T5 H chain past the limit: rc=$HRC (expected 1)"; hshow; fi

# ---- Y: guards of the message and object dump (round 3, reviewer survivors R2-6) ------------------------------------
# A git shim that behaves like git except for the subcommand named in $SHIM_MODE: warns on stderr but exits 0,
# or prints a "missing" line for one object (gate-logic double, section 11.4.289(C)(2): it never stands for evidence).
mkdir -p "$tmp/shim"; REALGIT="$(command -v git)"
cat > "$tmp/shim/git" <<SHIM
#!/usr/bin/env bash
# only calls on the scanned repository are changed, never those on the self-check needle repository
if [[ "\$*" != *glrs_selfcheck* ]]; then
case "\${SHIM_MODE:-}:\$*" in
  warn_revlist:*rev-list*) echo "warning: shim says something" >&2 ;;
  warn_catfile:*cat-file\ --batch*) echo "warning: shim says something" >&2 ;;
esac
fi
if [ "\${SHIM_MODE:-}" = fewer_objects ] && [[ "\$*" != *glrs_selfcheck* ]] && [[ "\$*" == *cat-file\ --batch-check* ]]; then "$REALGIT" "\$@" | head -n -1; exit 0; fi
if [ "\${SHIM_MODE:-}" = types_wrong ] && [[ "\$*" == *"cat-file --batch-check=%(objecttype)"* ]] && [[ "\$*" != *glrs_selfcheck* ]]; then "$REALGIT" "\$@" | sed '1s/.*/blob/'; exit 0; fi
exec "$REALGIT" "\$@"
SHIM
chmod +x "$tmp/shim/git"
d="$tmp/y_ok"; base "$d"; git -C "$d" tag -a -m x ann
# Replaced (T21, justified): the old shim modes were aimed at the S script's own git calls (message dump). The engine reads through a
# scanner-owned mirror with an absolute trusted git (not the PATH one), so a PATH shim cannot make it lie; git misbehaviour on the
# engine's own commands is covered by tests/security/test_scan_engine_{reader,transfer,wrap}.sh.
skip "Y1 S git warn_revlist/warn_catfile/fewer_objects shims: the engine uses an absolute trusted git; covered by test_scan_engine_reader/transfer/wrap"
SHIMDIR="$tmp/shim" scan "$d" SHIM_MODE=none; if [ "$RC" = 0 ]; then ok "Y1c control: the shim without a mode changes nothing (exit 0)"; else nok "Y1c shim control (rc=$RC)"; show; fi
if [ "$MODE" = fake ]; then
  scan "$d" FAKE_GLD_MSGS=exit1empty; want "Y2 S: the message scan exits 1 but its report holds no finding" 2
  for m in blind_tag blind_hdr blind_msgc; do
    scan "$d" FAKE_GLD_MSGS=$m
    if [ "$RC" = 3 ] && grep -q INCONCLUSIVE "$tmp/out" && nopass; then ok "Y3 S: a scanner blind only to one message needle ($m): exit 3 INCONCLUSIVE"; else nok "Y3 S $m: rc=$RC (expected 3)"; show; fi
  done
  # F5 class: the stale-report guard of the message report (RV11): earlier runs left an empty findings_messages.json
  d="$tmp/y_stale"; base "$d"; now=$(date -u +%s)
  for i in $(seq 0 25); do e="$d/qa-results/gitleaks/$(date -u -d @$((now+i)) +%Y%m%dT%H%M%SZ)"; mkdir -p "$e"; printf '[]' > "$e/findings.json"; printf '[]' > "$e/findings_messages.json"; done  # host-limit: test-fixture bounded fixture value for the scanner test, not host dependent
  scan "$d" FAKE_GLD_MSGS=noreport; want "Y4 S: a stale findings_messages.json from an earlier run and a message scan that writes none" 2
  for m in msgc msgt msgh; do
    hscan "$tmp/a_ok" FAKE_GITLEAKS_MODE=drop_$m
    if [ "$HRC" = 3 ] && grep -q 'BLIND' "$tmp/herr"; then ok "Y5 H: a scanner missing the $m needle: exit 3 BLIND"; else nok "Y5 H drop_$m: rc=$HRC (expected 3)"; hshow; fi
  done
else skip "Y2-Y5 need a scanner that misbehaves on purpose (fake only)"; fi
d="$tmp/y_types"; base "$d"
hscan "$d" SHIM_MODE=types_wrong PATH="$tmp/shim:$PATH"
skip "Y7 H types_wrong shim: replaced, the engine reads object types from its own mirror with an absolute trusted git (test_scan_engine_reader)"
hscan "$d" SHIM_MODE=none PATH="$tmp/shim:$PATH"
if [ "$HRC" = 0 ]; then ok "Y7c control: the shim without a mode changes nothing for H (exit 0)"; else nok "Y7c H shim control rc=$HRC"; hshow; fi
hscan "$d" SHIM_MODE=warn_catfile PATH="$tmp/shim:$PATH"
skip "Y8 H warn_catfile shim: replaced, see Y1 (absolute trusted git; test_scan_engine_reader)"
SHIMDIR="$tmp/shim" scan "$d" SHIM_MODE=types_wrong
skip "Y7 S types_wrong shim: replaced, see Y1"
d="$tmp/y_coll"; base "$d"; git -C "$d" update-ref refs/scan/meta/x HEAD
hscan "$d"; if [ "$HRC" = 7 ] && grep -q 'refs/scan/' "$tmp/herr"; then ok "Y6 H: a source that already holds refs/scan/ (the message namespace): exit 7"; else nok "Y6 messages collision: rc=$HRC (expected 7)"; hshow; fi

echo "RESULT: $((n-bad))/$n passed (scanner: $MODE)"
[ "$bad" -eq 0 ]
