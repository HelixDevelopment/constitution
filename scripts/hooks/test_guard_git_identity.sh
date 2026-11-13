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
# every PreToolUse payload of the suite and the guard's answer go to a corpus, so the
# python3-missing fallback can be checked against all of them (round 6, F3)
CORPUS="$SB/corpus.tsv"
run_pre() {
  local j rc; j="$(pre "$1" "${2:-$REPO}")"
  printf '%s\n' "$j" | "$GUARD"; rc=$?
  printf '%s\t%s\n' "$rc" "$j" >>"$CORPUS"; return "$rc"
}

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
python3 -I -c 'import re,sys;t=open(sys.argv[1]).read();m=re.search(r"-c user\.name=\"([^\"]*)\" -c user\.email=\"([^\"]*)\"",t);print(m.group(1) if m else "");print(m.group(2) if m else "")' "$SB/err" >"$SB/hint"
HN="$(sed -n 1p "$SB/hint")"; HE="$(sed -n 2p "$SB/hint")"
if [ -n "$HN" ] && [ -n "$HE" ]; then ok; else bad "fix hint not found in stderr"; fi
expect "fix hint name refused"  1 "$GUARD" --check "$HN" "$GOODMAIL"
expect "fix hint email refused" 1 "$GUARD" --check "$GOODNAME" "$HE"
"$GUARD" --install-global-hint >"$SB/hint2"
python3 -I -c 'import re,sys;t=open(sys.argv[1]).read();print("\n".join(re.findall(r"user\.(?:name|email) +\"([^\"]*)\"",t)))' "$SB/hint2" >"$SB/hint3"
if [ "$(wc -l <"$SB/hint3")" -eq 2 ]; then ok; else bad "install hint values not found"; fi
expect "install hint name refused"  1 "$GUARD" --check "$(sed -n 1p "$SB/hint3")" "$GOODMAIL"
expect "install hint email refused" 1 "$GUARD" --check "$GOODNAME" "$(sed -n 2p "$SB/hint3")"

