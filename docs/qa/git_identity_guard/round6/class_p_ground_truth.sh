#!/bin/bash
# class_p_ground_truth.sh - ground truth for class P of the round-6 class inventory (README.md):
# options and config keys that name a program, on git commands that do not commit themselves.
# Each case runs ONE git command whose program is `git commit -q -am x; true` in a sandbox
# repository, with a placeholder identity in the environment, and counts the commits before and
# after. Needs TMPDIR; deletes only the directory it created. Usage: bash class_p_ground_truth.sh
set -u
: "${TMPDIR:?TMPDIR must be set}"
B=$(mktemp -d "$TMPDIR/classp.XXXXXX") || exit 2
case "$B" in "$TMPDIR"/classp.*) ;; *) echo "unexpected sandbox path" >&2; exit 2;; esac
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME='Seed Person' GIT_AUTHOR_EMAIL=seed@example.org GIT_COMMITTER_NAME='Seed Person' GIT_COMMITTER_EMAIL=seed@example.org
git init -q "$B/r" && cd "$B/r" && echo a > f && git add f && git commit -qm one || exit 2
export GIT_AUTHOR_NAME=xx GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=xx GIT_COMMITTER_EMAIL=x@x
P='git commit -q -am x; true'
t() {
  echo "b$RANDOM" >> f
  before=$(git rev-list --all --count)
  "$@" >/dev/null 2>"$B/err"; rc=$?
  after=$(git rev-list --all --count)
  printf 'rc=%s commits %s->%s author=%s : %s\n' "$rc" "$before" "$after" "$(git log -1 --format='%an <%ae>')" "$*"
}
echo "# $(git version)"
echo "# control: a plain fetch must make no commit"
t git fetch .
t git fetch --upload-pack="$P" .
t git fetch --upload="$P" .
t git ls-remote --upload-pack="$P" .
t git ls-remote --exec="$P" .
t git clone -u "$P" . "$B/c1"
t git push --receive-pack="$P" . HEAD
t git push --exec="$P" . HEAD
t git send-pack --receive-pack="$P" . HEAD
t git archive --exec="$P" --remote=. HEAD
t git grep -O"$P" a
t git -c remote.o.url=. -c remote.o.uploadpack="$P" fetch o
t git -c trailer.t.cmd="$P" commit --allow-empty -m m --trailer t=1
t git fetch "ext::sh -c git% commit% -q% -am% x;true"
t git -c protocol.ext.allow=always fetch "ext::sh -c git% commit% -q% -am% x;true"
cd / && rm -rf -- "${B:?}"
