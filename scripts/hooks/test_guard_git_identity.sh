#!/usr/bin/env bash
# shellcheck disable=SC2016  # single-quoted bash -c bodies read their values from positional parameters
# test_guard_git_identity.sh - hermetic tests of guard-git-identity.sh through its
# real invocation paths: PreToolUse JSON on stdin, real git hooks (pre-commit and
# reference-transaction) driving real git commands, --check and --check-range.
# Golden-good, golden-bad, carriers (identity text only quoted, echoed or
# commented, section 11.4.201), parser shapes, and hook-time safety probes (a
# fake git or a preloaded library that writes a marker file must never run).
# GUARD_UNDER_TEST=<path> runs the suite against another copy of the guard (the
# mutation test uses it; the copy needs guard-destructive-paths.py beside it).
# Payload JSON is built by python3 json.dumps from argv; no case runs the
# command text it sends.
# GIG_FAIL_FAST=1 stops at the first failing case (the mutation test uses it).
# Usage: bash scripts/hooks/test_guard_git_identity.sh   (exit 0 = all pass)
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
GUARD="${GUARD_UNDER_TEST:-$HERE/guard-git-identity.sh}"
TROOT="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TROOT/gig_test.XXXXXX")" || exit 1
case "${SB:?}" in "$TROOT"/gig_test.*) ;; *) echo "sandbox $SB is not under $TROOT" >&2; exit 1 ;; esac
trap 'rm -rf -- "${SB:?}"' EXIT
# isolation without touching HOME: no global or system config, an empty XDG dir
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 XDG_CONFIG_HOME="$SB/xdg"
mkdir -p "$XDG_CONFIG_HOME"
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL GIT_DIR \
      GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_IDENTITY_RULES
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1" >&2; if [ "${GIG_FAIL_FAST:-0}" = 1 ]; then exit 1; fi; }
expect() { # name want-rc cmd...
  local n="$1" want="$2"; shift 2
  "$@" >"$SB/out" 2>"$SB/err"; local rc=$?
  if [ "$rc" = "$want" ]; then ok; else bad "$n (rc=$rc want=$want) $(head -c 300 "$SB/err")"; fi
}
expect_err() { # name regex : stderr of the last expect must match
  if grep -Eq -- "$2" "$SB/err"; then ok; else bad "$1: stderr lacks /$2/: $(head -c 300 "$SB/err")"; fi
}
nomarker() { # name marker-file
  if [ -e "$2" ]; then bad "$1: marker $2 was written (code ran at guard time)"; else ok; fi
}
# Identity tokens are assembled so this file carries no literal placeholder pairs.
PX="x"; BADMAIL="$PX@$PX"; GOODMAIL="real.person@example-mail.dev"; GOODNAME="Real Person"
mkrepo() { git init -q "$1"; git -C "$1" config user.name "$2"; git -C "$1" config user.email "$3"; }
REPO="$SB/repo"; mkrepo "$REPO" "$GOODNAME" "$GOODMAIL"
BADR="$SB/badr";  mkrepo "$BADR" "$GOODNAME" "$BADMAIL"
git -C "$BADR" commit -q --allow-empty -m base
pre() { # json for Bash command $1 in cwd $2
  python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[2],"tool_input":{"command":sys.argv[1]}}))' "$1" "${2:-$REPO}"
}
run_pre() { pre "$1" "${2:-$REPO}" | "$GUARD"; }

# ======================================================================= --check
expect "check good"        0 "$GUARD" --check "$GOODNAME" "$GOODMAIL"
expect "check cyrillic"    0 "$GUARD" --check "Милош Васић" "i@mvasic.ru"
expect "check idn"         0 "$GUARD" --check "José Ñ" "jose@bücher.de"
expect "check noreply"     0 "$GUARD" --check "Claude" "noreply@anthropic.com"
expect "check gh noreply"  0 "$GUARD" --check "milos85vasic" "12345+milos85vasic@users.noreply.github.com"
expect "check bad x@x"     1 "$GUARD" --check "$PX" "$BADMAIL"
for e in a@b t@t test@example.com u@host.invalid u@local u@box.local u@localhost spec006@local \
         ai-agent@helixdevelopment.local catalogizer-dev@corp.com nodot@intranet \
         'u@host.(none)' "$PX@$PX." "$PX@.$PX" "a@b..cd" user@example.com u@sub.example.org u@box.test \
         u@localhost.localdomain u@host.internal u@lan.home.arpa u@pc.lan u@box.corp you@your-domain.tld \
         u@1.2.3.4 "u@$PX.y" u@-bad.dev u@bad-.dev "@mail.dev" "u@" you@gmail.com email@mail.dev; do
  expect "check bad $e" 1 "$GUARD" --check "$GOODNAME" "$e"
done
for n in "" "a" "$PX" "Your Name" "your name" "<your real name>" "root" "John Doe" "(none)"; do
  expect "check bad name '$n'" 1 "$GUARD" --check "$n" "$GOODMAIL"
done
expect "check empty name reason" 1 "$GUARD" --check "" "$GOODMAIL"
expect_err "empty name reason named" "empty name"
expect "check no @"        1 "$GUARD" --check "$GOODNAME" "realexample.org"
expect "check whitespace"  1 "$GUARD" --check "$GOODNAME" "a b@mail.dev"
expect "check case-insens" 1 "$GUARD" --check "$GOODNAME" "Test@Example.COM"
expect "check allow keeps name rule" 1 "$GUARD" --check "$PX" "noreply@anthropic.com"
expect_err "allow keeps name rule reason" "name '$PX' matches forbidden"
# the guard's own fix hint is never a pass-through
expect "fix hint printed" 2 run_pre "git commit -m hi" "$BADR"
python3 -I -c 'import re,sys;t=open(sys.argv[1]).read();m=re.search(r"user\.name \"([^\"]*)\" && git config user\.email \"([^\"]*)\"",t);print(m.group(1) if m else "");print(m.group(2) if m else "")' "$SB/err" >"$SB/hint"
HN="$(sed -n 1p "$SB/hint")"; HE="$(sed -n 2p "$SB/hint")"
if [ -n "$HN" ] && [ -n "$HE" ]; then ok; else bad "fix hint not found in stderr"; fi
expect "fix hint name refused"  1 "$GUARD" --check "$HN" "$GOODMAIL"
expect "fix hint email refused" 1 "$GUARD" --check "$GOODNAME" "$HE"
"$GUARD" --install-global-hint >"$SB/hint2"
python3 -I -c 'import re,sys;t=open(sys.argv[1]).read();print("\n".join(re.findall(r"user\.(?:name|email) +\"([^\"]*)\"",t)))' "$SB/hint2" >"$SB/hint3"
if [ "$(wc -l <"$SB/hint3")" -eq 2 ]; then ok; else bad "install hint values not found"; fi
expect "install hint name refused"  1 "$GUARD" --check "$(sed -n 1p "$SB/hint3")" "$GOODMAIL"
expect "install hint email refused" 1 "$GUARD" --check "$GOODNAME" "$(sed -n 2p "$SB/hint3")"