printf '[user]\n\temail = %s\n' "$BADMAIL" >"$SB/bad.cfg"
# ======================================================================= PreToolUse: the stated-identity model
# A commit-class command is accepted only when its identity is stated in the
# command itself (-c, GIT_AUTHOR_*/GIT_COMMITTER_* literals, --author) and it runs
# in a plain literal directory that exists. Everything else is refused.
ID="-c user.name=\"$GOODNAME\" -c user.email=$GOODMAIL"
EV="GIT_AUTHOR_NAME=\"$GOODNAME\" GIT_AUTHOR_EMAIL=$GOODMAIL GIT_COMMITTER_NAME=\"$GOODNAME\" GIT_COMMITTER_EMAIL=$GOODMAIL"
RC="-c author.name=\"$GOODNAME\" -c author.email=$GOODMAIL -c committer.name=\"$GOODNAME\" -c committer.email=$GOODMAIL"
CID="-c committer.name=\"$GOODNAME\" -c committer.email=$GOODMAIL"
run_pre_env() { # VAR=value command [cwd]
  local v="$1" j rc; shift; j="$(pre "$1" "${2:-$REPO}")"
  printf '%s\n' "$j" | env "$v" "$GUARD"; rc=$?
  printf '%s\t%s\n' "$rc" "$j" >>"$CORPUS"; return "$rc"
}
NOEM="$SB/noem"; git init -q "$NOEM"; git -C "$NOEM" config user.name "$GOODNAME"
AUT="$SB/aut"; mkrepo "$AUT" "$GOODNAME" "$GOODMAIL"; git -C "$AUT" config author.email "$BADMAIL"
# --- golden good
expect "pre stated -c user"            0 run_pre "git $ID commit -m hello"
expect "pre stated env four"           0 run_pre "$EV git commit -m hello"
expect "pre stated exported env"       0 run_pre "export $EV && git commit -m hello"
expect "pre stated author/committer -c" 0 run_pre "git $RC commit -m hello" "$BADR"
expect "pre -c user beats file user.*" 0 run_pre "git $ID commit -m hello" "$BADR"
expect "pre -c author beats file author" 0 run_pre "git $RC commit -m hello" "$AUT"
expect "pre env beats file author"      0 run_pre "$EV git commit -m hello" "$AUT"
expect "pre non-git"                   0 run_pre "ls -la"
expect "pre read-only chain"           0 run_pre "git status --short && git log --oneline -1 && git diff HEAD" "$BADR"
expect "pre git -C literal"            0 run_pre "git -C $REPO $ID commit -m hi" "/"
expect "pre cd literal"                0 run_pre "cd $REPO && git $ID commit -m hi" "/"
expect "pre cd relative"               0 run_pre "cd repo && git $ID commit -m hi" "$SB"
expect "pre cd then git -C relative"   0 run_pre "cd $SB && git -C repo $ID commit -m hi" "/"
expect "pre --author good + committer" 0 run_pre "git $CID commit --author='$GOODNAME <$GOODMAIL>' -m hi"
expect "pre amend, committer stated"   0 run_pre "git $CID commit --amend --no-edit"
expect "pre cherry-pick, committer"    0 run_pre "git $CID cherry-pick abc123"
expect "pre rebase, committer"         0 run_pre "git $CID rebase main"
expect "pre tag -a, committer"         0 run_pre "git $CID tag -a v1 -m v1"
expect "pre lightweight tag"           0 run_pre "git tag v1"
expect "pre commit --dry-run"          0 run_pre "git commit --dry-run"
expect "pre merge --ff-only"           0 run_pre "git merge --ff-only origin/main"
expect "pre stash list"                0 run_pre "git stash list"
expect "pre heredoc message"           0 run_pre "git $ID commit -m \"\$(cat <<'EOF'
subject (with parens) and x@y
EOF
)\""
expect "pre -c plain alias"            0 run_pre "git $ID -c alias.ci=commit ci -m hi"
expect "pre unknown sub, no alias"     0 run_pre "git $ID frobnicate"
expect "pre var as git"                0 run_pre "G=git; \$G $ID commit -m hi"
expect "pre bash -c stated"            0 run_pre "bash -c 'git $ID commit -m hi'"
expect "pre loop then commit"          0 run_pre "for f in a b; do echo \$f; done && git $ID commit -m hi"
# --- golden bad: stated, but a placeholder
expect "pre bad -c user.email"         2 run_pre "git -c user.name=\"$GOODNAME\" -c user.email=$BADMAIL commit -m hi"
expect_err "pre bad -c reason"         "author email '$BADMAIL' \\(from -c user.email\\) refused"
expect "pre bad -c key case"           2 run_pre "git -c User.Name=\"$GOODNAME\" -c User.Email=$BADMAIL commit -m hi"
expect "pre bad -c author.email"       2 run_pre "git $ID -c author.email=$BADMAIL commit -m hi"
expect "pre bad -c committer.name"     2 run_pre "git $ID -c committer.name=$PX commit -m hi"
expect "pre bad env"                   2 run_pre "$EV GIT_AUTHOR_EMAIL=$BADMAIL git commit -m hi"
expect "pre bad export after good"     2 run_pre "export $EV && export GIT_COMMITTER_EMAIL=a@b && git commit -m hi"
expect "pre bad var resolved"          2 run_pre "E=$BADMAIL; git -c user.name=\"$GOODNAME\" -c user.email=\$E commit -m hi"
expect "pre bad --author"              2 run_pre "git $ID commit --author='x <$BADMAIL>' -m hi"
expect "pre bad --author sep"          2 run_pre "git $ID commit --author '$GOODNAME <$BADMAIL>' -m hi"
expect "pre bad empty name"            2 run_pre "git -c user.name= -c user.email=$GOODMAIL commit -m hi"
expect "pre bad alias with -c"         2 run_pre "git $ID -c alias.ci='-c user.email=$BADMAIL commit' ci -m hi"
# --- not stated
expect "pre plain commit"              2 run_pre "git commit -m hello"
expect_err "pre plain commit reason"   "author name of this commit is not stated"
expect "pre name only"                 2 run_pre "git -c user.name=\"$GOODNAME\" commit -m hi"
expect "pre author env only"           2 run_pre "GIT_AUTHOR_NAME=\"$GOODNAME\" GIT_AUTHOR_EMAIL=$GOODMAIL git commit -m hi"
expect_err "pre author env only reason" "committer name of this commit is not stated"
expect "pre bare assignment not exported" 2 run_pre "GIT_AUTHOR_NAME=\"$GOODNAME\"; GIT_AUTHOR_EMAIL=$GOODMAIL; GIT_COMMITTER_NAME=\"$GOODNAME\"; GIT_COMMITTER_EMAIL=$GOODMAIL; git commit -m hi"
expect "pre amend, nothing stated"     2 run_pre "git commit --amend --no-edit"
expect "pre merge"                     2 run_pre "git merge side"
expect "pre pull"                      2 run_pre "git pull"
expect "pre pull --rebase, author only" 2 run_pre "GIT_AUTHOR_NAME=\"$GOODNAME\" GIT_AUTHOR_EMAIL=$GOODMAIL git pull --rebase"
expect "pre revert"                    2 run_pre "git revert HEAD"
expect "pre stash"                     2 run_pre "git stash"
expect "pre notes add"                 2 run_pre "git notes add -m n"
expect "pre commit-tree"               2 run_pre "git commit-tree HEAD^{tree} -m ct"
expect "pre tag -a"                    2 run_pre "git tag -a v1 -m v1"
expect "pre fast-import"               2 run_pre "git $ID fast-import"
expect "pre dashed git-commit"         2 run_pre "git-commit -m hi"
expect "pre -c user, file author.email" 2 run_pre "git $ID commit -m hi" "$AUT"
expect_err "pre file author reason"    "a config file sets author.email, which overrides -c user.email"
expect "pre hook env overrides -c"     2 run_pre_env GIT_AUTHOR_EMAIL="$GOODMAIL" "git $ID commit -m hi"
expect_err "pre hook env reason"       "set in the hook environment"
expect "pre hook env, command states it" 0 run_pre_env GIT_AUTHOR_EMAIL="$GOODMAIL" "$EV git commit -m hi"
expect "pre env -i clears hook env"    0 run_pre_env GIT_AUTHOR_EMAIL="$BADMAIL" "env -i $EV git $RC commit -m hi"
# --- the directory must be a plain literal path that exists
expect "pre cd variable"               2 run_pre "D=$REPO; cd \"\$D\" && git $ID commit -m hi" "/"
expect_err "pre cd variable reason"    "not a plain literal path"
expect "pre cd toplevel/../bad (V11)"  2 run_pre "cd \"\$(git rev-parse --show-toplevel)/../badr\" && git $ID commit -m hi"
expect "pre cd -"                      2 run_pre "cd $BADR; cd $REPO; cd -; git $ID commit -m hi"
expect "pre pushd"                     2 run_pre "pushd $REPO && git $ID commit -m hi"
expect "pre subshell cd"               2 run_pre "(cd $REPO && git $ID commit -m hi)" "/"
expect "pre cd in loop"                2 run_pre "for d in $REPO; do cd \$d; git $ID commit -m hi; done"
expect "pre cd in pipe"                2 run_pre "cd $REPO | cat; git $ID commit -m hi" "/"
expect "pre cd backgrounded"           2 run_pre "cd $REPO & git $ID commit -m hi" "/"
expect "pre cd in if"                  2 run_pre "if true; then cd $REPO; fi; git $ID commit -m hi" "/"
expect "pre CDPATH (CD1)"              2 run_pre "CDPATH=$SB/cdp; cd repo && git $ID commit -m hi" "$SB"
expect "pre exported CDPATH (CD2)"     2 run_pre "export CDPATH=$SB/cdp && cd repo && git $ID commit -m hi" "$SB"
expect "pre cd ./ ignores CDPATH"      0 run_pre "CDPATH=$SB/cdp; cd ./repo && git $ID commit -m hi" "$SB"
expect "pre cd missing dir (WT1)"      2 run_pre "git worktree add $SB/wt1 && cd $SB/wt1 && git $ID commit -m hi"
expect "pre cd missing dir (CL1)"      2 run_pre "git clone -q $REPO $SB/cl1 && cd $SB/cl1 && git $ID commit -m hi" "/"
expect "pre git -C missing"            2 run_pre "git -C $SB/nosuch $ID commit -m hi"
expect "pre git -C variable"           2 run_pre "git -C \"\$D\" $ID commit -m hi"
expect "pre payload cwd missing"       2 run_pre "git $ID commit -m hi" "$SB/nosuch"
expect "pre lost dir, env, bad --author (V17)" 2 run_pre "cd \"\$X\" && $EV git commit --author='R <$BADMAIL>' -m hi"
expect "pre env, bad --author"         2 run_pre "$EV git commit --author='R <$BADMAIL>' -m hi"
expect "pre GIT_DIR"                   2 run_pre "GIT_DIR=$REPO/.git git $RC commit -m hi"
expect "pre --git-dir"                 2 run_pre "git --git-dir=$REPO/.git $RC commit -m hi"
expect "pre --work-tree sep"           2 run_pre "git --work-tree $REPO $RC commit -m hi"
expect "pre --bare"                    2 run_pre "git --bare $RC commit -m hi"
# --- unresolvable shapes
expect "pre UV1 \$(command -v git)"    2 run_pre "\$(command -v git) $ID commit -m hi"
expect_err "pre UV1 reason"            "command word .* cannot be resolved"
expect "pre UV2 \"\$(which git)\""     2 run_pre "\"\$(which git)\" $ID commit -m hi"
expect "pre UV3 \$'git'"               2 run_pre "\$'git' $ID commit -m hi"
expect "pre unknown \$GIT"             2 run_pre "\$GIT $ID commit -m hi"
expect "pre -c from \$(...)"           2 run_pre "git -c user.name=\"$GOODNAME\" -c user.email=\$(cat f) commit -m hi"
expect "pre env from unknown var"      2 run_pre "GIT_AUTHOR_EMAIL=\$E git $ID commit -m hi"
expect "pre subcommand expansion"      2 run_pre "git $ID \$SUB -m hi"
expect "pre sudo"                      2 run_pre "sudo git $ID commit -m hi"
expect "pre runuser"                   2 run_pre "runuser -u r -- git $ID commit -m hi"
expect "pre env -u"                    2 run_pre "env -u GIT_AUTHOR_EMAIL git $ID commit -m hi"
expect "pre xargs commit"              2 run_pre "echo m | xargs git $ID commit -m"
expect "pre find -exec commit"         2 run_pre "find . -maxdepth 0 -exec git $ID commit -m hi \\;"
expect "pre git function"              2 run_pre "git() { command git \"\$@\"; }; git $ID commit -m hi"
expect "pre source then commit"        2 run_pre ". ./env.sh && git $ID commit -m hi"
# the same refusals with the identity stated through the environment (no config read involved)
expect "pre git function, env stated"   2 run_pre "git() { :; }; $EV git commit -m hi"
expect "pre source, env stated"         2 run_pre ". ./env.sh && $EV git commit -m hi"
expect "pre cd missing dir, env stated" 2 run_pre "cd $SB/not-there && $EV git commit -m hi"
expect "pre --author search form, env stated" 2 run_pre "$EV git commit --author=Someone -m hi"
expect "pre env -i clears hook GIT_*"   0 run_pre_env GIT_AUTHOR_EMAIL="$BADMAIL" "env -i git $RC commit -m hi"
XB="$SB/xbin"; mkdir -p "$XB"; printf '#!/bin/sh\nexit 0\n' > "$XB/git-zzz"; chmod +x "$XB/git-zzz"
# round 6: an external git-<sub> has no ground truth, so it is commit-class (it was allowed before)
expect "pre external git-<sub> on hook PATH" 2 run_pre_env PATH="$XB:$PATH" "git zzz"
expect_err "pre external git-<sub> reason" "no ground truth"
expect "pre external git-<sub>, identity stated" 0 run_pre_env PATH="$XB:$PATH" "git $ID zzz"
expect "pre external git-<sub>, command changed PATH" 2 run_pre_env PATH="$XB:$PATH" "PATH=/usr/bin:/bin git zzz"
# kept round-3 paths, each with an unstated identity (or a value from the hook environment)
expect "pre commit inside \$(...), not stated" 2 run_pre "echo \"\$(git commit -m hi)\""
expect "pre printf piped to bash, not stated"  2 run_pre "printf 'git commit -m hi\n' | bash"
expect "pre printf piped to bash, stated"      0 run_pre "printf '%s\\n' '$EV git commit -m hi' | bash"
expect "pre tag -m is annotated, not stated"   2 run_pre "git tag -m msg v9"
expect "pre tag -d with -a is a delete"        0 run_pre "git tag -d -a v9"
expect "pre stash push, not stated"            2 run_pre "git stash push -m wip"
expect "pre identity from hook-env variable"   0 run_pre_env GN="$GOODNAME" "GIT_AUTHOR_NAME=\"\$GN\" GIT_AUTHOR_EMAIL=$GOODMAIL GIT_COMMITTER_NAME=\"\$GN\" GIT_COMMITTER_EMAIL=$GOODMAIL git commit -m hi"
expect "pre GIT_CONFIG_COUNT"          2 run_pre "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.email GIT_CONFIG_VALUE_0=$GOODMAIL git $ID commit -m hi"
expect "pre -c include.path"           2 run_pre "git -c include.path=$SB/bad.cfg $ID commit -m hi"
expect "pre -c includeIf (II1)"        2 run_pre "git -c includeIf.gitdir:/nonexistent/.path=$SB/bad.cfg $ID commit -m hi"
expect "pre AL1 ! alias"               2 run_pre "git $ID -c alias.ci='!git commit' ci -m hi"
expect_err "pre AL1 reason"            "shell alias"
git -C "$REPO" config alias.cish '!git commit'; git -C "$REPO" config alias.cib "-c user.email=$BADMAIL commit"
git -C "$REPO" config alias.cig commit
expect "pre config ! alias"            2 run_pre "git $ID cish -m hi"
expect "pre config alias bad -c"       2 run_pre "git $ID cib -m hi"
expect "pre config alias plain"        0 run_pre "git $ID cig -m hi"
expect "pre config alias after taint"  2 run_pre "make && git $ID cig -m hi"
expect "pre unparseable commit"        2 run_pre "git $ID commit -m \"unterminated"
expect "pre unparseable non-commit"    0 run_pre "echo \"unterminated"
expect "pre bash -c unstated"          2 run_pre "bash -c 'git commit -m hi'"
expect "pre eval unstated"             2 run_pre "eval git commit -m hi"
expect "pre printf | sh"               2 run_pre "printf 'git commit -m hi' | sh"
expect "pre here-string sh"            2 run_pre "sh <<< 'git commit -m hi'"
expect "pre heredoc to bash"           2 run_pre "bash <<'EOF'
git commit -m hi
EOF"
expect "pre trap body"                 2 run_pre "trap 'git commit -m hi' EXIT"
expect "pre shell alias"               2 run_pre "alias g=git; g commit -m hi"
expect "pre shell alias with bad -c"   2 run_pre "alias g=\"git -c user.email=$BADMAIL\"; g -c user.name=\"$GOODNAME\" commit -m hi"
expect "pre rebase --exec body"        2 run_pre "git $CID rebase -x 'git commit -m hi' main"
# --- config the command may change before git reads it (taint)
expect "pre CF1 config -f then -c user" 2 run_pre "git config -f .git/config author.email $BADMAIL && git $ID commit -m hi"
expect_err "pre CF1 reason"            "may have been changed earlier"
expect "pre CF2 config --file="        2 run_pre "git config --file=.git/config author.email $BADMAIL; git $ID commit -m hi"
expect "pre CF3 printf >> .git/config" 2 run_pre "printf '[author]\\n\\temail = $BADMAIL\\n' >> .git/config && git $ID commit -m hi"
expect "pre config write then -c user" 2 run_pre "git config author.email $BADMAIL && git $ID commit -m hi"
expect "pre config write, -c roles"    0 run_pre "git config author.email $BADMAIL && git $RC commit -m hi"
expect "pre checkout then -c user"     2 run_pre "git checkout -q -b x && git $ID commit -m hi"
expect "pre loop: later export"        2 run_pre "for i in 1 2; do git $ID commit -m hi; export GIT_AUTHOR_EMAIL=$BADMAIL; done"
expect "pre loop: later config write"  2 run_pre "for i in 1 2; do git $ID commit -m hi; git config author.email $BADMAIL; done"
expect "pre redirect elsewhere"        0 run_pre "echo hi > notes.txt && git $ID commit -m hi"
# --- carriers: identity text that is never run
expect "carrier echo"                  0 run_pre "echo 'git -c user.email=$BADMAIL commit -m m'"
expect "carrier comment"               0 run_pre "ls # git -c user.email=$BADMAIL commit"
expect "carrier quoted message"        0 run_pre "git $ID commit -m 'GIT_AUTHOR_EMAIL=$BADMAIL git commit'"
expect "carrier heredoc to cat"        0 run_pre "cat <<'EOF' >notes.txt
git -c user.email=$BADMAIL commit -m m
EOF"
expect "carrier grep"                  0 run_pre "grep -n 'git commit' README.md"
expect "non-json payload"  0 bash -c "echo notjson | '$GUARD'"
expect "non-Bash tool"     0 bash -c "printf '{\"tool_name\":\"Write\",\"tool_input\":{\"command\":\"git commit\"}}' | '$GUARD'"
# --- the splitter missing: a commit-class text is refused, other text allowed
NS="$SB/nosplit"; mkdir -p "$NS"; cp "$GUARD" "$NS/guard-git-identity.sh"; cp "$HERE/forbidden_git_identities.list" "$NS/"
expect "no splitter: commit refused"   2 bash -c 'printf "%s" "$1" | "$2"' _ "$(pre "git $ID commit -m hi")" "$NS/guard-git-identity.sh"
expect_err "no splitter reason"        "splitter could not be loaded"
expect "no splitter: ls allowed"       0 bash -c 'printf "%s" "$1" | "$2"' _ "$(pre "ls")" "$NS/guard-git-identity.sh"
# --- an unreadable config is not empty (V8)
UNR="$SB/unr"; mkrepo "$UNR" "$GOODNAME" "$GOODMAIL"; printf '[broken\n' >>"$UNR/.git/config"
expect "pre unreadable config, -c user" 2 run_pre "git $ID commit -m hi" "$UNR"
expect_err "pre unreadable config reason" "could not be read"
expect "pre unreadable config, -c roles" 0 run_pre "git $RC commit -m hi" "$UNR"
# ======================================================================= round 5: git's real option semantics (F1)
# Ground truth (git 2.53.0, recorded in docs/guides/git_identity_guard.md): the
# last of two conflicting options wins, an option that takes a value takes the
# next word even when it starts with "-", -h / --help anywhere stops the command,
# and an unknown or abbreviated option is refused (the guard cannot decide it).
# Run in $REPO with no identity stated: 0 = git creates nothing, 2 = it commits.
expect "F1 merge --ff-only --no-ff commits"      2 run_pre "git merge --ff-only --no-ff topic"
expect "F1 merge --no-ff --ff-only"              0 run_pre "git merge --no-ff --ff-only topic"
expect "F1 merge --squash --no-squash commits"   2 run_pre "git merge --squash --no-squash topic"
expect "F1 merge --no-squash --squash"           0 run_pre "git merge --no-squash --squash topic"
expect "F1 merge --no-commit --commit commits"   2 run_pre "git merge --no-commit --commit topic"
expect "F1 merge --commit --no-commit"           0 run_pre "git merge --commit --no-commit topic"
expect "F1 merge -m --ff-only is a message"      2 run_pre "git merge -m --ff-only topic"
expect "F1 merge -m --squash --no-ff"            2 run_pre "git merge -m --squash --no-ff topic"
expect "F1 merge --abort --no-abort commits"     2 run_pre "git merge --abort --no-abort topic"
expect "F1 merge --abort"                        0 run_pre "git merge --abort"
expect "F1 merge -X --ff-only is a value"        2 run_pre "git merge -X --ff-only topic"
expect "F1 merge abbreviation refused"           2 run_pre "git merge --ff-o topic"
expect_err "F1 abbreviation reason"              "spell"
expect "F1 merge unknown option refused"         2 run_pre "git merge --no-such-option topic"
expect "F1 cherry-pick -n --commit commits"      2 run_pre "git cherry-pick -n --commit topic"
expect "F1 cherry-pick --commit -n"              0 run_pre "git cherry-pick --commit -n topic"
expect "F1 cherry-pick --strategy-option -n"     2 run_pre "git cherry-pick --strategy-option -n topic"
expect "F1 cherry-pick -X -n"                    2 run_pre "git cherry-pick -X -n topic"
expect "F1 cherry-pick -xn bundle"               0 run_pre "git cherry-pick -xn topic"
expect "F1 revert --no-commit --commit commits"  2 run_pre "git revert --no-commit --commit HEAD"
expect "F1 revert -n"                            0 run_pre "git revert -n HEAD"
expect "F1 commit --dry-run --no-dry-run"        2 run_pre "git commit --dry-run --no-dry-run -m z"
expect "F1 commit -m -h is a message"            2 run_pre "git commit -m -h"
expect "F1 commit -m --dry-run is a message"     2 run_pre "git commit -m --dry-run"
expect "F1 commit -m --help is a message"        2 run_pre "git commit -m --help"
expect "F1 commit -am --dry-run"                 2 run_pre "git commit -am --dry-run"
expect "F1 commit -h later stops"                0 run_pre "git commit -m z -h"
expect "F1 commit -ah stops"                     0 run_pre "git commit -ah"
expect "F1 commit --dry abbreviation refused"    2 run_pre "git commit --dry -m z"
expect "F1 commit -- --dry-run is a path"        2 run_pre "git commit -m z -- --dry-run"
expect "F1 pull --ff-only --no-ff commits"       2 run_pre "git pull --ff-only --no-ff . topic"
expect "F1 pull --no-ff --ff-only"               0 run_pre "git pull --no-ff --ff-only . topic"
expect "F1 pull --rebase --ff-only"              0 run_pre "git pull --rebase --ff-only . topic"
expect "F1 rebase --onto takes --abort"          2 run_pre "git rebase --onto --abort main"
expect "F1 rebase --onto --abort, committer"     0 run_pre "git $CID rebase --onto --abort main"
expect "F1 tag -m takes -d: annotated"           2 run_pre "git tag -m -d v1"
expect_err "F1 tag refusal names the tagger"     "tagger"
expect "F1 tag -m x -d is a delete"              0 run_pre "git tag -m x -d v1"
expect "F1 tag -a --no-annotate"                 0 run_pre "git tag -a --no-annotate v1"
expect "F1 tag -e annotates"                     2 run_pre "git tag -e v1"
expect "F1 tag --trailer annotates"              2 run_pre "git tag --trailer=a:b v1"
expect "F1 tag -mx annotates"                    2 run_pre "git tag -mx v1"
expect "F1 tag --contains takes the next word"   0 run_pre "git tag --contains -d v1"
expect "F1 tag -c tag.gpgSign signs"             2 run_pre "git -c tag.gpgSign=true tag v1"
GPG="$SB/gpg"; mkrepo "$GPG" "$GOODNAME" "$GOODMAIL"; git -C "$GPG" config tag.gpgSign true
expect "F1 tag, config tag.gpgSign signs"        2 run_pre "git tag v1" "$GPG"
expect "F1 tag, config tag.gpgSign, --no-sign"   0 run_pre "git tag --no-sign v1" "$GPG"
# commit identity carried over or replaced (author from --amend / -C, --reset-author, --author)
expect "F1 amend --reset-author needs author"    2 run_pre "git $CID commit --amend --reset-author --no-edit"
expect "F1 amend --reset-author --no-reset-author" 0 run_pre "git $CID commit --amend --reset-author --no-reset-author --no-edit"
expect "F1 amend --no-amend needs author"        2 run_pre "git $CID commit --amend --no-amend -m z"
expect "F1 -C HEAD keeps the author"             0 run_pre "git $CID commit -C HEAD"
expect "F1 -CHEAD keeps the author"              0 run_pre "git $CID commit -CHEAD"
expect "F1 -C HEAD --no-reuse-message"           2 run_pre "git $CID commit -C HEAD --no-reuse-message -m z"
expect "F1 --author then --no-author"            2 run_pre "git $CID commit --author='$GOODNAME <$GOODMAIL>' --no-author -m z"
expect "F1 -m --amend is a message"              2 run_pre "git $CID commit -m --amend"
expect "F1 -m --author= is a message"            2 run_pre "git $CID commit -m '--author=$GOODNAME <$GOODMAIL>'"
# words the guard cannot read: an option position that comes from an expansion
expect "F1 commit option from an expansion"      2 run_pre "git $ID commit \"\$GIG_UNSET_VAR\" -m z"
expect "F1 commit -m from an expansion"          0 run_pre "git $ID commit -m \"\$GIG_UNSET_VAR\""
expect "F1 commit path with literal prefix"      0 run_pre "git $ID commit -m z src/\"\$GIG_UNSET_VAR\""
expect "F1 merge --ff-only, expansion word"      2 run_pre "git merge --ff-only \"\$GIG_UNSET_VAR\""
expect "F1 merge expansion, identity stated"     0 run_pre "git $ID merge \"\$GIG_UNSET_VAR\""
expect "F1 merge --ff-only, unquoted split"      2 run_pre "M='a --no-ff'; git merge --ff-only \$M"
expect "F1 rebase -x from an expansion"          2 run_pre "git $CID rebase -x \"\$GIG_UNSET_VAR\" main"
expect "F1 pull --rebase=false needs author"     2 run_pre "git $CID pull --rebase=false"
expect "F1 pull --rebase --no-rebase needs author" 2 run_pre "git $CID pull --rebase --no-rebase"
expect "F1 commit -- then a path, identity stated" 0 run_pre "git $ID commit -m z -- --dry-run"
expect "F1 rebase word from an expansion"         2 run_pre "git $CID rebase \"\$GIG_UNSET_VAR\" main"
expect "F1 --author as a separate word"           0 run_pre "git $CID commit --author '$GOODNAME <$GOODMAIL>' -m hi"
expect "F1 --author separate word, bad email"     2 run_pre "git $CID commit --author '$GOODNAME <$BADMAIL>' -m hi"
expect "F1 tag with no name lists"                 0 run_pre "git tag --sort=-creatordate"
expect "F1 tag -m with no name"                   0 run_pre "git tag -m x"
expect "F1 merge --ff-only --end-of-options word" 0 run_pre "git merge --ff-only --end-of-options \"\$GIG_UNSET_VAR\""
expect "F1 merge --ff-only --end-of-options unquoted" 0 run_pre "git merge --ff-only --end-of-options \$GIG_UNSET_VAR"
expect "F1 merge --ff-only, word reason"          2 run_pre "git merge --ff-only \"\$GIG_UNSET_VAR\""
expect_err "F1 expansion reason names end-of-options" "end-of-options"
# mutation-run follow-ups (W16, F11, F28, F31)
expect "F1 rebase taint refused, committer stated" 2 run_pre "GIT_COMMITTER_NAME=\"$GOODNAME\" GIT_COMMITTER_EMAIL=$GOODMAIL git rebase \$GIG_UNSET_VAR"
expect_err "F1 rebase taint reason" "cannot tell what git will do"
expect "F1 glob at word start may be an option" 2 run_pre "git merge --ff-only *t"
expect_err "F1 glob reason" "unquoted expansion or glob"
expect "F1 glob not at word start is no option" 0 run_pre "git merge --ff-only t*"
expect "F6 annotated tag unstated"          2 run_pre "git tag -a -m x v9"
expect_err "F6 tagger named" "tagger \\(committer\\)"
HD="$SB/hd"; mkrepo "$HD" "$GOODNAME" "$GOODMAIL"; git -C "$HD" commit -q --allow-empty -m base
HDC="$(git -C "$HD" commit-tree "HEAD^{tree}" -p HEAD -m detached)"; git -C "$HD" update-ref --no-deref HEAD "$HDC"
expect "F1 option table matches git" 0 bash -c 'python3 -I "$1" --check "$2"; rc=$?; [ "$rc" = 3 ] && exit 0; exit "$rc"' _ "$HERE/git_option_table.py" "$GUARD"
# ======================================================================= round 5: reviewer mutants R3-R8, R10, R14 (F2)
expect "R3 unset name is not stated"   2 run_pre "export $EV && unset GIT_AUTHOR_NAME && git commit -m hi" "$BADR"
expect_err "R3 reason"                 "author name of this commit is not stated"
expect "R4 --reset-author needs author" 2 run_pre "git $CID commit --amend --reset-author --no-edit"
expect "R5 set +a ends allexport"      2 run_pre "set -a; set +a; $EV; git commit -m hi" "$BADR"
expect "R5 set -a exports"             0 run_pre "set -a; $EV; git commit -m hi" "$BADR"
expect "R6 export -n unexports"        2 run_pre "export $EV && export -n GIT_AUTHOR_EMAIL && git commit -m hi" "$BADR"
expect "R7 unset email"                2 run_pre "export $EV && unset GIT_AUTHOR_EMAIL && git commit -m hi" "$BADR"
expect "R10 pull --rebase, committer"  0 run_pre "git $CID pull --rebase"
expect "R10 pull -r, committer"        0 run_pre "git $CID pull -r"
expect "R14 stash pop"                 0 run_pre "git stash pop"
expect "R14 stash apply"               0 run_pre "git stash apply"
mkdir -p "$SB/fakehome/gighome_proj"
expect "R8 cd ~/dir uses HOME"         0 bash -c 'printf "%s" "$1" | HOME="$2" "$3"' _ "$(pre "cd ~/gighome_proj && git $RC commit -m hi" "/")" "$SB/fakehome" "$GUARD"
expect "R8 cd ~/missing refused"       2 bash -c 'printf "%s" "$1" | HOME="$2" "$3"' _ "$(pre "cd ~/missing && git $RC commit -m hi" "/")" "$SB/fakehome" "$GUARD"
# ======================================================================= round 5: a compound command after the commit (F3)
expect "F3 if after the commit"        0 run_pre "cd $REPO && git $ID commit -m hi; if [ \$? -eq 0 ]; then echo ok; fi" "/"
expect "F3 cd inside if refused"       2 run_pre "if true; then cd $REPO; fi; git $ID commit -m hi" "/"
expect_err "F3 compound reason"        "compound command"
expect "F3 bash -c after a compound"    0 run_pre "if true; then :; fi; bash -c 'cd $REPO && git $ID commit -m hi'" "/"
expect "F3 cd after a loop refused"    2 run_pre "for f in a; do echo \$f; done; cd $REPO && git $ID commit -m hi" "/"
expect "F3 eval cd inside if refused"  2 run_pre "if true; then eval 'cd $REPO'; fi; git $ID commit -m hi" "/"
expect "F3 pipe reason"                2 run_pre "cd $REPO | cat; git $ID commit -m hi" "/"
expect_err "F3 pipe reason named"      "pipeline"
# ======================================================================= round 5: python3 missing in PreToolUse mode (F4)
NOPYP="$SB/nopyp"; mkdir -p "$NOPYP"
for t in sh bash cat dirname; do ln -s "$(command -v "$t")" "$NOPYP/$t"; done
pre "git $ID commit -m hi" >"$SB/p_commit.json"; pre "ls -la" >"$SB/p_ls.json"; pre "git status" >"$SB/p_status.json"
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"\\u0067it commit -m hi"}}' >"$SB/p_esc.json"
expect "F4 no python3: commit refused"  2 env PATH="$NOPYP" "$GUARD" <"$SB/p_commit.json"
expect_err "F4 no python3 reason"       "python3 not found"
expect "F4 no python3: ls allowed"      0 env PATH="$NOPYP" "$GUARD" <"$SB/p_ls.json"
expect "F4 no python3: git status"      0 env PATH="$NOPYP" "$GUARD" <"$SB/p_status.json"
expect "F4 no python3: escaped commit"  2 env PATH="$NOPYP" "$GUARD" <"$SB/p_esc.json"
# F3/F13 round 6: the fallback decodes JSON escapes before it reads the words
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"git\\tcommit -m hi"}}' >"$SB/p_tab.json"
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"git status\\n\\tcommit -m hi"}}' >"$SB/p_nl.json"
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"git\\tstatus"}}' >"$SB/p_tabst.json"
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"G=git; $G\\tci -m hi"}}' >"$SB/p_alias.json"
expect "R6 F3 no python3: tab before commit"     2 env PATH="$NOPYP" "$GUARD" <"$SB/p_tab.json"
expect "R6 F3 no python3: newline before commit" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_nl.json"
expect "R6 F3 no python3: tab before status"     0 env PATH="$NOPYP" "$GUARD" <"$SB/p_tabst.json"
expect "R6 F3 no python3: unknown git command"   2 env PATH="$NOPYP" "$GUARD" <"$SB/p_alias.json"
for w in "notes add -m x" "notes prune" "stash" "rebase main" "am x.patch" "merge x" "pull" "cherry-pick x" \
         "revert x" "tag -a -m m v" "commit-tree t" "replay --onto a b" "fast-import" "hash-object -w -t commit f" \
         "mktag" "replace --edit x" "ci -m x" "-c user.name=x commit"; do
  pre "git $w" >"$SB/p_w.json"
  expect "R6 F13 no python3: git $w" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_w.json"
