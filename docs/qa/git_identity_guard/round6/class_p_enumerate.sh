#!/bin/bash
# class_p_enumerate.sh - list the options of every git subcommand whose name suggests a program
# (--git-completion-helper-all inside a sandbox repository), with a positive and a negative control.
# Needs TMPDIR; deletes only the directory it created.
: "${TMPDIR:?TMPDIR must be set}"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME='Seed Person' GIT_AUTHOR_EMAIL=seed@example.org GIT_COMMITTER_NAME='Seed Person' GIT_COMMITTER_EMAIL=seed@example.org
B=$(mktemp -d "$TMPDIR/enum.XXXXXX"); case "$B" in "$TMPDIR"/enum.*) ;; *) exit 9;; esac
git init -q "$B/r" && cd "$B/r" && echo a > f && git add f && git commit -qm one || exit 1
RX='exec|pack|cmd|command|pager|tool|filter|program|helper|editor|shell|hook|textconv|proxy|ssh|askpass|browser|script|run|open-files'
n=0; : > "$B/out"
for s in $(git --list-cmds=builtins,main,others 2>/dev/null | sort -u); do
  o=$(timeout 5 git "$s" --git-completion-helper-all </dev/null 2>/dev/null) || o=""
  [ -n "$o" ] && n=$((n+1))
  for w in $o; do case "$w" in --*) nm=${w%%=*}; nm=${nm#--}; if printf '%s\n' "$nm" | grep -Eq "$RX"; then echo "$s --$nm" >> "$B/out"; fi;; esac; done
done
sort -u "$B/out"
echo "subcommands with a completion helper: $n"
echo "positive control (rebase --exec listed): $(grep -c '^rebase --exec$' "$B/out")"
echo "negative control (fabricated option listed): $(grep -c 'zzqq' "$B/out")"
cd /; rm -rf -- "${B:?}"
