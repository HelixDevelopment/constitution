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
#   A8  S: a refs/replace entry at a blob is not a non-commit ref (no false refusal): exit 0
#   B1-B4 H: the same refs, the secret is FOUND (exit 1) through a wrapper commit; each ref is listed
#   B5  H: ordinary tags: exit 0 and an empty non-commit list
#   B6  H: a mirror that already holds refs/fetched/noncommit/: exit 7
#   B7  (fake) a scanner that misses the wrapped control needle: exit 3 BLIND
#   C1  S: --log-opts values that change what is read or printed, or that contain white space: exit 2
#   C2  S: single-token revision selections (--all, --branches, --tags, a branch name): found
#   C3  S: --log-opts with an empty value: exit 2
#   C4  S: extra scanner arguments that change the verdict or the source (--exit-code, --baseline-path,
#         --source, --config, --report-path, --max-target-megabytes, ...): exit 2
#   C5  S: --redact, --verbose and --no-color are accepted
#   D1-D6 (fake) the self-check and the real run use the SAME configuration: GITLEAKS_CONFIG file, a missing
#         GITLEAKS_CONFIG file (exit 2), a project .gitleaks.toml, GITLEAKS_CONFIG_TOML (not inherited), none
#   E1-E5 (fake) a scanner verdict that contradicts its report is never PASS: exit 0 with findings (exit 1),
#         no report, an unparseable report, exit 1 with an empty report (exit 2)
#   F1-F3 S: a secret only in a merge commit, behind .git/info/grafts, behind .git/shallow: found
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
tok(){ python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("gh"+"p_"+"".join(secrets.choice(a) for _ in range(36)))'; }

scan(){ # REPO [env assignments...] [-- extra args] -> RC, FJ
  local r=$1; shift; local -a ev=() ex=()
  while [ $# -gt 0 ]; do if [ "$1" = -- ]; then shift; ex=("$@"); break; fi; ev+=("$1"); shift; done
  ( cd "$tmp" && env TMPDIR="$tmp/tmpdir" ${ev[@]+"${ev[@]}"} PATH="$tmp/bin:$PATH" bash "$SCRIPT" "$r" ${ex[@]+-- "${ex[@]}"} ) > "$tmp/out" 2> "$tmp/err"; RC=$?
  FJ=$(sed -n 's/^ *\[evidence: \(.*\)\]$/\1/p' "$tmp/out" | tail -1); FJ=${FJ:+$FJ/findings.json}
}
has(){ [ -n "$FJ" ] && [ -f "$FJ" ] && jq -e --arg v "$1" 'map(.Secret) | index($v) != null' "$FJ" >/dev/null 2>&1; }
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
  if [ "$RC" = 3 ] && grep -q INCONCLUSIVE "$tmp/out" && nopass; then ok "A $k: exit 3 INCONCLUSIVE, never PASS"; else nok "A $k: rc=$RC (expected 3, INCONCLUSIVE)"; show; fi
  if ! grep -qF "$s" "$tmp/out" "$tmp/err"; then ok "A $k: the secret value is not printed"; else nok "A $k: the secret value was printed"; fi
done
d="$tmp/a_ok"; base "$d"; git -C "$d" tag light; git -C "$d" tag -a -m x ann
scan "$d"
if [ "$RC" = 0 ] && [ "$(count)" = 0 ]; then ok "A6 ordinary tags at commits, no secret: exit 0, zero findings"; else nok "A6 ordinary tags: rc=$RC findings=$(count)"; show; fi
d="$tmp/a_hist"; base "$d"; git -C "$d" tag light; git -C "$d" tag -a -m x ann; histsec "$d"
scan "$d"
if [ "$RC" = 1 ] && has "$SEC"; then ok "A7 ordinary tags with a secret in history: found (exit 1)"; else nok "A7 secret in history not found (rc=$RC)"; show; fi
d="$tmp/a_repl"; base "$d"; cb=$(printf 'clean\n' | git -C "$d" hash-object -w --stdin); ob=$(printf 'other\n' | git -C "$d" hash-object -w --stdin)
git -C "$d" replace "$ob" "$cb"
scan "$d"
if [ "$RC" = 0 ]; then ok "A8 a refs/replace entry at a blob is not a non-commit ref: exit 0"; else nok "A8 refs/replace at a blob refused (rc=$RC)"; show; fi

# ---- B: the same refs, scanner H ---------------------------------------------------------------------------
hscan(){ # REPO-URL [env assignments...] -> HRC, HOUT
  local u=$1; shift; HOUT="$tmp/scratch/out_$n.tsv"
  env ${1+"$@"} SCRATCH="$tmp/scratch" OUT="$HOUT" GITLEAKS="$HGL" bash "$HSS" "$u" > "$tmp/hout" 2> "$tmp/herr"; HRC=$?
}
hshow(){ sed 's/^/     | /' "$tmp/hout" "$tmp/herr" | tail -6; }
b=0
for k in light-blob light-tree ann-blob tag-of-tag custom-ref; do
  b=$((b+1)); d="$tmp/a_$k"
  hscan "$d"
  case "$k" in light-tree) pat=$'\ts.env:' ;; *) pat=$'\t__noncommit_ref__/' ;; esac
  if [ "$HRC" = 1 ] && grep -q "$pat" "$HOUT"; then ok "B$b $k: secret found through the wrapper commit (exit 1)"; else nok "B$b $k: secret not found (rc=$HRC)"; hshow; fi
  want_rows=1; [ "$k" = tag-of-tag ] && want_rows=2   # the inner tag and the outer tag both point at the blob
  if [ -s "$HOUT.noncommit.tsv" ] && [ "$(wc -l < "$HOUT.noncommit.tsv")" = "$want_rows" ]; then ok "B$b $k: the ref(s) are listed in the non-commit list ($want_rows)"; else nok "B$b $k: non-commit list wrong ($(wc -l < "$HOUT.noncommit.tsv" 2>/dev/null) rows, expected $want_rows)"; fi