done
for w in "status" "log -1" "diff" "show HEAD" "rev-parse HEAD" "ls-files" "branch -a"; do
  pre "git $w" >"$SB/p_w.json"
  expect "R6 F13 no python3: git $w allowed" 0 env PATH="$NOPYP" "$GUARD" <"$SB/p_w.json"
done
# each commit-class word on its own: the only git word is a safe form, the commit word follows a
# quoted git (gi''t) that no word scan sees (RV16)
for w in commit merge cherry-pick revert am rebase pull commit-tree tag stash notes replay fast-import \
         hash-object mktag replace; do
  pre "git status; gi''t $w x" >"$SB/p_w.json"
  expect "R6 F13 no python3: quoted git $w" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_w.json"
done
printf '{"tool_name":"Bash","cwd":"/","tool_input":{"command":"git status\\ncommit -m hi"}}' >"$SB/p_nl2.json"
expect "R6 F3 no python3: bare newline before commit" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_nl2.json"
printf '{"tool_name":"Bash","cwd":"/srv/git/repo","tool_input":{"command":"ls -la"}}' >"$SB/p_cwd.json"
expect "R6 F3 no python3: git in cwd only" 0 env PATH="$NOPYP" "$GUARD" <"$SB/p_cwd.json"
for c in '"$G" mktag' '${G} commit -m x' "\$G replay --onto a b"; do
  pre "$c" >"$SB/p_e.json"
  expect "R6 F3 no python3: expansion then commit word: $c" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_e.json"
