#!/usr/bin/env bash
# test_guard_git_identity.sh - hermetic tests of guard-git-identity.sh through its
# real invocation paths (PreToolUse JSON on stdin, real git hook, --check-range).
# Golden-good, golden-bad, carrier (identity text only quoted/echoed/commented,
# section 11.4.201) and a mutation mode: GUARD_MUTANT=<n> runs the suite against
# a mutated copy of the guard and MUST fail (see test_guard_git_identity_mutation.sh).
# Usage: bash scripts/hooks/test_guard_git_identity.sh   (exit 0 = all pass)
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
GUARD="${GUARD_UNDER_TEST:-$HERE/guard-git-identity.sh}"
SB="$(mktemp -d)" || exit 1
: "${SB:?}"
trap 'rm -rf -- "${SB:?}"' EXIT
export HOME="$SB/home"; mkdir -p "$HOME"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1" >&2; }
expect() { # name want-rc cmd...
  local n="$1" want="$2"; shift 2
  "$@" >/dev/null 2>"$SB/err"; local rc=$?
  if [ "$rc" = "$want" ]; then ok; else bad "$n (rc=$rc want=$want) $(head -c 200 "$SB/err")"; fi
}
# Identity tokens are assembled so this file carries no literal placeholder pairs
# on a command line.
PX="x"; BADMAIL="$PX@$PX"; REPO="$SB/repo"
git init -q "$REPO"; git -C "$REPO" config user.name "Real Person"; git -C "$REPO" config user.email "real@example.org"
pre() { # json for Bash command $1 in cwd $2
  python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[2],"tool_input":{"command":sys.argv[1]}}))' "$1" "${2:-$REPO}"
}
run_pre() { pre "$1" "${2:-$REPO}" | "$GUARD"; }
# --- --check: golden good / bad
expect "check good"        0 "$GUARD" --check "Real Person" "real@example.org"
expect "check noreply"     0 "$GUARD" --check "Claude" "noreply@anthropic.com"
expect "check bad x@x"     1 "$GUARD" --check "x" "$BADMAIL"
for e in a@b t@t test@example.com u@host.invalid u@local u@box.local u@localhost spec006@local \
         ai-agent@helixdevelopment.local catalogizer-dev@corp.com nodot@intranet; do
  expect "check bad $e" 1 "$GUARD" --check "Real Person" "$e"
done
expect "check empty name"  1 "$GUARD" --check "" "real@example.org"
expect "check no @"        1 "$GUARD" --check "Real Person" "realexample.org"
expect "check case-insens" 1 "$GUARD" --check "Real Person" "Test@Example.COM"
# --- PreToolUse: golden good
expect "pre good commit"   0 run_pre "git commit -m hello"
expect "pre non-git"       0 run_pre "ls -la"
# golden bad: via config
git -C "$REPO" config user.email "$BADMAIL"
expect "pre bad config email" 2 run_pre "git commit -m hello"
git -C "$REPO" config user.email "real@example.org"
expect "pre good again"    0 run_pre "git commit -m hello"
expect "pre bad --author"  2 run_pre "git commit --author='x <$BADMAIL>' -m hi"
expect "pre bad -c"        2 run_pre "git -c user.email=$BADMAIL commit -m hi"
expect "pre bad env"       2 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL git commit -m hi"
expect "pre bad committer env" 2 run_pre "GIT_COMMITTER_EMAIL=a@b git commit -m hi"
expect "pre bad export chain"  2 run_pre "export GIT_AUTHOR_EMAIL=$BADMAIL && git commit -m hi"
expect "pre bad config then commit" 2 run_pre "git config user.email $BADMAIL && git commit -m hi"
git init -q "$SB/other"; git -C "$SB/other" config user.name "Real Person"; git -C "$SB/other" config user.email a@b
expect "pre bad -C dir"    2 run_pre "git -C $SB/other commit -m hi"
expect "pre good -c override" 0 run_pre "git -c user.email=ok@example.org commit -m hi"
# carriers: identity text only mentioned
expect "carrier message"   0 run_pre "git commit -m 'was committed as x <$BADMAIL> by mistake'"
expect "carrier echo"      0 run_pre "echo 'x <$BADMAIL>' && ls"
expect "carrier comment"   0 run_pre "ls # git -c user.email=$BADMAIL commit"
expect "carrier grep"      0 run_pre "grep -rn '$BADMAIL' ."
expect "carrier trailer"   0 run_pre "git commit -m 'msg

Co-Authored-By: Claude <noreply@anthropic.com>'"
expect "carrier non-git word commit (bad cfg)" 0 run_pre "echo commit" "$SB/other"
expect "carrier non-git word merge (bad cfg)"  0 run_pre "man git-merge; cat commit" "$SB/other"
expect "non-json payload"  0 bash -c "echo notjson | '$GUARD'"
# --- real git hook path
HK="$REPO/.git/hooks/pre-commit"
printf '#!/bin/sh\nexec "%s" --git-hook\n' "$GUARD" >"$HK"; chmod +x "$HK"
echo a >"$REPO/f"; git -C "$REPO" add f
expect "hook good commit"  0 git -C "$REPO" commit -q -m ok
echo b >>"$REPO/f"; git -C "$REPO" add f
expect "hook bad config"   1 env GIT_AUTHOR_EMAIL="$BADMAIL" git -C "$REPO" commit -q -m no
expect "hook bad --author" 1 git -C "$REPO" commit -q --author="x <$BADMAIL>" -m no
expect "hook good retry"   0 git -C "$REPO" commit -q -m ok2
# --- check-range: golden bad then good
BR="$SB/br"; git init -q "$BR"; git -C "$BR" config user.name x; git -C "$BR" config user.email "$BADMAIL"
git -C "$BR" commit -q --allow-empty -m one
expect "range bad" 1 bash -c "cd '$BR' && '$GUARD' --check-range HEAD"
expect "range good" 0 bash -c "cd '$REPO' && '$GUARD' --check-range HEAD"
expect "range bad rev" 3 bash -c "cd '$REPO' && '$GUARD' --check-range nosuchrev..HEAD"
# --- rules file: unreadable fails closed; custom rules honoured
expect "rules missing pre" 2 bash -c "pre='{}'; echo \"\$pre\" | GIT_IDENTITY_RULES=$SB/none '$GUARD'"
printf 'deny-email *@corp.test\n' >"$SB/r.list"
expect "custom rule"  1 env GIT_IDENTITY_RULES="$SB/r.list" "$GUARD" --check "A B" "a@corp.test"
printf 'deny-email *@corp.test\nallow-email ok@corp.test\nallow-email me@intranet\n' >"$SB/r2.list"
expect "allow beats deny"   0 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "ok@corp.test"
expect "allow beats no-dot" 0 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "me@intranet"
expect "deny still applies" 1 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "bad@corp.test"
expect "custom ok"    0 env GIT_IDENTITY_RULES="$SB/r.list" "$GUARD" --check "A B" "a@fine.example"
expect "hint"         0 "$GUARD" --install-global-hint
expect "usage"       64 "$GUARD" --bogus
printf 'passed %d failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