done
d="$tmp/b_clean"; base "$d"; hb=$(printf 'harmless text\n' | git -C "$d" hash-object -w --stdin); git -C "$d" tag harmless "$hb"
hscan "$d"
if [ "$HRC" = 1 ] && [ "$(wc -l < "$HOUT.noncommit.tsv")" = 1 ] && ! grep -q "$(printf '\t')__noncommit_ref__" "$HOUT"; then ok "B9 a ref at a harmless blob is listed and counted (exit 1) without a scanner finding"; else nok "B9 harmless non-commit ref: rc=$HRC"; hshow; fi
hscan "$tmp/a_ok"
if [ "$HRC" = 0 ] && [ ! -s "$HOUT.noncommit.tsv" ]; then ok "B6 ordinary tags: exit 0 and an empty non-commit list"; else nok "B6 ordinary tags: rc=$HRC"; hshow; fi
d="$tmp/b_coll"; base "$d"; git -C "$d" update-ref refs/fetched/noncommit/x HEAD
hscan "$d"
if [ "$HRC" = 7 ] && grep -q 'refs/fetched/noncommit/' "$tmp/herr"; then ok "B7 a mirror that already holds refs/fetched/noncommit/: exit 7"; else nok "B7 collision: rc=$HRC (expected 7)"; hshow; fi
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
for v in --all --branches --tags main side --full-history; do
  scan "$d" -- --log-opts "$v"
  if [ "$RC" = 1 ] && has "$C_SEC"; then ok "C2 --log-opts $v: secret found (exit 1)"; else nok "C2 --log-opts $v: rc=$RC findings=$(count)"; show; fi
done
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
    if [ "$lines" = 2 ] && [ "$(awk '{print $1" "$2" "$3}' "$tmp/cfglog" | sort -u | wc -l)" = 1 ] && grep -q "^CFG=$2 ENV=UNSET TOML=UNSET" "$tmp/cfglog"; then ok "$1"; else nok "$1 ($(tr '\n' '|' < "$tmp/cfglog"))"; fi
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

echo "RESULT: $((n-bad))/$n passed (scanner: $MODE)"
[ "$bad" -eq 0 ]