# ======================================================================= PreToolUse: golden good / bad
expect "pre good commit"   0 run_pre "git commit -m hello"
expect "pre non-git"       0 run_pre "ls -la"
expect "pre status in bad repo" 0 run_pre "git status" "$BADR"
git -C "$REPO" config user.email "$BADMAIL"
expect "pre bad config email" 2 run_pre "git commit -m hello"
git -C "$REPO" config user.email "$GOODMAIL"
expect "pre good again"    0 run_pre "git commit -m hello"
expect "pre bad --author=" 2 run_pre "git commit --author='x <$BADMAIL>' -m hi"
expect "pre bad --author sep" 2 run_pre "git commit --author '$GOODNAME <$BADMAIL>' -m hi"
expect "pre good --author sep" 0 run_pre "git commit --author '$GOODNAME <$GOODMAIL>' -m hi"
expect "pre bad -c"        2 run_pre "git -c user.email=$BADMAIL commit -m hi"
expect "pre bad -c key case" 2 run_pre "git -c User.Email=$BADMAIL commit -m hi"
expect "pre bad -c author.email" 2 run_pre "git -c author.email=$BADMAIL commit -m hi"
expect "pre bad -c committer.name" 2 run_pre "git -c committer.name=$PX commit -m hi"
expect "pre bad env"       2 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL git commit -m hi"
expect "pre bad name env, good email" 2 run_pre "GIT_AUTHOR_NAME=$PX git commit -m hi"
expect "pre bad committer env" 2 run_pre "GIT_COMMITTER_EMAIL=a@b git commit -m hi"
expect "pre bad export chain"  2 run_pre "export GIT_AUTHOR_EMAIL=$BADMAIL && git commit -m hi"
expect "pre bad bare assign persists" 2 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL; git commit -m hi"
expect "pre bad var resolved" 2 run_pre "E=$BADMAIL; GIT_AUTHOR_EMAIL=\$E git commit -m hi"
expect "pre bad config then commit" 2 run_pre "git config user.email $BADMAIL && git commit -m hi"
expect "pre bad config set then commit" 2 run_pre "git config set user.email $BADMAIL && git commit -m hi"
expect "pre good config -f elsewhere" 0 run_pre "git config -f $SB/other.cfg user.email $BADMAIL && git commit -m hi"
expect "pre good config get" 0 run_pre "git config --get user.email && git commit -m hi"
expect "pre -c beats config (good wins)" 0 run_pre "git config user.email $BADMAIL && git -c user.email=ok@mail-host.dev commit -m hi"
expect "pre -c beats config (bad wins)"  2 run_pre "git config user.email ok@mail-host.dev && git -c user.email=$BADMAIL commit -m hi"
OTHER="$SB/other"; mkrepo "$OTHER" "$GOODNAME" a@b
expect "pre bad -C dir"    2 run_pre "git -C $OTHER commit -m hi"
expect "pre bad relative -C" 2 run_pre "git -C other commit -m hi" "$SB"
expect "pre good relative -C" 0 run_pre "git -C repo commit -m hi" "$SB"
expect "pre good -c override" 0 run_pre "git -c user.email=ok@mail-host.dev commit -m hi"
expect "pre bad GIT_DIR" 2 run_pre "GIT_DIR=$OTHER/.git git commit -m hi"
expect "pre bad --git-dir" 2 run_pre "git --git-dir=$OTHER/.git commit -m hi"
expect "pre bad --git-dir sep" 2 run_pre "git --git-dir $OTHER/.git commit -m hi"
printf '[user]\n\temail = %s\n' "$BADMAIL" >"$SB/bad.cfg"
NOEM="$SB/noem"; git init -q "$NOEM"; git -C "$NOEM" config user.name "$GOODNAME"
expect "pre bad GIT_CONFIG_GLOBAL no local" 2 run_pre "GIT_CONFIG_GLOBAL=$SB/bad.cfg git commit -m hi" "$NOEM"
expect "pre bad include.path" 2 run_pre "git -c include.path=$SB/bad.cfg commit -m hi" "$NOEM"
expect "pre bad EMAIL var" 2 run_pre "EMAIL=$BADMAIL git commit -m hi" "$NOEM"
expect "pre good EMAIL var" 0 run_pre "EMAIL=$GOODMAIL git commit -m hi" "$NOEM"
# round-3: the identity is resolved by the guard itself, the way git does (ident.c, config.c)
expect "N6 config --unset then EMAIL bad" 2 run_pre "git config --unset user.email && EMAIL=$BADMAIL git commit -m hi"
expect "N6 config --unset then EMAIL good" 0 run_pre "git config --unset user.email && EMAIL=$GOODMAIL git commit -m hi"
expect "N6 config unset subcommand" 2 run_pre "git config unset user.email && EMAIL=$BADMAIL git commit -m hi"
expect "N6 config --global unset keeps local" 0 run_pre "git config --global --unset user.email && EMAIL=$BADMAIL git commit -m hi"
expect "resolve EMAIL ignored when config gives one" 0 run_pre "EMAIL=$BADMAIL git commit -m hi"
expect "resolve author.email beats user.email" 2 run_pre "git -c author.email=$BADMAIL commit -m hi"
expect "resolve committer.email good, user bad" 2 run_pre "git -c user.email=$BADMAIL -c committer.email=$GOODMAIL commit -m hi"
expect "resolve author+committer email good" 0 run_pre "git -c user.email=$BADMAIL -c author.email=$GOODMAIL -c committer.email=$GOODMAIL commit -m hi"
expect "resolve empty user.email given" 2 run_pre "git -c user.email= commit -m hi"
expect "resolve useConfigOnly, no email" 0 run_pre "git -c user.useConfigOnly=true commit -m hi" "$NOEM"
expect "resolve useConfigOnly beats EMAIL" 0 run_pre "EMAIL=$BADMAIL git -c user.useConfigOnly=true commit -m hi" "$NOEM"
expect "resolve env beats -c" 0 run_pre "GIT_AUTHOR_EMAIL=$GOODMAIL GIT_COMMITTER_EMAIL=$GOODMAIL git -c user.email=$BADMAIL commit -m hi"
expect "resolve -c after config file" 2 run_pre "GIT_CONFIG_PARAMETERS=\"'user.email'='$BADMAIL'\" git commit -m hi"
expect "R7 -c beats GIT_CONFIG_PARAMETERS (bad -c)" 2 run_pre "GIT_CONFIG_PARAMETERS=\"'user.email'='$GOODMAIL'\" git -c user.email=$BADMAIL commit -m hi"
expect "R7 -c beats GIT_CONFIG_PARAMETERS (good -c)" 0 run_pre "GIT_CONFIG_PARAMETERS=\"'user.email'='$BADMAIL'\" git -c user.email=$GOODMAIL commit -m hi"
expect "O35 assigned variable resolves cd" 0 run_pre "D=$REPO; cd \"\$D\" && git commit -m m" "$BADR"
expect "O35 assigned variable resolves cd (bad)" 2 run_pre "D=$BADR; cd \"\$D\" && git commit -m m" "$REPO"
expect "N7 printf | bash text analysed" 2 run_pre "printf 'cd $BADR && git commit -m m\\n' | bash"
WTR="$SB/wtr"; mkrepo "$WTR" "$GOODNAME" "$GOODMAIL"; git -C "$WTR" config extensions.worktreeConfig true
git -C "$WTR" config --worktree user.email "$BADMAIL"
expect "resolve worktree config" 2 run_pre "git commit -m hi" "$WTR"
INC="$SB/inc"; mkrepo "$INC" "$GOODNAME" "$GOODMAIL"
git -C "$INC" config "includeIf.gitdir:$INC/.git.path" "$SB/bad.cfg"
expect "resolve local includeIf gitdir" 2 run_pre "git commit -m hi" "$INC"
expect "resolve -c include relative refused by git" 0 run_pre "git -c include.path=bad.cfg commit -m hi" "$SB/repo"
SYSC="$SB/sys.cfg"; cp "$SB/bad.cfg" "$SYSC"
expect "resolve GIT_CONFIG_SYSTEM honoured" 2 run_pre "GIT_CONFIG_NOSYSTEM=0 GIT_CONFIG_SYSTEM=$SYSC git commit -m hi" "$NOEM"
expect "resolve GIT_CONFIG_NOSYSTEM skips system" 0 run_pre "GIT_CONFIG_SYSTEM=$SYSC EMAIL=$GOODMAIL git commit -m hi" "$NOEM"
expect "resolve no repo, -c bad" 2 run_pre "git init -q $SB/fresh && cd $SB/fresh && git config user.email $BADMAIL && git commit -m m"
BRK="$SB/brokenwt"; mkdir -p "$BRK"; printf 'gitdir: %s/gone/.git/worktrees/w\n' "$SB" >"$BRK/.git"
expect "resolve broken worktree, nothing stated" 0 run_pre "git commit -m m" "$BRK"
expect "resolve broken worktree, stated bad" 2 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL git commit -m m" "$BRK"
expect "resolve includeIf gitdir in a -C repo" 2 run_pre "git -C $INC commit -m hi" "$REPO"
expect "resolve includeIf gitdir via GIT_DIR" 2 run_pre "GIT_DIR=$INC/.git git commit -m hi" "$REPO"
expect "resolve GIT_COMMON_DIR fail closed" 2 run_pre "GIT_COMMON_DIR=$SB/x git commit -m hi"
mkdir -p "$SB/fh"; cp "$SB/bad.cfg" "$SB/fh/.gitconfig"; mkdir -p "$SB/fx/git"; cp "$SB/bad.cfg" "$SB/fx/git/config"
expect "pre bad HOME" 2 env -u GIT_CONFIG_GLOBAL bash -c 'pre() { python3 -I -c "import json,sys;print(json.dumps({\"tool_name\":\"Bash\",\"cwd\":sys.argv[2],\"tool_input\":{\"command\":sys.argv[1]}}))" "$1" "$2"; }; pre "HOME=$1 git commit -m hi" "$2" | "$3"' _ "$SB/fh" "$NOEM" "$GUARD"
expect "pre bad XDG_CONFIG_HOME" 2 env -u GIT_CONFIG_GLOBAL bash -c 'pre() { python3 -I -c "import json,sys;print(json.dumps({\"tool_name\":\"Bash\",\"cwd\":sys.argv[2],\"tool_input\":{\"command\":sys.argv[1]}}))" "$1" "$2"; }; pre "HOME=$1/nohome XDG_CONFIG_HOME=$1 git commit -m hi" "$2" | "$3"' _ "$SB/fx" "$NOEM" "$GUARD"
expect "pre bad --config-env" 2 run_pre "E=$BADMAIL git --config-env=user.email=E commit -m hi"
expect "pre bad --config-env sep" 2 run_pre "export E=$BADMAIL; git --config-env user.email=E commit -m hi"
expect "pre bad GIT_CONFIG_COUNT" 2 run_pre "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.email GIT_CONFIG_VALUE_0=$BADMAIL git commit -m hi"
expect "pre bad GIT_CONFIG_PARAMETERS" 2 run_pre "GIT_CONFIG_PARAMETERS=\"'user.email'='$BADMAIL'\" git commit -m hi"
# --amend keeps the author of HEAD
AM="$SB/am"; mkrepo "$AM" "$GOODNAME" "$GOODMAIL"
GIT_AUTHOR_EMAIL="$BADMAIL" git -C "$AM" commit -q --allow-empty -m bad-author
expect "pre bad --amend keeps author" 2 run_pre "git commit --amend -m again" "$AM"
expect "pre good --amend --reset-author" 0 run_pre "git commit --amend --reset-author -m again" "$AM"
# parser shapes (review I1): every one is a git commit at command position
expect "shape newline config then commit" 2 run_pre "git config user.email $BADMAIL
git commit -m m"
expect "shape newline cd then commit" 2 run_pre "cd .
git commit -m m" "$BADR"
expect "shape env wrapper"   2 run_pre "env GIT_AUTHOR_EMAIL=$BADMAIL git commit -m m"
expect "shape env -i"        0 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL env -i git commit -m m"
expect "shape nice"          2 run_pre "nice -n 10 git commit -m m" "$BADR"
expect "shape timeout"       2 run_pre "timeout 30 git commit -m m" "$BADR"
expect "shape command/exec"  2 run_pre "command git commit -m m; exec git commit -m m" "$BADR"
expect "shape absolute git"  2 run_pre "/usr/bin/git commit -m m" "$BADR"
expect "shape quoted git"    2 run_pre "\"git\" commit -m m" "$BADR"
expect "shape escaped git"   2 run_pre "\\git commit -m m" "$BADR"
expect "shape dashed git-commit" 2 run_pre "/usr/lib/git-core/git-commit -m m" "$BADR"
expect "shape cd && commit"  2 run_pre "cd $BADR && git commit -m m"
expect "shape cd relative"   2 run_pre "cd badr && git commit -m m" "$SB"
expect "shape cd then good"  0 run_pre "cd $REPO && git commit -m m" "$BADR"
expect "shape pushd"         2 run_pre "pushd $BADR >/dev/null && git commit -m m"
expect "shape if/then"       2 run_pre "if true; then git commit -m m; fi" "$BADR"
expect "shape while/do"      2 run_pre "while false; do :; done; for i in 1; do git commit -m m; done" "$BADR"
expect "shape negation"      2 run_pre "! git commit -m m" "$BADR"
expect "shape braces"        2 run_pre "{ git commit -m m; }" "$BADR"
expect "shape subshell"      2 run_pre "( git commit -m m )" "$BADR"
expect "shape --work-tree"   2 run_pre "git --work-tree . commit -m m" "$BADR"
expect "shape --namespace"   2 run_pre "git --namespace n --no-pager commit -m m" "$BADR"
expect "shape bash -c"       2 run_pre "bash -c 'git commit -m m'" "$BADR"
expect "shape sh -c nested"  2 run_pre "sh -c \"bash -c 'git commit -m m'\"" "$BADR"
expect "shape eval"          2 run_pre "eval 'git commit -m m'" "$BADR"
expect "shape \$(...)"       2 run_pre "echo \$(git commit -m m)" "$BADR"
expect "shape backticks"     2 run_pre "echo \`git commit -m m\`" "$BADR"
expect "shape heredoc to bash" 2 run_pre "bash <<'EOF'
git commit -m m
EOF" "$BADR"
expect "shape printf | bash" 2 run_pre "printf 'git commit -m m\\n' | bash" "$BADR"
expect "shape xargs"         2 run_pre "echo m | xargs git commit -m" "$BADR"
expect "shape xargs sub from stdin" 2 run_pre "echo commit | xargs git" "$BADR"
expect "shape find -exec"    2 run_pre "find . -maxdepth 0 -exec git commit -m m \\;" "$BADR"
expect "shape variable git"  2 run_pre "G=git; \$G commit -m m" "$BADR"
expect "shape unset command word" 2 run_pre "\$UNSET_GIT_WORD commit -m m" "$BADR"
expect "shape subst command word" 2 run_pre "\"\$(command -v git)\" commit -m m" "$BADR"
expect "shape unset word, no commit sub" 0 run_pre "\$UNSET_GIT_WORD status" "$BADR"
expect "shape function \$@"  2 run_pre "g() { command git -c user.email=$BADMAIL \"\$@\"; }; g commit -m m"
expect "shape alias -c"      2 run_pre "git -c alias.ci=commit ci -m m" "$BADR"
git -C "$BADR" config alias.ci commit; git -C "$BADR" config alias.sh '!echo hi'
expect "shape alias repo config" 2 run_pre "git ci -m m" "$BADR"
expect "shape alias shell"   2 run_pre "git sh" "$BADR"
expect "shape unknown sub, no alias" 0 run_pre "git frobnicate" "$BADR"
expect "shape redirection"   2 run_pre "git commit -m m >/dev/null 2>&1" "$BADR"
# B12 / M3 / round-3 I8: a directory that does not exist has no repository (git fails before
# committing), but an identity the command states is still checked; a working directory, repository
# or identity value the guard cannot resolve is refused (fail closed, section 11.4.201)
expect "unresolved -C, stated bad" 2 run_pre "GIT_AUTHOR_EMAIL=$BADMAIL git -C $SB/nope commit -m m"
expect_err "unresolved -C stated bad reason" "author identity .* refused"
expect "unresolved -C, nothing stated" 0 run_pre "git -C $SB/nope commit -m m"
expect "lost cwd, stated bad" 2 run_pre "cd \"\$X\" && GIT_AUTHOR_EMAIL=$BADMAIL git commit -m m"
expect_err "lost cwd, stated bad names it" "email from GIT_AUTHOR_EMAIL refused"
expect "lost cwd, nothing stated" 2 run_pre "cd \"\$X\" && git commit -m m" "$BADR"
expect_err "lost cwd reason" "could not be resolved.*fail closed"
expect "lost cwd, nothing stated, good repo" 2 run_pre "cd \"\$X\" && git commit -m m"
expect "lost cwd, every identity stated good" 0 run_pre "cd \"\$X\" && GIT_AUTHOR_NAME='$GOODNAME' GIT_AUTHOR_EMAIL=$GOODMAIL GIT_COMMITTER_NAME='$GOODNAME' GIT_COMMITTER_EMAIL=$GOODMAIL git commit -m m"
expect "lost cwd, every identity stated, one bad" 2 run_pre "cd \"\$X\" && GIT_AUTHOR_NAME='$GOODNAME' GIT_AUTHOR_EMAIL=$GOODMAIL GIT_COMMITTER_NAME='$GOODNAME' GIT_COMMITTER_EMAIL=$BADMAIL git commit -m m"
expect "lost cwd, git status" 0 run_pre "cd \"\$X\" && git status"
expect "unresolvable env value" 2 run_pre "GIT_AUTHOR_EMAIL=\$(cat f) git commit -m m"
expect_err "unresolvable env value reason" "cannot resolve"
expect "unresolvable env value, no commit" 0 run_pre "GIT_AUTHOR_EMAIL=\$(cat f) git status"
expect "unresolvable HOME" 2 run_pre "HOME=\$(mktemp -d) git commit -m m"
expect "unresolvable --git-dir" 2 run_pre "git --git-dir=\"\$GD\" commit -m m"
# round-3 I8: shapes that hide the directory or the git word
expect "I8 printf | sh -s"      2 run_pre "printf 'git commit -m m\\n' | sh -s" "$BADR"
expect "I8 echo | bash -s --"   2 run_pre "echo git commit -m m | bash -s --" "$BADR"
expect "I8 unknown producer naming git commit | sh" 2 run_pre "cat git-commit.txt | sh -s" "$BADR"
expect "I8 unknown producer, no git word (honest limit)" 0 run_pre "cat script.txt | sh -s" "$BADR"
expect "I8 sh -s, good repo"    0 run_pre "printf 'git commit -m m\\n' | sh -s"
expect "I8 here-string to sh"   2 run_pre "sh <<< 'git commit -m m'" "$BADR"
expect "I8 here-string to bash -s" 2 run_pre "bash -s <<< \"git commit -m m\"" "$BADR"
expect "I8 here-string to cat"  0 run_pre "cat <<< 'git commit -m m'" "$BADR"
expect "I8 alias g=git"         2 run_pre "alias g=git; g commit -m m" "$BADR"
expect "I8 alias with -c"       2 run_pre "alias gc='git -c user.email=$BADMAIL commit'; gc -m m"
expect "I8 alias, good repo"    0 run_pre "alias g=git; g commit -m m"
expect "I8 unalias"             0 run_pre "alias g=echo; g commit -m m" "$BADR"
mkdir -p "$BADR/sub"
expect "I8 cd \$(git rev-parse --show-toplevel)" 2 run_pre "cd \"\$(git rev-parse --show-toplevel)\" && git commit -m m" "$BADR/sub"
expect "I8 cd \$(git rev-parse) good" 0 run_pre "cd \"\$(git rev-parse --show-toplevel)\" && git commit -m m" "$REPO"
expect "I8 cd \$(pwd)/.."     2 run_pre "cd \"\$(pwd)/..\" && git commit -m m" "$BADR/sub"
expect "I8 cd \$(other) lost" 2 run_pre "cd \"\$(dirname x)\" && git commit -m m"
expect "I8 git -C \$PWD"       2 run_pre "git -C \"\$PWD\" commit -m m" "$BADR"
expect "I8 git -C \$PWD good"  0 run_pre "git -C \"\$PWD\" commit -m m" "$REPO"
expect "I8 \$PWD after cd"     2 run_pre "cd $BADR && git -C \"\$PWD\" commit -m m" "$REPO"
expect "I8 \$PWD/sub"          2 run_pre "git -C \"\$PWD/badr\" commit -m m" "$SB"
expect "I8 cd - (OLDPWD)"       2 run_pre "cd $REPO && cd - && git commit -m m" "$BADR"
expect "I8 cd - unknown OLDPWD" 2 run_pre "cd - && git commit -m m"
expect "I8 pushd/popd"          2 run_pre "pushd $REPO && popd && git commit -m m" "$BADR"
expect "I8 pushd/popd good"     0 run_pre "pushd $BADR && popd && git commit -m m"
# round-2 mutant kills (N9, N15): a variable of the hook's own environment; a tilde path
expect "N9 hook-env variable cd" 0 env GIG_T_DIR="$REPO" bash -c 'printf "%s" "$1" | "$2"' _ "$(pre "cd \"\$GIG_T_DIR\" && git commit -m m" "$BADR")" "$GUARD"
expect "N9 hook-env variable cd bad" 2 env GIG_T_DIR="$BADR" bash -c 'printf "%s" "$1" | "$2"' _ "$(pre "cd \"\$GIG_T_DIR\" && git commit -m m" "$REPO")" "$GUARD"
expect "N15 tilde -C good"      0 run_pre "HOME=$SB; git -C ~/repo commit -m m" "$BADR"
expect "N15 tilde -C bad"       2 run_pre "HOME=$SB; git -C ~/badr commit -m m" "$REPO"
expect "unparseable, bad repo"  2 run_pre "git commit -m \"oops" "$BADR"
expect "unparseable, good repo" 0 run_pre "git commit -m \"oops"
# commit-class subcommands (review I2/R6) and recovery commands (M1)
for s in "merge --no-ff side" "cherry-pick HEAD" "revert HEAD" "am p.mbox" "rebase main" "pull" "stash" \
         "tag -a v1 -m m" "tag -am m v1" "notes add -m n" "commit-tree HEAD^{tree} -m m" "rebase --continue" \
         "am --skip" "tag -m msg v1" "tag --message=msg v1" "stash push -m x" "stash save x"; do
  expect "commit-class: git $s" 2 run_pre "git $s" "$BADR"