done
pre "echo merge done" >"$SB/p_e.json"
expect "R6 F3 no python3: commit word, no git, no expansion" 0 env PATH="$NOPYP" "$GUARD" <"$SB/p_e.json"
# fetch, push, clone and grep take an option that names a program (class P): refused without python3
for w in "fetch" "push" "clone x y" "grep x" "remote add o ext::sh"; do
  pre "git $w" >"$SB/p_w.json"
  expect "R6 F13 no python3: git $w refused" 2 env PATH="$NOPYP" "$GUARD" <"$SB/p_w.json"
done
# ======================================================================= round 6: the commit-capability model
# A git command is commit-class unless the generated capability table (ground truth:
# real git in sandbox repositories, docs/qa/git_identity_guard/round6/) shows that
# its mode writes no commit and no tag object.
CAPEV="$HERE/../../docs/qa/git_identity_guard/round6/ground_truth.jsonl"
expect "R6 capability table matches the evidence" 0 python3 -I "$HERE/git_capability_table.py" --check "$GUARD" "$CAPEV"
if python3 -I "$HERE/test_guard_git_identity_gt.py" "$GUARD" "$CAPEV" >"$SB/gt.out" 2>&1; then ok
else bad "R6 ground truth disagrees with the guard: $(tail -n 5 "$SB/gt.out" | head -c 600)"; fi
GTC="$(sed -n 's/^gt cases \([0-9]*\) .*/\1/p' "$SB/gt.out")"
if [ "${GTC:-0}" -ge 273 ]; then ok; else bad "R6 ground truth replayed fewer cases than expected (${GTC:-0})"; fi
expect "R6 explain-git answers" 0 bash -c 'printf "%s\n" "{\"argv\": [\"notes\", \"prune\", \"-n\"], \"filecfg\": {}}" | "$1" --explain-git' _ "$GUARD"
if grep -q '"mode": "prune-dry"' "$SB/out"; then ok; else bad "R6 explain-git mode of notes prune -n: $(cat "$SB/out")"; fi
# F1 notes prune writes a notes commit (dry runs do not)
expect "R6 F1 notes prune"                 2 run_pre "git notes prune"
expect "R6 F1 notes prune -v"              2 run_pre "git notes prune -v"
expect "R6 F1 notes prune -n --no-dry-run" 2 run_pre "git notes prune -n --no-dry-run"
expect "R6 F1 notes --ref prune"           2 run_pre "git notes --ref commits prune"
expect "R6 F1 notes prune -n"              0 run_pre "git notes prune -n"
expect "R6 F1 notes prune --dry-run"       0 run_pre "git notes prune --dry-run"
expect "R6 F1 notes prune -nv"             0 run_pre "git notes prune -nv"
expect "R6 F1 notes prune stated"          0 run_pre "git $ID notes prune"
expect "R6 F1 notes list"                  0 run_pre "git notes list"
expect "R6 F1 notes expansion word"        2 run_pre "git notes \"\$SUBCMD\""
# F2 a program git runs (editor, pager, filter...) that may run a commit
EDR="$SB/edr"; mkrepo "$EDR" "$GOODNAME" "$GOODMAIL"; git -C "$EDR" config core.editor "sh ./ed.sh"
expect "R6 F2 sequence editor runs git commit"   2 run_pre "GIT_SEQUENCE_EDITOR=\"sed -i '1i exec git commit --allow-empty -m x'\" git $CID rebase -i main"
expect_err "R6 F2 reason"                         "runs a commit-class git command"
expect "R6 F2 -c sequence.editor runs git commit" 2 run_pre "git $CID -c sequence.editor=\"sed -i '1i exec git commit -m x'\" rebase -i main"
expect "R6 F2 -c core.editor script, committer only" 2 run_pre "git $CID -c core.editor=\"sh ./ed.sh\" commit --amend"
expect "R6 F2 -c core.editor script, both stated" 0 run_pre "git $ID -c core.editor=\"sh ./ed.sh\" commit --amend"
expect "R6 F2 inert editor, committer only"     0 run_pre "GIT_EDITOR=vim git $CID commit --amend"
expect "R6 F2 pager runs git commit"            2 run_pre "git -c core.pager=\"git commit -m x\" log"
expect "R6 F2 GIT_PAGER runs git commit"        2 run_pre "GIT_PAGER='git commit -m x' git log"
expect "R6 F2 editor from an expansion"         2 run_pre "GIT_EDITOR=\"\$X\" git $CID commit --amend"
expect "R6 F2 file core.editor script, committer only" 2 run_pre "git $CID commit --amend" "$EDR"
expect "R6 F2 file core.editor script, both stated"    0 run_pre "git $ID commit --amend" "$EDR"
expect "R6 F2 rebase --exec program, committer only"   2 run_pre "git $CID rebase --exec 'make test' main"
expect "R6 F2 rebase --exec program, both stated"      0 run_pre "git $ID rebase --exec 'make test' main"
expect "R6 F2 bisect run git commit"            2 run_pre "git bisect run sh -c 'git commit -m x'"
expect "R6 F2 bisect run plain"                 0 run_pre "git bisect run make test"
expect "R6 F2 submodule foreach git commit"     2 run_pre "git submodule foreach 'git commit -m x'"
expect "R6 F2 submodule foreach plain"          0 run_pre "git submodule foreach 'make test'"
# round 6 (class inventory, docs/qa/git_identity_guard/round6/README.md): options and config keys that
# name a program, on commands that do not commit themselves; ground truth: each one ran a placeholder commit
expect "R6 P1 fetch --upload-pack runs git commit"     2 run_pre "git fetch --upload-pack 'git commit -qam x; true' ."
expect_err "R6 P1 reason"                               "runs a commit-class git command"
expect "R6 P2 fetch --upload-pack= form"               2 run_pre "git fetch --upload-pack='git commit -qam x; true' ."
expect "R6 P3 fetch abbreviated --upload"              2 run_pre "git fetch --upload='git commit -qam x; true' ."
expect "R6 P4 ls-remote --upload-pack"                 2 run_pre "git ls-remote --upload-pack 'git commit -qam x; true' ."
expect "R6 P5 ls-remote --exec"                        2 run_pre "git ls-remote --exec='git commit -qam x; true' ."
expect "R6 P6 clone -u"                                2 run_pre "git clone -u 'git commit -qam x; true' . ../y"
expect "R6 P7 clone --upload-pack"                     2 run_pre "git clone --upload-pack='git commit -qam x; true' . ../y"
expect "R6 P8 push --receive-pack"                     2 run_pre "git push --receive-pack='git commit -qam x; true' . HEAD"
expect "R6 P9 push --exec"                             2 run_pre "git push --exec='git commit -qam x; true' . HEAD"
expect "R6 P10 send-pack --receive-pack"               2 run_pre "git send-pack --receive-pack='git commit -qam x; true' . HEAD"
expect "R6 P11 archive --exec"                         2 run_pre "git archive --exec='git commit -qam x; true' --remote=. HEAD"
expect "R6 P12 grep -O<pager>"                         2 run_pre "git grep -O'git commit -qam x; true' a"
expect "R6 P13 grep --open-files-in-pager="            2 run_pre "git grep --open-files-in-pager='git commit -qam x; true' a"
expect "R6 P14 difftool -x"                            2 run_pre "git $ID difftool -x 'git commit -qam x; true'"
expect "R6 P15 pull --upload-pack, both stated"        2 run_pre "git $ID pull --upload-pack='git commit -qam x; true' ."
expect "R6 P16 program option from an expansion"       2 run_pre "git fetch --upload-pack=\"\$P\" ."
expect_err "R6 P16 reason"                              "comes from an expansion"
expect "R6 P17 upload-pack program that is not git"   0 run_pre "git fetch --upload-pack=/srv/bin/upload ."
expect "R6 P18 --no-upload-pack allowed"               0 run_pre "git fetch --no-upload-pack ."
expect "R6 P19 after -- a word is not an option"       0 run_pre "git grep -e x -- '--open-files-in-pager=git commit'"
expect "R6 P20 grep -O without a value allowed"        0 run_pre "git grep -O a"
expect "R6 P21 grep -i -O bundled"                     2 run_pre "git grep -iO'git commit -qam x; true' a"
expect "R6 P22 -c remote.*.uploadpack"                 2 run_pre "git -c remote.o.url=. -c remote.o.uploadpack='git commit -qam x; true' fetch o"
expect "R6 P23 -c trailer.*.cmd"                       2 run_pre "git $ID -c trailer.t.cmd='git commit -qam x; true' commit --allow-empty -m m --trailer t=1"
expect "R6 P24 -c core.alternateRefsCommand"           2 run_pre "git -c core.alternateRefsCommand='git commit -qam x; true' fetch ."
expect "R6 P25 -c submodule.*.update !command"         2 run_pre "git $ID -c submodule.s.update='!git commit -qam x' submodule update"
expect "R6 P26 -c submodule.*.update=rebase allowed"   0 run_pre "git $ID -c submodule.s.update=rebase submodule update"
expect "R6 P27 ext:: transport"                        2 run_pre "git -c protocol.ext.allow=always fetch 'ext::sh -c git% commit% -qam% x'"
expect_err "R6 P27 reason"                              "ext::"
expect "R6 P28 ext:: transport, protocol default"      2 run_pre "git fetch 'ext::sh -c git% commit% -qam% x'"
expect "R6 P29 -c protocol.ext.allow=always"           2 run_pre "git -c protocol.ext.allow=always fetch origin"
expect "R6 P30 GIT_ALLOW_PROTOCOL with ext"            2 run_pre "GIT_ALLOW_PROTOCOL=ext:file git fetch origin"
expect "R6 P31 -c protocol.ext.allow=never allowed"    0 run_pre "git -c protocol.ext.allow=never fetch origin"
expect "R6 P32 plain fetch allowed"                    0 run_pre "git fetch origin"
expect "R6 P33 -c web.browser"                         2 run_pre "git -c web.browser='git commit -qam x' help -w log"
# round 6 discriminating tests: each pins one mechanism that another layer would otherwise mask
# (found by the targeted mutation run; README section 6)
expect "R6 D1 rebase --exec builtin without a row" 2 run_pre "git $RC rebase --exec 'git credential fill' main"
expect "R6 D2 rebase --exec stated commit refused" 2 run_pre "git $RC rebase --exec 'git $RC commit --allow-empty -m x' main"
expect_err "R6 D2 reason"                          "runs a commit-class git command"
expect "R6 D2 rebase --exec make allowed"          0 run_pre "git $RC rebase --exec 'make test' main"
expect "R6 D3 hook-env sequence editor commits"    2 run_pre_env GIT_SEQUENCE_EDITOR="sed -i '1i exec git commit --allow-empty -m injected'" "git $RC rebase -i main"
expect "R6 D3 hook-env sequence editor true"       0 run_pre_env GIT_SEQUENCE_EDITOR=true "git $RC rebase -i main"
expect "R6 D4 unreadable config, committer only"   2 run_pre "git $CID cherry-pick HEAD" "$UNR"
expect_err "R6 D4 reason"                          "cannot be read"
expect "R6 D4 unreadable config, both roles"       0 run_pre "git $RC cherry-pick HEAD" "$UNR"
expect "R6 D5 unreadable config, ff-only"          2 run_pre "git merge --ff-only topic" "$UNR"
expect "R6 D5 ff-only, autostash off by -c"        0 run_pre "git -c merge.autostash=false merge --ff-only topic" "$UNR"
expect "R6 D6 hash-object unknown type stated"     2 run_pre "git $ID hash-object -w --literally -t mytype f"
expect "R6 D7 unresolved word, hash-object"        2 run_pre "\"\$G\" hash-object -w -t commit f"
expect "R6 D7 unresolved word, bare mktag"         2 run_pre "\"\$G\" mktag"
expect "R6 D7 xargs git mktag"                     2 run_pre "printf x | xargs git mktag"
for w in replay fast-import hash-object mktag replace; do
  expect "R6 D7 unresolved word, $w"               2 run_pre "\"\$G\" $w x"