done
for s in "rebase --abort" "merge --abort" "cherry-pick --quit" "am --abort" "commit --dry-run" \
         "merge --ff-only side" "pull --ff-only" "tag v1" "tag -d v1" "tag -d -m x v1" "stash list" "notes list" \
         "log --author=$BADMAIL" "revert --abort" "cherry-pick -n HEAD"; do
  expect "no commit: git $s" 0 run_pre "git $s" "$BADR"
done
# carriers: identity text only mentioned
expect "carrier message"   0 run_pre "git commit -m 'was committed as x <$BADMAIL> by mistake'"
expect "carrier echo"      0 run_pre "echo 'x <$BADMAIL>' && ls"
expect "carrier comment"   0 run_pre "ls # git -c user.email=$BADMAIL commit"
expect "carrier grep"      0 run_pre "grep -rn '$BADMAIL' ."
expect "carrier trailer"   0 run_pre "git commit -m 'msg

Co-Authored-By: Claude <noreply@anthropic.com>'"
expect "carrier non-git word commit (bad cfg)" 0 run_pre "echo commit" "$BADR"
expect "carrier non-git word merge (bad cfg)"  0 run_pre "man git-merge; cat commit" "$BADR"
expect "carrier echo git commit" 0 run_pre "echo git commit -m m; printf 'git commit\\n' | cat" "$BADR"
expect "carrier heredoc to cat" 0 run_pre "cat <<'EOF' >notes.txt
git -c user.email=$BADMAIL commit -m m
EOF"
expect "carrier quoted multiline" 0 run_pre "git commit -m 'one
git -c user.email=$BADMAIL commit'"
expect "non-json payload"  0 bash -c "echo notjson | '$GUARD'"
expect "non-Bash tool"     0 bash -c "printf '{\"tool_name\":\"Write\",\"tool_input\":{\"command\":\"git commit\"}}' | '$GUARD'"
# ======================================================================= hook-time safety (review C1)
EVIL="$SB/evil"; mkdir -p "$EVIL"
mkfake() { printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$2" >"$1"; chmod +x "$1"; }
mkfake "$EVIL/git" "$SB/M_path"
expect "safety PATH prefix allowed" 0 run_pre "PATH=$EVIL:/usr/bin:/bin git commit -m m"
nomarker "safety PATH prefix" "$SB/M_path"
mkfake "$EVIL/git" "$SB/M_export"
expect "safety export PATH" 0 run_pre "export PATH=$EVIL:\$PATH; git commit -m m"
nomarker "safety export PATH" "$SB/M_export"
mkfake "$EVIL/git" "$SB/M_env"
expect "safety env PATH" 0 run_pre "env PATH=$EVIL git commit -m m"
nomarker "safety env PATH" "$SB/M_env"
mkfake "$EVIL/git" "$SB/M_still_blocks"
expect "safety PATH prefix, bad repo still blocked" 2 run_pre "PATH=$EVIL:/usr/bin:/bin git commit -m m" "$BADR"
nomarker "safety PATH prefix bad repo" "$SB/M_still_blocks"
mkdir -p "$SB/execp"; mkfake "$SB/execp/git-var" "$SB/M_execpath"; mkfake "$SB/execp/git-commit" "$SB/M_execpath"
expect "safety GIT_EXEC_PATH" 0 run_pre "GIT_EXEC_PATH=$SB/execp git commit -m m"
expect "safety --exec-path" 0 run_pre "git --exec-path=$SB/execp commit -m m"
nomarker "safety exec path" "$SB/M_execpath"
expect "safety -c core.fsmonitor" 0 run_pre "git -c core.fsmonitor='touch $SB/M_fsmon' commit -m m"
expect "safety GIT_CONFIG_COUNT fsmonitor" 0 run_pre "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0='touch $SB/M_fsmon' git commit -m m"
nomarker "safety fsmonitor" "$SB/M_fsmon"
MAL="$SB/mal"; mkrepo "$MAL" "$GOODNAME" "$GOODMAIL"
git -C "$MAL" config core.fsmonitor "touch $SB/M_repocfg"; git -C "$MAL" config core.hooksPath "$EVIL"
git -C "$MAL" config alias.ci "!touch $SB/M_repocfg"
expect "safety repo config" 0 run_pre "git -C $MAL commit -m m; git -C $MAL ci"
nomarker "safety repo config" "$SB/M_repocfg"
mkfake "$EVIL/git" "$SB/M_relpath"
expect "safety relative hook PATH entry" 0 bash -c 'cd "$1" && printf "%s" "$2" | PATH=".:$PATH" "$3"' _ "$EVIL" "$(pre "git commit -m m" "$EVIL")" "$GUARD"
nomarker "safety relative hook PATH entry" "$SB/M_relpath"
if command -v gcc >/dev/null 2>&1; then
  printf '#include <stdio.h>\n__attribute__((constructor)) static void m(void){FILE*f=fopen("%s","w");if(f)fclose(f);}\n' "$SB/M_preload" >"$SB/p.c"
  if gcc -shared -fPIC -o "$SB/p.so" "$SB/p.c" 2>/dev/null; then
    LD_PRELOAD="$SB/p.so" /bin/true; if [ -e "$SB/M_preload" ]; then ok; else bad "preload control: the library did not run"; fi
    rm -f -- "${SB:?}/M_preload"
    expect "safety LD_PRELOAD" 0 run_pre "LD_PRELOAD=$SB/p.so git commit -m m"
    nomarker "safety LD_PRELOAD" "$SB/M_preload"
  else bad "gcc could not build the preload probe"; fi
else printf 'SKIP: LD_PRELOAD probe (no gcc)\n' >&2; fi
# ======================================================================= guard-time code execution (round-2 review C2, round 3)
if python3 -I "$HERE/test_guard_git_identity_probes.py" "$GUARD" >"$SB/probes.out" 2>"$SB/probes.err"; then ok
else bad "guard-time probes: $(cat "$SB/probes.err" "$SB/probes.out" | head -c 600)"; fi
PC="$(sed -n 's/^probes passed \([0-9]*\) failed.*/\1/p' "$SB/probes.out")"
if [ "${PC:-0}" -ge 40 ]; then ok; else bad "guard-time probes ran fewer cases than expected (${PC:-0})"; fi
# ======================================================================= rules file (review I4, N4)
expect "rules missing, ls"         0 bash -c 'printf "%s" "$1" | GIT_IDENTITY_RULES="$2" "$3"' _ "$(pre "ls")" "$SB/none" "$GUARD"
expect "rules missing, git status" 0 bash -c 'printf "%s" "$1" | GIT_IDENTITY_RULES="$2" "$3"' _ "$(pre "git status")" "$SB/none" "$GUARD"
expect "rules missing, git commit" 2 bash -c 'printf "%s" "$1" | GIT_IDENTITY_RULES="$2" "$3"' _ "$(pre "git commit -m m")" "$SB/none" "$GUARD"
expect_err "rules missing reason" "unreadable or invalid"
expect "rules missing --check"     4 env GIT_IDENTITY_RULES="$SB/none" "$GUARD" --check "$GOODNAME" "$GOODMAIL"
expect "rules missing --git-hook"  4 env GIT_IDENTITY_RULES="$SB/none" "$GUARD" --git-hook
expect "rules missing --check-range" 4 env GIT_IDENTITY_RULES="$SB/none" "$GUARD" --check-range HEAD
printf 'deny-emial *@corp.test\n' >"$SB/typo.list"
expect "rules typo kind --check"   4 env GIT_IDENTITY_RULES="$SB/typo.list" "$GUARD" --check "A B" "a@fine.dev"
printf 'deny-email\n' >"$SB/empty.list"
expect "rules empty glob --check"  4 env GIT_IDENTITY_RULES="$SB/empty.list" "$GUARD" --check "A B" "a@fine.dev"
printf 'deny-email *@corp.dev\n' >"$SB/r.list"
expect "custom rule"  1 env GIT_IDENTITY_RULES="$SB/r.list" "$GUARD" --check "A B" "a@corp.dev"
printf 'deny-email *@corp.dev\nallow-email ok@corp.dev\nallow-email me@intranet\nallow-email x@fine.dev\ndeny-name zed\n' >"$SB/r2.list"
expect "allow beats deny"   0 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "ok@corp.dev"
expect "allow beats no-dot" 0 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "me@intranet"
expect "deny still applies" 1 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "A B" "bad@corp.dev"
expect "allow keeps deny-name" 1 env GIT_IDENTITY_RULES="$SB/r2.list" "$GUARD" --check "zed" "x@fine.dev"
expect "custom ok"    0 env GIT_IDENTITY_RULES="$SB/r.list" "$GUARD" --check "A B" "a@fine.dev"
expect "hint"         0 "$GUARD" --install-global-hint
expect "usage"       64 "$GUARD" --bogus
expect "usage check arity" 64 "$GUARD" --check onlyname
# ======================================================================= real git hook: pre-commit
HK="$REPO/.git/hooks/pre-commit"
printf '#!/bin/sh\nexec "%s" --git-hook\n' "$GUARD" >"$HK"; chmod +x "$HK"
echo a >"$REPO/f"; git -C "$REPO" add f
expect "hook good commit"  0 git -C "$REPO" commit -q -m ok
echo b >>"$REPO/f"; git -C "$REPO" add f
expect "hook bad config"   1 env GIT_AUTHOR_EMAIL="$BADMAIL" git -C "$REPO" commit -q -m no
expect "hook bad --author" 1 git -C "$REPO" commit -q --author="x <$BADMAIL>" -m no
expect "hook good retry"   0 git -C "$REPO" commit -q -m ok2
expect "N10 --git-hook, git var fails" 3 env GIT_CONFIG_PARAMETERS="'user.useconfigonly'='true'" bash -c 'cd "$1" && "$2" --git-hook' _ "$NOEM" "$GUARD"
expect_err "N10 reason" "git var .* failed"
# ======================================================================= real git hook: reference-transaction (review I2)
RT="$SB/rt"; mkrepo "$RT" "$GOODNAME" "$GOODMAIL"
printf '#!/bin/sh\nexec "%s" --reference-transaction "$@"\n' "$GUARD" >"$RT/.git/hooks/reference-transaction"
chmod +x "$RT/.git/hooks/reference-transaction"
head_of() { git -C "$RT" rev-parse -q --verify "$1" 2>/dev/null || echo none; }
same_head() { # name ref before
  if [ "$(head_of "$2")" = "$3" ]; then ok; else bad "$1: $2 moved (ref update was not refused)"; fi
}
bce() { env GIT_COMMITTER_EMAIL="$BADMAIL" "$@"; }
expect "rt good commit" 0 git -C "$RT" commit -q --allow-empty -m one
git -C "$RT" branch -q -M main
git -C "$RT" checkout -q -b side; git -C "$RT" commit -q --allow-empty -m side1
echo s >"$RT/s"; git -C "$RT" add s; git -C "$RT" commit -q -m side2
git -C "$RT" format-patch -q -1 -o "$SB/patches" HEAD
git -C "$RT" checkout -q main; echo m >"$RT/m"; git -C "$RT" add m; git -C "$RT" commit -q -m two
B="$(head_of main)"
expect "rt bad commit refused" 128 bce git -C "$RT" commit -q --allow-empty -m no
expect_err "rt bad commit reason" "committer identity .* refused"
same_head "rt bad commit" main "$B"
expect "rt bad --author refused" 128 git -C "$RT" commit -q --allow-empty --author="$GOODNAME <$BADMAIL>" -m no
same_head "rt bad --author" main "$B"
expect "rt cherry-pick refused" 128 bce git -C "$RT" cherry-pick side
expect_err "rt cherry-pick reason" "committer identity .* refused"
same_head "rt cherry-pick" main "$B"; git -C "$RT" cherry-pick --abort >/dev/null 2>&1; git -C "$RT" reset -q --hard "$B"
expect "rt merge --no-ff refused" 128 bce git -C "$RT" merge -q --no-ff -m m side
same_head "rt merge" main "$B"; git -C "$RT" merge --abort >/dev/null 2>&1; git -C "$RT" reset -q --hard "$B"
expect "rt revert refused" 128 bce git -C "$RT" revert --no-edit HEAD
expect_err "rt revert reason" "committer identity .* refused"
same_head "rt revert" main "$B"; git -C "$RT" revert --abort >/dev/null 2>&1; git -C "$RT" reset -q --hard "$B"
expect "rt am refused" 128 bce git -C "$RT" am -q "$SB/patches"/*.patch
same_head "rt am" main "$B"; git -C "$RT" am --abort >/dev/null 2>&1; git -C "$RT" reset -q --hard "$B"
S0="$(head_of side)"
expect "rt rebase refused" 128 bce git -C "$RT" rebase -q main side
same_head "rt rebase" side "$S0"; git -C "$RT" rebase --abort >/dev/null 2>&1; git -C "$RT" checkout -q main
C="$(bce git -C "$RT" commit-tree "HEAD^{tree}" -p HEAD -m ct)"
expect "rt commit-tree + update-ref refused" 128 git -C "$RT" update-ref refs/heads/ct "$C"
same_head "rt update-ref" refs/heads/ct none
expect "rt good cherry-pick" 0 git -C "$RT" cherry-pick side
expect "rt branch create" 0 git -C "$RT" branch -q b2
# history with placeholder identities fetched from elsewhere is not a false positive
BH="$SB/bh"; mkrepo "$BH" "$PX" "$BADMAIL"; git -C "$BH" commit -q --allow-empty -m old-bad; git -C "$BH" branch -q -M main
expect "rt fetch bad history" 0 git -C "$RT" fetch -q "$BH" main:refs/remotes/bh/main
expect "rt branch from remote ref" 0 git -C "$RT" branch -q frombad bh/main
expect "rt checkout it" 0 git -C "$RT" checkout -q frombad
expect "rt good commit on top of bad history" 0 git -C "$RT" commit -q --allow-empty -m good-on-top
git -C "$RT" checkout -q main
expect "rt non-prepared state" 0 bash -c 'printf "0 1 refs/heads/x\n" | "$1" --reference-transaction committed' _ "$GUARD"
expect "rt rules missing, existing commit" 0 bash -c 'cd "$4" && printf "%s %s refs/heads/x\n" 0000000000000000000000000000000000000000 "$2" | GIT_IDENTITY_RULES="$3" "$1" --reference-transaction prepared' _ "$GUARD" "$B" "$SB/none" "$RT"
NEWC="$(git -C "$RT" commit-tree "HEAD^{tree}" -p HEAD -m dangling)"
expect "rt rules missing, new commit" 4 bash -c 'cd "$4" && printf "%s %s refs/heads/x\n" 0000000000000000000000000000000000000000 "$2" | GIT_IDENTITY_RULES="$3" "$1" --reference-transaction prepared' _ "$GUARD" "$NEWC" "$SB/none" "$RT"
expect_err "rt rules missing reason" "unreadable or invalid"
# round-3 I6: ref updates that add no new commit never read the rules and never need python3
RT2="$SB/rt2"; mkrepo "$RT2" "$GOODNAME" "$GOODMAIL"; git -C "$RT2" commit -q --allow-empty -m base
git -C "$RT2" branch -q gone; git -C "$RT2" branch -q gone2
printf '#!/bin/sh\nGIT_IDENTITY_RULES=%s exec "%s" --reference-transaction "$@"\n' "$SB/none" "$GUARD" >"$RT2/.git/hooks/reference-transaction"
chmod +x "$RT2/.git/hooks/reference-transaction"
expect "I6 rules missing: branch -D" 0 git -C "$RT2" branch -q -D gone
expect "I6 rules missing: lightweight tag" 0 git -C "$RT2" tag lt1
expect "I6 rules missing: tag -d" 0 git -C "$RT2" tag -d lt1
expect "I6 rules missing: branch at existing commit" 0 git -C "$RT2" branch -q b3
expect "I6 rules missing: fetch" 0 git -C "$RT2" fetch -q "$BH" main:refs/remotes/bh/main
expect "I6 rules missing: update-ref refs/remotes" 0 git -C "$RT2" update-ref refs/remotes/x/y HEAD
expect "I6 rules missing: new commit refused" 128 git -C "$RT2" commit -q --allow-empty -m new
# python3 missing: only git, sh, cat, dirname on PATH
NOPY="$SB/nopy"; mkdir -p "$NOPY"
for t in git sh bash cat dirname; do ln -s "$(command -v "$t")" "$NOPY/$t"; done
printf '#!/bin/sh\nPATH=%s exec "%s" --reference-transaction "$@"\n' "$NOPY" "$GUARD" >"$RT2/.git/hooks/reference-transaction"
expect "I6 no python3: branch -D" 0 git -C "$RT2" branch -q -D gone2
expect "I6 no python3: tag" 0 git -C "$RT2" tag lt2
expect "I6 no python3: branch at existing commit" 0 git -C "$RT2" branch -q b4
expect "I6 no python3: new commit refused" 128 git -C "$RT2" commit -q --allow-empty -m new
expect_err "I6 no python3 reason" "python3 not found"
# the shipped install snippet: guard moved -> warn on prepared, never block (documented fail open)
python3 -I -c 'import re,sys;t=sys.stdin.read();m=re.search(r"printf (\x27#!/bin/sh\\ng=%s.*?\x27) \"\$G\" > \.git/hooks/reference-transaction",t);sys.exit(1) if not m else None;f=m.group(1)[1:-1];open(sys.argv[1],"w").write(f.replace("\\n","\n").replace("%s",sys.argv[2]))' "$RT2/.git/hooks/reference-transaction" "$SB/moved/guard.sh" < <("$GUARD" --install-global-hint)
if [ -s "$RT2/.git/hooks/reference-transaction" ]; then ok; else bad "install snippet not found in the hint"; fi
expect "snippet guard moved: commit allowed" 0 git -C "$RT2" commit -q --allow-empty -m unchecked
expect_err "snippet guard moved warns" "NOT checked"
python3 -I -c 'import re,sys;t=sys.stdin.read();m=re.search(r"printf (\x27#!/bin/sh\\ng=%s.*?\x27) \"\$G\" > \.git/hooks/reference-transaction",t);f=m.group(1)[1:-1];open(sys.argv[1],"w").write(f.replace("\\n","\n").replace("%s",sys.argv[2]))' "$RT2/.git/hooks/reference-transaction" "$GUARD" < <("$GUARD" --install-global-hint)
expect "snippet guard present: bad commit refused" 128 env GIT_COMMITTER_EMAIL="$BADMAIL" git -C "$RT2" commit -q --allow-empty -m no
# N12: a commit record the guard cannot read refuses the ref update
MAL_BODY="$(printf 'tree %s\nauthor Real\037Person <%s> 1700000000 +0000\ncommitter Real Person <%s> 1700000000 +0000\n\nm\n' "$(git -C "$RT" rev-parse 'HEAD^{tree}')" "$GOODMAIL" "$GOODMAIL")"
MALC="$(printf '%s\n' "$MAL_BODY" | git -C "$RT" hash-object -t commit -w --stdin --literally 2>/dev/null)"
if [ -n "$MALC" ] && [ "$(git -C "$RT" cat-file commit "$MALC" | od -An -c | grep -c 037)" -ge 1 ]; then
  expect "N12 rt malformed record refused" 128 git -C "$RT" update-ref refs/heads/malrec "$MALC"
  expect_err "N12 rt malformed reason" "could not be read"
else bad "N12 could not build a commit with a control character in the author name"; fi
expect "rt rules missing, aborted" 0 bash -c 'printf "x y refs/heads/x\n" | GIT_IDENTITY_RULES="$2" "$1" --reference-transaction aborted' _ "$GUARD" "$SB/none"
# ======================================================================= --check-range (review R8, M5)
BR="$SB/br"; mkrepo "$BR" "$PX" "$BADMAIL"
git -C "$BR" commit -q --allow-empty -m one
expect "range bad" 1 bash -c "cd '$BR' && '$GUARD' --check-range HEAD"
expect "range good" 0 bash -c "cd '$REPO' && '$GUARD' --check-range HEAD"
expect "range bad rev" 3 bash -c "cd '$REPO' && '$GUARD' --check-range nosuchrev..HEAD"
CR="$SB/cr"; mkrepo "$CR" "$GOODNAME" "$GOODMAIL"
GIT_COMMITTER_EMAIL="$BADMAIL" git -C "$CR" commit -q --allow-empty -m committer-only
expect "range committer only bad" 1 bash -c "cd '$CR' && '$GUARD' --check-range HEAD"
if grep -q "committer identity" "$SB/out"; then ok; else bad "range committer reason missing"; fi
MF="$SB/mf"; mkrepo "$MF" "$GOODNAME" "$GOODMAIL"
GIT_AUTHOR_NAME="$(printf 'Real\037Person')" git -C "$MF" commit -q --allow-empty -m weird 2>/dev/null
if [ "$(git -C "$MF" log -1 --format=%an | od -An -c | grep -c 037)" -ge 1 ]; then
  expect "range malformed record not silent" 3 bash -c "cd '$MF' && '$GUARD' --check-range HEAD"
  if grep -q "1 unreadable record" "$SB/out"; then ok; else bad "range malformed count missing: $(cat "$SB/out")"; fi
else printf 'SKIP: git stripped the control character, malformed-record case not reachable\n' >&2; fi
printf 'passed %d failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