done
expect "R6 D7 echo mktag allowed"                  0 run_pre "echo mktag"
expect "R6 D8 tag -s, no message"                  2 run_pre "git tag -s v1"
expect "R6 D8 tag --sign, no message"              2 run_pre "git tag --sign v1"
expect "R6 D8 tag -u, no message"                  2 run_pre "git tag -u KEY v1"
expect "R6 D8 lightweight tag"                     0 run_pre "git tag v1"
expect "R6 D9 submodule update checkout, not a program" 0 run_pre "git $CID -c submodule.s.update=checkout cherry-pick HEAD"
expect "R6 D9 submodule update !command commits"   2 run_pre "git $CID -c submodule.s.update='!git commit -qam x' cherry-pick HEAD"
expect "R6 F2 filter process, both stated"      0 run_pre "git $ID -c filter.f.process=fp merge --no-edit topic"
expect "R6 F2 filter process runs commit"       2 run_pre "git $ID -c filter.f.clean='git commit -m x' add a"
# F4 autostash writes a stash commit; rebase --root writes a squash-onto commit
ASR="$SB/asr"; mkrepo "$ASR" "$GOODNAME" "$GOODMAIL"; git -C "$ASR" config merge.autostash true
expect "R6 F4 merge --ff-only --autostash"      2 run_pre "git merge --ff-only --autostash ffable"
expect "R6 F4 -c merge.autostash ff-only"       2 run_pre "git -c merge.autostash=true merge --ff-only ffable"
expect "R6 F4 file merge.autostash ff-only"     2 run_pre "git merge --ff-only ffable" "$ASR"
expect "R6 F4 --no-autostash ff-only"           0 run_pre "git merge --ff-only --no-autostash ffable" "$ASR"
expect "R6 F4 ff-only"                          0 run_pre "git merge --ff-only ffable"
expect "R6 F4 pull --ff-only --autostash"       2 run_pre "git pull --ff-only --autostash . ffable"
expect "R6 F4 rebase --autostash, committer"    2 run_pre "git $CID rebase --autostash main"
expect "R6 F4 rebase --autostash, both"         0 run_pre "git $ID rebase --autostash main"
expect "R6 F4 rebase --root, committer"         2 run_pre "git $CID rebase --root"
expect "R6 F4 rebase --root --onto, committer"  0 run_pre "git $CID rebase --root --onto main"
# F6 objects whose identity comes from the input
expect "R6 F6 hash-object -w -t commit"         2 run_pre "git hash-object -w -t commit obj"
expect "R6 F6 hash-object -w -t commit stated"  2 run_pre "git $ID hash-object -w -t commit obj"
expect_err "R6 F6 hash-object reason"           "from its input"
expect "R6 F6 hash-object -t tag -w"            2 run_pre "git hash-object -t tag -w --stdin"
expect "R6 F6 hash-object -w blob"              0 run_pre "git hash-object -w a"
expect "R6 F6 hash-object read"                 0 run_pre "git hash-object -t commit obj"
expect "R6 F6 hash-object unknown option"       2 run_pre "git hash-object -wt commit obj"
expect "R6 F6 mktag"                            2 run_pre "git mktag < obj"
expect "R6 F6 mktag stated"                     2 run_pre "git $ID mktag < obj"
expect "R6 F6 replace --edit"                   2 run_pre "git $ID replace --edit HEAD"
expect "R6 F6 replace --graft"                  0 run_pre "git replace --graft HEAD"
# F7 pull: --squash / --no-commit only with --no-rebase; config is not read
expect "R6 F7 pull --no-rebase --squash"        0 run_pre "git pull --no-rebase --squash . topic"
expect "R6 F7 pull --no-rebase --no-commit"     0 run_pre "git pull --no-rebase --no-commit . topic"
expect "R6 F7 pull --squash (may rebase)"       2 run_pre "git pull --squash . topic"
expect "R6 F7 -c pull.rebase is not trusted"    2 run_pre "git $CID -c pull.rebase=true pull . topic"
expect "R6 F7 pull --rebase, committer"         0 run_pre "git $CID pull --rebase . topic"
# F9 merge.ff from -c is not read (conservative); stash export writes only git's own identity
expect "R6 F9 -c merge.ff=only"                 2 run_pre "git -c merge.ff=only merge ffable"
expect "R6 F9 stash export --print"             0 run_pre "git stash export --print"
expect "R6 F9 stash import"                     0 run_pre "git stash import refs/exp"
# F10 the tables are compared with the hook's git version at run time
FG="$SB/fakegit"; mkdir -p "$FG"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = version ] && { echo "git version 9.9.9"; exit 0; }; done\nexec %s "$@"\n' "$(command -v git)" >"$FG/git"
chmod +x "$FG/git"
expect "R6 F10 other git: amend needs both roles" 2 run_pre_env PATH="$FG:$PATH" "git $CID commit --amend --no-edit"
expect_err "R6 F10 warning"                       "generated from git version"
expect "R6 F10 other git: ff-only checked"        2 run_pre_env PATH="$FG:$PATH" "git merge --ff-only ffable"
expect "R6 F10 other git: status still free"      0 run_pre_env PATH="$FG:$PATH" "git status"
expect "R6 F10 other git: both stated"            0 run_pre_env PATH="$FG:$PATH" "git $ID commit --amend --no-edit"
# F11 sequencer continuations commit
expect "R6 F11 rebase --continue"               2 run_pre "git rebase --continue"
expect "R6 F11 rebase --continue committer"     0 run_pre "git $CID rebase --continue"
expect "R6 F11 rebase --skip"                   2 run_pre "git rebase --skip"
expect "R6 F11 am --continue"                   2 run_pre "git am --continue"
expect "R6 F11 am --skip"                       2 run_pre "git am --skip"
expect "R6 F11 am --resolved"                   2 run_pre "git am --resolved"
expect "R6 F11 cherry-pick --skip"              2 run_pre "git cherry-pick --skip"
expect "R6 F11 revert --continue"               2 run_pre "git revert --continue"
expect "R6 F11 rebase --abort"                  0 run_pre "git rebase --abort"
expect "R6 F11 am --abort"                      0 run_pre "git am --abort"
# F12 a signed tag is annotated
expect "R6 F12 tag -s"                          2 run_pre "git tag -s -m m v1"
expect "R6 F12 tag --sign"                      2 run_pre "git tag --sign -m m v1"
expect "R6 F12 tag -u"                          2 run_pre "git tag -u KEY -m m v1"
expect "R6 F12 tag -s, committer"               0 run_pre "git $CID tag -s -m m v1"
# commands with no ground truth are commit-class (fail closed)
expect "R6 no ground truth: git credential"      2 run_pre "git credential fill"
expect_err "R6 no ground truth reason"           "no ground truth"
expect "R6 no ground truth: stated"              0 run_pre "git $ID credential fill"
expect "R6 read-only: checkout -b"               0 run_pre "git checkout -b nb"
expect "R6 read-only: worktree add"              0 run_pre "git worktree add ../wt main"
expect "R6 read-only: submodule status"          0 run_pre "git submodule status"
expect "R6 submodule update (config may merge)"  2 run_pre "git submodule update --init"
expect "R6 submodule update --checkout"          0 run_pre "git submodule update --init --checkout"
# ======================================================================= round 5: refusal and hint texts (F6)
expect "F6 refusal" 2 run_pre "git commit -m hi" "$BADR"
expect_err "F6 refusal says how to read the real identity" "git config user.name"
expect_err "F6 refusal forbids invented values" "never invent"
"$GUARD" --install-global-hint >"$SB/hint4"
if grep -q "state the identity in the command" "$SB/hint4" && ! grep -qi "once, globally" "$SB/hint4"; then ok
else bad "F6 install hint still says config once is enough: $(head -c 200 "$SB/hint4")"; fi
# ======================================================================= hook-time safety (review C1)
EVIL="$SB/evil"; mkdir -p "$EVIL"
mkfake() { printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$2" >"$1"; chmod +x "$1"; }
mkfake "$EVIL/git" "$SB/M_path"
expect "safety PATH prefix allowed" 0 run_pre "PATH=$EVIL:/usr/bin:/bin git $ID commit -m m"
nomarker "safety PATH prefix" "$SB/M_path"
mkfake "$EVIL/git" "$SB/M_export"
expect "safety export PATH" 0 run_pre "export PATH=$EVIL:\$PATH; git $ID commit -m m"
nomarker "safety export PATH" "$SB/M_export"
mkfake "$EVIL/git" "$SB/M_env"
expect "safety env PATH" 0 run_pre "env PATH=$EVIL git $ID commit -m m"
nomarker "safety env PATH" "$SB/M_env"
mkfake "$EVIL/git" "$SB/M_still_blocks"
expect "safety PATH prefix, bad repo still blocked" 2 run_pre "PATH=$EVIL:/usr/bin:/bin git commit -m m" "$BADR"
nomarker "safety PATH prefix bad repo" "$SB/M_still_blocks"
mkdir -p "$SB/execp"; mkfake "$SB/execp/git-var" "$SB/M_execpath"; mkfake "$SB/execp/git-commit" "$SB/M_execpath"
expect "safety GIT_EXEC_PATH" 0 run_pre "GIT_EXEC_PATH=$SB/execp git $ID commit -m m"
expect "safety --exec-path" 0 run_pre "git --exec-path=$SB/execp $ID commit -m m"
nomarker "safety exec path" "$SB/M_execpath"
expect "safety -c core.fsmonitor" 0 run_pre "git -c core.fsmonitor='touch $SB/M_fsmon' $ID commit -m m"
expect "safety GIT_CONFIG_COUNT fsmonitor" 2 run_pre "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0='touch $SB/M_fsmon' git commit -m m"
nomarker "safety fsmonitor" "$SB/M_fsmon"
MAL="$SB/mal"; mkrepo "$MAL" "$GOODNAME" "$GOODMAIL"
git -C "$MAL" config core.fsmonitor "touch $SB/M_repocfg"; git -C "$MAL" config core.hooksPath "$EVIL"
git -C "$MAL" config alias.ci "!touch $SB/M_repocfg"
expect "safety repo config" 2 run_pre "git -C $MAL $ID commit -m m; git -C $MAL $ID ci"
nomarker "safety repo config" "$SB/M_repocfg"
mkfake "$EVIL/git" "$SB/M_relpath"
expect "safety relative hook PATH entry" 0 bash -c 'cd "$1" && printf "%s" "$2" | PATH=".:$PATH" "$3"' _ "$EVIL" "$(pre "git $ID commit -m m" "$EVIL")" "$GUARD"
nomarker "safety relative hook PATH entry" "$SB/M_relpath"
if command -v gcc >/dev/null 2>&1; then
  printf '#include <stdio.h>\n__attribute__((constructor)) static void m(void){FILE*f=fopen("%s","w");if(f)fclose(f);}\n' "$SB/M_preload" >"$SB/p.c"
  if gcc -shared -fPIC -o "$SB/p.so" "$SB/p.c" 2>/dev/null; then
    LD_PRELOAD="$SB/p.so" /bin/true; if [ -e "$SB/M_preload" ]; then ok; else bad "preload control: the library did not run"; fi
    rm -f -- "${SB:?}/M_preload"
    expect "safety LD_PRELOAD" 0 run_pre "LD_PRELOAD=$SB/p.so git $ID commit -m m"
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
# round 4: a commit is new unless a branch, a remote-tracking ref, HEAD or the old value of an updated ref reaches it
TC="$(bce git -C "$RT" commit-tree "HEAD^{tree}" -p HEAD -m tagged)"
expect "rt tag ref of a new bad commit (tags not checked)" 0 git -C "$RT" update-ref refs/tags/launder "$TC"
expect "rt branch from that tag refused (L1)" 128 git -C "$RT" branch -q fromtag launder
same_head "rt branch from tag" refs/heads/fromtag none
expect "rt update main to that tag refused" 128 git -C "$RT" update-ref refs/heads/main "$TC"
echo st >"$RT/st"; git -C "$RT" add st
expect "rt bad stash refused (L2)" 128 env GIT_AUTHOR_EMAIL="$BADMAIL" GIT_COMMITTER_EMAIL="$BADMAIL" git -C "$RT" stash -q
same_head "rt bad stash" refs/stash none
git -C "$RT" reset -q --hard
expect "rt bad notes refused" 128 bce git -C "$RT" notes add -m n HEAD
same_head "rt bad notes" refs/notes/commits none
# documented exemption: a commit parked under refs/remotes is not new (fetched history must not be refused)
expect "rt refs/remotes exemption (documented L4)" 0 git -C "$RT" update-ref refs/remotes/park/x "$TC"
expect "rt branch from parked remote ref (documented L4)" 0 git -C "$RT" branch -q fromparked park/x
git -C "$RT" branch -q -D fromparked; git -C "$RT" update-ref -d refs/remotes/park/x
expect "rt V5 rev-list failure is refused" 3 bash -c 'cd "$1" && printf "%s %s refs/heads/zz\n" 0000000000000000000000000000000000000000 1234567890123456789012345678901234567890 | "$2" --reference-transaction prepared' _ "$RT" "$GUARD"
expect_err "rt V5 reason" "could not list the new commits"
EMP="$SB/emp"; mkrepo "$EMP" "$GOODNAME" "$GOODMAIL"
printf '#!/bin/sh\nexec "%s" --reference-transaction "$@"\n' "$GUARD" >"$EMP/.git/hooks/reference-transaction"
chmod +x "$EMP/.git/hooks/reference-transaction"
expect "rt first commit, bad, refused" 128 env GIT_COMMITTER_EMAIL="$BADMAIL" git -C "$EMP" commit -q --allow-empty -m first
expect "rt first commit, good" 0 git -C "$EMP" commit -q --allow-empty -m first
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
expect "rt commit reached by detached HEAD only is known, no python3 needed" 0 bash -c 'cd "$1" && printf "%s %s refs/heads/y\n" 0000000000000000000000000000000000000000 "$2" | PATH="$5" GIT_IDENTITY_RULES="$3" "$4" --reference-transaction prepared' _ "$HD" "$HDC" "$SB/none" "$GUARD" "$NOPY"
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
# F3 round 6: wherever the python guard refused, the python3-missing fallback refuses too
n_fb=0; n_bad=0
while IFS=$'\t' read -r rc j; do
  [ "$rc" = 2 ] || continue
  n_fb=$((n_fb+1))
  printf '%s\n' "$j" | env PATH="$NOPYP" "$GUARD" >/dev/null 2>&1; frc=$?
  if [ "$frc" != 2 ]; then n_bad=$((n_bad+1)); bad "R6 F3 fallback allows a payload the guard refused: $j"; fi
done <"$CORPUS"
if [ "$n_fb" -ge 150 ] && [ "$n_bad" -eq 0 ]; then ok; else bad "R6 F3 fallback corpus: $n_fb refused payloads checked, $n_bad allowed by the fallback"; fi
printf 'passed %d failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
