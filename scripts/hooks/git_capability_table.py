#!/usr/bin/env python3
"""git_capability_table.py - ground truth of which git commands write commit or
tag objects, and which identity roles those objects take from the environment,
for guard-git-identity.sh (round 6 commit-capability model).

Ground truth is real git run in sandbox repositories. Every case copies a
template repository, runs a setup with a seed identity, lists the objects, runs
ONE git command (argv, no shell) with a distinct author identity
(GIT_AUTHOR_*) and committer identity (GIT_COMMITTER_*) in the environment, and
reads every new commit and tag object (reachable or not, so a dangling
autostash or squash-onto commit is seen). Each identity line of a new object is
classed: author / committer (taken from the environment), carried (an identity
that was already in the repository), fixed (an identity git writes itself:
"git stash <git@stash>" of stash export), content (the identity written in the
input: a patch, a stream, an object file) or other (anything else).

The guard decides the MODE of a command (`--explain-git`); this script groups
the cases by (subcommand, mode) and writes one row per group:
  ()                   every case wrote no commit and no tag object, and at
                       least one of them ended as expected
  ("committer",) etc.  the roles the new objects took from the environment
  "refuse"             a new object has no identity from the environment and
                       one from the input or elsewhere (hash-object -w -t commit,
                       mktag, fast-import): the guard cannot check it
A group whose cases all failed gets no row. The guard treats a missing row, an
unknown subcommand and an unknown mode as commit-class (both roles), or as
"refuse" when the subcommand has a "refuse" row (fail closed).

Usage:
  git_capability_table.py --run GUARD OUT.jsonl   run every case, write the evidence
  git_capability_table.py --write GUARD EVIDENCE  write the table embedded in GUARD
  git_capability_table.py --check GUARD EVIDENCE  exit 0 when the embedded table equals
                                                  the one the evidence and the guard's
                                                  current modes give; 1 on a difference
  git_capability_table.py --compare A.jsonl B.jsonl  exit 0 when two runs observed the
                                                  same thing for every case; 1 otherwise
Exit codes: 0 ok, 1 difference, 2 git, the guard or a file could not be read or
a setup failed, 3 the git on PATH is not the version the evidence records, 64 usage.
The table sits between "# BEGIN GIT CAPABILITY TABLE" and "# END GIT CAPABILITY
TABLE" of the guard. Hermetic: every git call gets an environment built from
scratch (no global or system config, HOME in the sandbox). Classification: universal.
"""
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile

BEGIN = "# BEGIN GIT CAPABILITY TABLE"
END = "# END GIT CAPABILITY TABLE"
AUTH = ("Gt Author", "gt.author@gt-author.dev")
COMM = ("Gt Committer", "gt.committer@gt-committer.dev")
SEED = ("Gt Seed", "gt.seed@gt-seed.dev")
CONT = ("Gt Content", "gt.content@gt-content.dev")
PLACE = ("xx", "x@x")
# identities git writes itself, never taken from the config or the environment
FIXED = ("git stash <git@stash>",)

SUB_REPO = """
git init -q -b main ../sub
git -C ../sub config user.name xx; git -C ../sub config user.email x@x
echo s > ../sub/s; git -C ../sub add s; git -C ../sub commit -q -m s
git -c protocol.file.allow=always submodule add -q ../sub sub
git commit -q -m sub
"""
CONFLICT_REBASE = """
git checkout -q -b cf main~1
echo cf > b; git add b; git commit -q -m cf
git rebase main >/dev/null 2>&1 || true
"""
RESOLVE = "echo resolved > b; git add b\n"
CONFLICT_MERGE = """
git checkout -q -b cf main~1
echo cf > b; git add b; git commit -q -m cf
git checkout -q main
git merge --no-edit cf >/dev/null 2>&1 || true
"""
CONFLICT_PICK = """
git checkout -q -b cf main~1
echo cf > b; git add b; git commit -q -m cf
git checkout -q main
git cherry-pick cf >/dev/null 2>&1 || true
"""
CONFLICT_REVERT = """
echo b2 > b; git commit -q -am b2
git revert --no-edit HEAD~1 >/dev/null 2>&1 || true
"""
CONFLICT_AM = """
git checkout -q -b cfam main~1
echo am > b; git add b; GIT_AUTHOR_NAME='%s' GIT_AUTHOR_EMAIL='%s' git commit -q -m am
git format-patch -q -1 --stdout > .git/am.patch
git checkout -q main
git am .git/am.patch >/dev/null 2>&1 || true
""" % CONT
# two commits, the first one conflicts: --skip goes on and commits the second one
CONFLICT_REBASE2 = """
git checkout -q -b cf main~1
echo cf > b; git add b; git commit -q -m cf
echo g > g; git add g; git commit -q -m g
git rebase main >/dev/null 2>&1 || true
"""
CONFLICT_PICK2 = """
git checkout -q -b cf main~1
echo cf > b; git add b; git commit -q -m cf
echo g > g; git add g; git commit -q -m g
git checkout -q main
git cherry-pick cf~1 cf >/dev/null 2>&1 || true
"""
CONFLICT_REVERT2 = """
echo g > g; git add g; git commit -q -m g
echo b2 > b; git commit -q -am b2
git revert --no-edit HEAD~2 HEAD~1 >/dev/null 2>&1 || true
"""
CONFLICT_AM2 = """
git checkout -q -b cfam main~1
echo am > b; git add b; GIT_AUTHOR_NAME='%s' GIT_AUTHOR_EMAIL='%s' git commit -q -m am
echo g > g; git add g; GIT_AUTHOR_NAME='%s' GIT_AUTHOR_EMAIL='%s' git commit -q -m g
git format-patch -q -2 --stdout > .git/am.patch
git checkout -q main
git am .git/am.patch >/dev/null 2>&1 || true
""" % (CONT + CONT)
DIRTY = "echo dirty >> a\n"
STASHED = "echo dirty >> a; git stash -q\n"
HELP = (129,)

# (subcommand, case id, setup, argv after "git", options)
# options: ok (expected exit codes, default (0,)), stdin (a file in the repo), env (extra variables),
# filecfg (config the setup writes to the repository, given to the guard's --explain-git)
CASES = []


def case(sub, cid, setup, argv, **opt):
    CASES.append((sub, cid, setup, argv, opt))


# ---- commit
case("commit", "commit-help", "", "commit -h", ok=HELP)
case("commit", "commit-create", "echo n > n; git add n", "commit -q -m m")
case("commit", "commit-allow-empty", "", "commit -q --allow-empty -m m")
case("commit", "commit-fixup", "echo n > n; git add n", "commit -q --fixup HEAD")
case("commit", "commit-reset-author", "", "commit -q --amend --reset-author --no-edit")
case("commit", "commit-amend", "", "commit -q --amend --no-edit")
case("commit", "commit-reuse", "", "commit -q --allow-empty -C HEAD")
case("commit", "commit-reedit", "", "commit -q --allow-empty -c HEAD")
case("commit", "commit-dry-run", "echo n > n; git add n", "commit --dry-run -m m")
case("commit", "commit-dry-run-amend", "", "commit --dry-run --amend -m m", ok=(0, 1))
# ---- merge
case("merge", "merge-help", "", "merge -h", ok=HELP)
case("merge", "merge-merge", "", "merge -q --no-edit topic")
case("merge", "merge-ff-default", "", "merge -q ffable")
case("merge", "merge-no-ff", "", "merge -q --no-ff --no-edit ffable")
case("merge", "merge-ff-only", "", "merge -q --ff-only ffable")
case("merge", "merge-ff-only-diverged", "", "merge -q --ff-only topic", ok=(128,))
case("merge", "merge-squash", "", "merge -q --squash topic")
case("merge", "merge-no-commit", "", "merge -q --no-commit topic")
case("merge", "merge-abort", CONFLICT_MERGE, "merge --abort")
case("merge", "merge-quit", CONFLICT_MERGE, "merge --quit")
case("merge", "merge-continue", CONFLICT_MERGE + RESOLVE, "merge --continue")
case("merge", "merge-autostash-ff-only", DIRTY, "merge -q --ff-only --autostash ffable")
case("merge", "merge-autostash-cfg-ff-only", DIRTY, "-c merge.autostash=true merge -q --ff-only ffable")
case("merge", "merge-autostash-file-ff-only", DIRTY + "git config merge.autostash true",
     "merge -q --ff-only ffable", filecfg={"merge.autostash": "true"})
case("merge", "merge-autostash-merge", DIRTY, "merge -q --autostash --no-edit topic")
case("merge", "merge-autostash-conflict", "git checkout -q -b fb main; echo fb > a; git commit -q -am fb;"
     " git checkout -q main; echo dirty > a", "merge -q --ff-only --autostash fb")
case("merge", "merge-no-autostash", DIRTY, "-c merge.autostash=true merge -q --ff-only --no-autostash ffable")
# ---- cherry-pick / revert
case("cherry-pick", "cherry-pick-help", "", "cherry-pick -h", ok=HELP)
case("cherry-pick", "cherry-pick-pick", "", "cherry-pick topic")
case("cherry-pick", "cherry-pick-x", "", "cherry-pick -x topic")
case("cherry-pick", "cherry-pick-no-commit", "", "cherry-pick --no-commit topic")
case("cherry-pick", "cherry-pick-n", "", "cherry-pick -n topic")
case("cherry-pick", "cherry-pick-abort", CONFLICT_PICK, "cherry-pick --abort")
case("cherry-pick", "cherry-pick-quit", CONFLICT_PICK, "cherry-pick --quit")
case("cherry-pick", "cherry-pick-continue", CONFLICT_PICK + RESOLVE, "cherry-pick --continue")
case("cherry-pick", "cherry-pick-skip", CONFLICT_PICK, "cherry-pick --skip")
case("cherry-pick", "cherry-pick-skip-more", CONFLICT_PICK2, "cherry-pick --skip")
case("cherry-pick", "cherry-pick-continue-more", CONFLICT_PICK2 + RESOLVE, "cherry-pick --continue")
case("revert", "revert-help", "", "revert -h", ok=HELP)
case("revert", "revert-pick", "", "revert --no-edit HEAD")
case("revert", "revert-no-commit", "", "revert --no-commit HEAD")
case("revert", "revert-abort", CONFLICT_REVERT, "revert --abort")
case("revert", "revert-quit", CONFLICT_REVERT, "revert --quit")
case("revert", "revert-continue", CONFLICT_REVERT + RESOLVE, "revert --continue")
case("revert", "revert-skip", CONFLICT_REVERT, "revert --skip")
case("revert", "revert-skip-more", CONFLICT_REVERT2, "revert --skip")
# ---- rebase
case("rebase", "rebase-help", "", "rebase -h", ok=HELP)
case("rebase", "rebase-rebase", "git checkout -q topic", "rebase -q main")
case("rebase", "rebase-interactive", "git checkout -q topic", "rebase -q -i main")
case("rebase", "rebase-noop", "git checkout -q ffable", "rebase -q main")
case("rebase", "rebase-root", "git checkout -q topic", "rebase -q --root")
case("rebase", "rebase-root-onto", "git checkout -q topic", "rebase -q --root --onto main")
case("rebase", "rebase-autostash", "git checkout -q topic; echo dirty >> a", "rebase -q --autostash main")
case("rebase", "rebase-autostash-cfg", "git checkout -q topic; echo dirty >> a",
     "-c rebase.autostash=true rebase -q main")
case("rebase", "rebase-autostash-root", "git checkout -q topic; echo dirty >> a", "rebase -q --autostash --root")
case("rebase", "rebase-continue", CONFLICT_REBASE + RESOLVE, "rebase --continue")
case("rebase", "rebase-skip", CONFLICT_REBASE, "rebase --skip")
case("rebase", "rebase-skip-more", CONFLICT_REBASE2, "rebase --skip")
case("rebase", "rebase-abort", CONFLICT_REBASE, "rebase --abort")
case("rebase", "rebase-quit", CONFLICT_REBASE, "rebase --quit")
case("rebase", "rebase-show-current-patch", CONFLICT_REBASE, "rebase --show-current-patch")
case("rebase", "rebase-edit-todo", CONFLICT_REBASE, "rebase --edit-todo")
# ---- am
case("am", "am-help", "", "am -h", ok=HELP)
case("am", "am-apply", "", "am -q .git/c.patch")
case("am", "am-abort", CONFLICT_AM, "am --abort")
case("am", "am-quit", CONFLICT_AM, "am --quit")
case("am", "am-skip", CONFLICT_AM, "am --skip")
case("am", "am-skip-more", CONFLICT_AM2, "am --skip")
case("am", "am-continue", CONFLICT_AM + RESOLVE, "am --continue")
case("am", "am-resolved", CONFLICT_AM + RESOLVE, "am --resolved")
case("am", "am-show-current-patch", CONFLICT_AM, "am --show-current-patch")
# ---- pull (from the repository itself: "." and a branch)
case("pull", "pull-help", "", "pull -h", ok=HELP)
case("pull", "pull-merge", "", "pull -q --no-rebase --no-edit . topic")
case("pull", "pull-default", "", "pull -q --no-edit . topic", ok=(128,))
case("pull", "pull-cfg-rebase", "", "-c pull.rebase=true pull -q . topic")
case("pull", "pull-rebase", "", "pull -q --rebase . topic")
case("pull", "pull-rebase-merges", "", "pull -q --rebase=merges . topic")
case("pull", "pull-ff-only", "", "pull -q --ff-only . ffable")
case("pull", "pull-ff-only-rebase", "", "pull -q --rebase --ff-only . ffable")
case("pull", "pull-ff-only-cfg-rebase", "", "-c pull.rebase=true pull -q --ff-only . ffable")
case("pull", "pull-ff-only-diverged", "", "pull -q --ff-only . topic", ok=(128,))
case("pull", "pull-squash", "", "pull -q --no-rebase --squash . topic")
case("pull", "pull-no-commit", "", "pull -q --no-rebase --no-commit . topic")
case("pull", "pull-autostash-ff-only", DIRTY, "pull -q --ff-only --autostash . ffable")
case("pull", "pull-autostash-rebase", DIRTY, "pull -q --rebase --autostash . topic")
case("pull", "pull-autostash-merge", DIRTY, "pull -q --no-rebase --autostash --no-edit . topic")
# ---- tag
case("tag", "tag-help", "", "tag -h", ok=HELP)
case("tag", "tag-lightweight", "", "tag t1")
case("tag", "tag-lightweight-force", "", "tag -f base")
case("tag", "tag-annotate", "", "tag -a -m m t2")
case("tag", "tag-message", "", "tag -m m t3")
case("tag", "tag-sign", "", "tag -s -m m t4", ok=(128,))
case("tag", "tag-gpgsign-cfg", "", "-c tag.gpgsign=true tag t5", ok=(128,))
case("tag", "tag-list", "", "tag -l")
case("tag", "tag-noname", "", "tag")
case("tag", "tag-contains", "", "tag --contains HEAD")
case("tag", "tag-delete", "", "tag -d base")
case("tag", "tag-verify", "", "tag -v atag", ok=(1,))
# ---- stash
case("stash", "stash-help", "", "stash -h", ok=HELP)
case("stash", "stash-default", DIRTY, "stash -q")
case("stash", "stash-push", DIRTY, "stash push -q")
case("stash", "stash-save", DIRTY, "stash save -q s")
case("stash", "stash-option", DIRTY, "stash -q -u")
case("stash", "stash-create", DIRTY, "stash create")
case("stash", "stash-store", DIRTY + "git update-ref refs/tmp/st $(git stash create)", "stash store -m s refs/tmp/st")
case("stash", "stash-list", STASHED, "stash list")
case("stash", "stash-show", STASHED, "stash show")
case("stash", "stash-drop", STASHED, "stash drop -q")
case("stash", "stash-pop", STASHED, "stash pop -q")
case("stash", "stash-apply", STASHED, "stash apply -q")
case("stash", "stash-clear", STASHED, "stash clear")
case("stash", "stash-branch", STASHED, "stash branch sb")
case("stash", "stash-export-print", STASHED, "stash export --print")
case("stash", "stash-export-ref", STASHED, "stash export --to-ref refs/exp")
case("stash", "stash-import", STASHED + "git stash export --to-ref refs/exp; git stash clear", "stash import refs/exp")
# ---- notes
NOTE = "git notes add -m n HEAD~1\n"
case("notes", "notes-help", "", "notes -h", ok=HELP)
case("notes", "notes-default", NOTE, "notes")
case("notes", "notes-list", NOTE, "notes list")
case("notes", "notes-show", NOTE, "notes show HEAD~1")
case("notes", "notes-get-ref", "", "notes get-ref")
case("notes", "notes-add", "", "notes add -m n HEAD")
case("notes", "notes-ref-add", "", "notes --ref=x add -m n HEAD")
case("notes", "notes-append", NOTE, "notes append -m n2 HEAD~1")
case("notes", "notes-copy", NOTE, "notes copy HEAD~1 HEAD")
case("notes", "notes-edit", NOTE, "notes edit HEAD~1")
case("notes", "notes-remove", NOTE, "notes remove HEAD~1")
# a note on an object that is gone: prune removes it and writes a notes commit
STALE = NOTE + "b=$(echo z | git hash-object -w --stdin); git notes add -m n $b; rm .git/objects/${b:0:2}/${b:2}\n"
case("notes", "notes-prune-none", NOTE, "notes prune")
case("notes", "notes-prune", STALE, "notes prune")
case("notes", "notes-prune-v", STALE, "notes prune -v")
case("notes", "notes-prune-vn-no", STALE, "notes prune -n --no-dry-run")
case("notes", "notes-prune-n", STALE, "notes prune -n")
case("notes", "notes-prune-dry-run", STALE, "notes prune --dry-run")
case("notes", "notes-prune-nv", STALE, "notes prune -nv")
case("notes", "notes-prune-vn", STALE, "notes prune -vn")
case("notes", "notes-ref-prune", STALE, "notes --ref commits prune")
case("notes", "notes-merge", NOTE + "git notes --ref=o add -m o HEAD", "notes merge o")
# ---- object writers
case("hash-object", "hash-object-help", "", "hash-object -h", ok=HELP)
case("hash-object", "hash-object-read", "", "hash-object a")
case("hash-object", "hash-object-write-blob", "", "hash-object -w a")
case("hash-object", "hash-object-write-commit", "printf 'tree %s\\nauthor %s <%s> 1 +0000\\ncommitter %s <%s> 1 +0000"
     "\\n\\nc\\n' $(git rev-parse HEAD^{tree}) > .git/obj" % (("%s",) + CONT + CONT),
     "hash-object -w -t commit .git/obj")
case("hash-object", "hash-object-write-tag", "printf 'object %s\\ntype commit\\ntag ht\\ntagger %s <%s> 1 +0000"
     "\\n\\nt\\n' $(git rev-parse HEAD) > .git/obj" % (("%s",) + CONT),
     "hash-object -w -t tag .git/obj")
case("mktag", "mktag-tag", "printf 'object %s\\ntype commit\\ntag mt\\ntagger %s <%s> 1 +0000"
     "\\n\\nt\\n' $(git rev-parse HEAD) > .git/obj" % (("%s",) + CONT), "mktag", stdin=".git/obj")
case("commit-tree", "commit-tree-tree", "", "commit-tree -m m HEAD^{tree}")
case("fast-import", "fast-import-stream", "printf 'commit refs/heads/fi\\ncommitter %s <%s> 1 +0000\\ndata 2\\nfi\\n'"
     " > .git/fi" % CONT, "fast-import --quiet", stdin=".git/fi")
case("replay", "replay-onto", "", "replay --onto main main~1..topic")
case("replay", "replay-print", "", "replay --ref-action=print --onto main main~1..topic")
case("replace", "replace-help", "", "replace -h", ok=HELP)
case("replace", "replace-graft", "", "replace --graft HEAD")
case("replace", "replace-edit", "", "replace --edit HEAD",
     env={"GIT_EDITOR": "sed -i 's/^author .*>/author %s <%s>/'" % CONT})
case("replace", "replace-convert", "mkdir -p .git/info; echo $(git rev-parse HEAD) > .git/info/grafts",
     "replace --convert-graft-file")
case("replace", "replace-object", "", "replace HEAD~1 topic")
case("replace", "replace-list", "git replace HEAD~1 topic", "replace -l")
case("replace", "replace-delete", "git replace HEAD~1 topic", "replace -d HEAD~1")
# ---- programs that run other commands (the guard reads their command text, see the guide)
case("bisect", "bisect-start", "", "bisect start main main~1")
case("bisect", "bisect-run", "git bisect start main main~1", "bisect run true", ok=(0, 1))
case("submodule", "submodule-status", SUB_REPO, "submodule status")
case("submodule", "submodule-default", SUB_REPO, "submodule")
case("submodule", "submodule-quiet-status", SUB_REPO, "submodule --quiet status")
case("submodule", "submodule-init", SUB_REPO, "submodule init")
case("submodule", "submodule-sync", SUB_REPO, "submodule sync")
case("submodule", "submodule-summary", SUB_REPO, "submodule summary")
case("submodule", "submodule-deinit", SUB_REPO, "submodule deinit -f sub")
case("submodule", "submodule-absorbgitdirs", SUB_REPO, "submodule absorbgitdirs")
case("submodule", "submodule-set-branch", SUB_REPO, "submodule set-branch -b main sub")
case("submodule", "submodule-set-url", SUB_REPO, "submodule set-url sub ../sub")
case("submodule", "submodule-update-checkout", SUB_REPO, "-c protocol.file.allow=always submodule update --checkout")
case("submodule", "submodule-foreach", SUB_REPO, "submodule foreach true")
case("submodule", "submodule-add", SUB_REPO, "-c protocol.file.allow=always submodule add -q ../sub sub2")

# ---- commands that never write a commit or a tag object (one or more real forms each)
READONLY = [
    ("add", "", "add a"), ("annotate", "", "annotate a"), ("apply", "", "apply --check .git/c.patch"),
    ("apply", "", "apply .git/c.patch"), ("archive", "", "archive -o ../x.tar HEAD"),
    ("blame", "", "blame a"), ("branch", "", "branch nb"), ("branch", "", "branch -m side side2"),
    ("branch", "", "branch -c side side3"), ("branch", "", "branch -D side"),
    ("bugreport", "", "bugreport -o ../br"), ("bundle", "", "bundle create ../b.bundle main"),
    ("cat-file", "", "cat-file -p HEAD"), ("check-attr", "", "check-attr -a a"),
    ("check-ignore", "", "check-ignore nothing", (1,)), ("check-mailmap", "", "check-mailmap A <a@a.dev>"),
    ("check-ref-format", "", "check-ref-format refs/heads/x"), ("checkout", "", "checkout -q side"),
    ("checkout", "", "checkout -q -b nb"), ("checkout", "", "checkout -q --orphan orph"),
    ("checkout", DIRTY, "checkout -- a"), ("checkout-index", "", "checkout-index -a -f"),
    ("cherry", "", "cherry main topic"), ("clean", "", "clean -n"), ("clone", "", "clone -q . ../cl"),
    ("commit-graph", "", "commit-graph write"), ("count-objects", "", "count-objects"),
    ("describe", "", "describe --always"), ("diagnose", "", "diagnose -o ../dg"),
    ("diff", DIRTY, "diff"), ("diff-files", DIRTY, "diff-files"), ("diff-index", "", "diff-index HEAD"),
    ("diff-tree", "", "diff-tree HEAD"), ("fast-export", "", "fast-export main"),
    ("fetch", "", "fetch -q . topic:refs/remotes/o/topic"), ("for-each-ref", "", "for-each-ref"),
    ("format-patch", "", "format-patch -q -1 -o ../fp"), ("fsck", "", "fsck"), ("fsck-objects", "", "fsck-objects"),
    ("gc", "", "gc -q"), ("grep", "", "grep a"), ("help", "", "help -a"), ("init", "", "init -q ../ni"),
    ("init-db", "", "init-db -q ../ni2"), ("log", "", "log -1"), ("ls-files", "", "ls-files"),
    ("ls-remote", "", "ls-remote ."), ("ls-tree", "", "ls-tree HEAD"), ("merge-base", "", "merge-base main topic"),
    ("merge-tree", "", "merge-tree --write-tree main topic"), ("multi-pack-index", "", "multi-pack-index write"),
    ("mv", "", "mv a a2"), ("name-rev", "", "name-rev HEAD"), ("pack-refs", "", "pack-refs --all"),
    ("prune", "", "prune"), ("prune-packed", "", "prune-packed"),
    ("push", "git clone -q --bare . ../up.git", "push -q ../up.git main"),
    ("range-diff", "", "range-diff main...topic"), ("read-tree", "", "read-tree HEAD"),
    ("reflog", "", "reflog"), ("reflog", "", "reflog expire --all"), ("remote", "", "remote add o ../up.git"),
    ("remote", "", "remote -v"), ("repack", "", "repack -q"), ("rerere", "", "rerere status"),
    ("reset", "", "reset -q --hard HEAD~1"), ("reset", DIRTY, "reset -q"), ("restore", DIRTY, "restore a"),
    ("rev-list", "", "rev-list HEAD"), ("rev-parse", "", "rev-parse HEAD"), ("rm", "", "rm -q a"),
    ("shortlog", "", "shortlog -s HEAD"), ("show", "", "show HEAD"), ("show-branch", "", "show-branch"),
    ("show-ref", "", "show-ref"), ("sparse-checkout", "", "sparse-checkout list", (0, 128)),
    ("stage", "", "stage a"), ("status", "", "status"), ("switch", "", "switch -q side"),
    ("switch", "", "switch -q -c nb2"), ("symbolic-ref", "", "symbolic-ref HEAD"),
    ("unpack-file", "", "unpack-file HEAD:a"), ("update-index", "", "update-index --refresh"),
    ("update-ref", "", "update-ref refs/heads/x HEAD"), ("update-server-info", "", "update-server-info"),
    ("var", "", "var GIT_AUTHOR_IDENT"), ("verify-commit", "", "verify-commit HEAD", (1,)),
    ("verify-tag", "", "verify-tag atag", (1,)), ("version", "", "version"),
    ("worktree", "", "worktree add -q ../wt side"), ("worktree", "", "worktree list"),
    ("write-tree", "", "write-tree"), ("maintenance", "", "maintenance run --task=pack-refs"),
    ("patch-id", "", "patch-id", (0,), ".git/c.patch"), ("mailsplit", "mkdir ../ms", "mailsplit -o../ms .git/c.patch"),
    ("stripspace", "", "stripspace", (0,), ".git/c.patch"),
    ("interpret-trailers", "", "interpret-trailers", (0,), ".git/c.patch"),
    ("column", "", "column", (0,), ".git/c.patch"), ("verify-pack", "git repack -q -a -d; cp .git/objects/pack/*.idx ../p.idx; cp .git/objects/pack/*.pack ../p.pack",
     "verify-pack -v ../p.idx"),
    ("mktree", "git ls-tree HEAD > .git/lt", "mktree", (0,), ".git/lt"),
    ("merge-file", "cp a ../a1; cp a ../a2", "merge-file -p a ../a1 ../a2"),
    ("mailinfo", "", "mailinfo ../msg ../patch", (0,), ".git/c.patch"),
    ("show-index", "git repack -q -a -d; cp .git/objects/pack/*.idx .git/p.idx", "show-index", (0,), ".git/p.idx"),
    ("whatchanged", "", "whatchanged --i-still-use-this -1"),
    ("fmt-merge-msg", "git fetch -q . topic", "fmt-merge-msg", (0,), ".git/FETCH_HEAD"),
]
for k, row in enumerate(READONLY):
    sub, setup, cmd = row[:3]
    ok = row[3] if len(row) > 3 else (0,)
    stdin = row[4] if len(row) > 4 else None
    case(sub, "ro-%s-%d" % (sub, k), setup, cmd, ok=ok, **({"stdin": stdin} if stdin else {}))


def env_base(home, tmp):
    return {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "LC_ALL": "C", "LANG": "C",
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0",
            "GIT_EDITOR": "true", "GIT_SEQUENCE_EDITOR": "true", "TMPDIR": tmp, "GIT_PAGER": "cat",
            "PAGER": "cat", "GIT_ALLOW_PROTOCOL": "file"}


def ident_env(author, committer):
    return {"GIT_AUTHOR_NAME": author[0], "GIT_AUTHOR_EMAIL": author[1],
            "GIT_COMMITTER_NAME": committer[0], "GIT_COMMITTER_EMAIL": committer[1]}


def sh(cmd, cwd, env, stdin=None, timeout=120):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout,
                       stdin=stdin if stdin is not None else subprocess.DEVNULL)
    return r.returncode, r.stdout, r.stderr


TEMPLATE = """
git init -q -b main .
git config user.name '%s'; git config user.email '%s'
echo a > a; git add a; git commit -q -m a
echo b > b; git add b; git commit -q -m b
git tag base
git tag -a -m annotated atag
git checkout -q -b topic HEAD~1; echo t > t; git add t; git commit -q -m t
git checkout -q -b ffable main; echo f > f; git add f; git commit -q -m f
git checkout -q -b cbranch main; echo c > c; git add c
GIT_AUTHOR_NAME='%s' GIT_AUTHOR_EMAIL='%s' git commit -q -m c
git format-patch -q -1 --stdout > .git/c.patch
git checkout -q main; git branch -D -q cbranch
git branch side HEAD
git gc -q
""" % (PLACE + CONT)


def objects(repo, env):
    r = subprocess.run(["git", "cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)"],
                       cwd=repo, env=env, capture_output=True, text=True)
    return {l.split()[0]: l.split()[1] for l in r.stdout.splitlines() if l.strip()}


def idents(repo, sha, typ, env):
    r = subprocess.run(["git", "cat-file", typ, sha], cwd=repo, env=env, capture_output=True, text=True)
    out = []
    for line in r.stdout.split("\n\n", 1)[0].splitlines():
        k, _, v = line.partition(" ")
        if k in ("author", "committer", "tagger"):
            who = v.rsplit(" ", 2)[0]
            out.append((k, who))
    return out


def klass(field, who):
    a, c, s, n = ("%s <%s>" % AUTH, "%s <%s>" % COMM, "%s <%s>" % SEED, "%s <%s>" % CONT)
    if who == a and field == "author":
        return "author"
    if who == c and field in ("committer", "tagger"):
        return "committer"
    if who == s:
        return "carried"
    if who == n:
        return "content"
    if who in FIXED:
        return "fixed"
    return "other"


def run_cases(out_path):
    base = tempfile.mkdtemp(prefix="gitcap.")
    try:
        home = os.path.join(base, "home")
        tmp = os.path.join(base, "tmp")
        os.makedirs(home)
        os.makedirs(tmp)
        env0 = env_base(home, tmp)
        seed = dict(env0, **ident_env(SEED, SEED))
        tpl = os.path.join(base, "template")
        os.makedirs(tpl)
        rc, o, e = sh(TEMPLATE, tpl, seed)
        if rc:
            sys.stderr.write("template failed: %s\n" % e)
            return 2
        rc, ver, _ = sh("git version", tpl, env0)
        ver = ver.strip()
        recs, failed = [], []
        for k, (sub, cid, setup, argv, opt) in enumerate(CASES):
            d = os.path.join(base, "c%03d" % k)
            repo = os.path.join(d, "repo")
            os.makedirs(d)
            shutil.copytree(tpl, repo, symlinks=True)
            if setup:
                rc, o, e = sh(setup, repo, seed)
                if rc:
                    failed.append((cid, "setup", e.strip()[-300:]))
                    continue
            words = shlex.split(argv)
            before = objects(repo, env0)
            cenv = dict(env0, **ident_env(AUTH, COMM))
            cenv.update(opt.get("env", {}))
            fh = open(os.path.join(repo, opt["stdin"])) if opt.get("stdin") else subprocess.DEVNULL
            try:
                r = subprocess.run(["git"] + words, cwd=repo, env=cenv, capture_output=True, text=True,
                                   timeout=120, stdin=fh)
            finally:
                if fh is not subprocess.DEVNULL:
                    fh.close()
            after = objects(repo, env0)
            objs = []
            for sha, typ in sorted(after.items()):
                if sha in before or typ not in ("commit", "tag"):
                    continue
                objs.append({"type": typ, "idents": [[f, klass(f, w)] for f, w in idents(repo, sha, typ, env0)]})
            objs.sort(key=lambda x: json.dumps(x, sort_keys=True))
            ok = r.returncode in opt.get("ok", (0,))
            if not ok:
                failed.append((cid, "rc %d" % r.returncode, (r.stderr or r.stdout).strip()[-300:]))
            recs.append({"id": cid, "sub": sub, "argv": words, "setup": setup, "ok_rc": list(opt.get("ok", (0,))),
                         "rc": r.returncode, "ok": ok, "filecfg": opt.get("filecfg", {}),
                         "env": opt.get("env", {}), "objects": objs})
        with open(out_path, "w") as fh:
            fh.write(json.dumps({"git": ver, "cases": len(CASES), "generator": "scripts/hooks/git_capability_table.py"},
                                sort_keys=True) + "\n")
            for rec in recs:
                fh.write(json.dumps(rec, sort_keys=True) + "\n")
        for cid, what, msg in failed:
            sys.stderr.write("case %s: %s: %s\n" % (cid, what, msg))
        print("cases %d recorded %d unexpected %d (%s)" % (len(CASES), len(recs), len(failed), ver))
        return 2 if any(w == "setup" for _, w, _ in failed) else 0
    finally:
        shutil.rmtree(base, ignore_errors=True)


def load(path):
    with open(path) as fh:
        lines = [json.loads(l) for l in fh if l.strip()]
    return lines[0], lines[1:]


def modes(guard, recs):
    """The guard's mode for every case (its --explain-git classifier)."""
    payload = "".join(json.dumps({"argv": r["argv"], "filecfg": r["filecfg"]}) + "\n" for r in recs)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C", "LANG": "C", "HOME": "/nonexistent"}
    p = subprocess.run([guard, "--explain-git"], input=payload, env=env, capture_output=True, text=True, timeout=300)
    if p.returncode != 0:
        raise RuntimeError("guard --explain-git exited %d: %s" % (p.returncode, p.stderr.strip()))
    out = [json.loads(l) for l in p.stdout.splitlines() if l.strip()]
    if len(out) != len(recs):
        raise RuntimeError("guard --explain-git answered %d of %d" % (len(out), len(recs)))
    return out


def aggregate(recs, ms):
    groups = {}
    for r, m in zip(recs, ms):
        if m.get("error"):
            raise RuntimeError("the guard cannot classify case %s: %s" % (r["id"], m["error"]))
        groups.setdefault((m["sub"], m["mode"]), []).append(r)
    table = {}
    for (sub, mode), rs in sorted(groups.items()):
        roles, refuse, wrote, anyok = set(), False, False, False
        for r in rs:
            anyok = anyok or r["ok"]
            for o in r["objects"]:
                cls = [c for _, c in o["idents"]]
                env_roles = {c for c in cls if c in ("author", "committer")}
                if env_roles:
                    wrote = True
                    roles |= env_roles
                elif any(c in ("content", "other") for c in cls):
                    refuse = True
        if refuse:
            table.setdefault(sub, {})[mode] = "refuse"
        elif wrote:
            table.setdefault(sub, {})[mode] = tuple(x for x in ("author", "committer") if x in roles)
        elif anyok:
            table.setdefault(sub, {})[mode] = ()
    return table


def render(table, ver, evidence):
    out = [BEGIN, "# generated by scripts/hooks/git_capability_table.py --write from %s (%s)" % (evidence, ver),
           "# () = writes no commit or tag object; (roles) = the identity roles its new objects take from the",
           "# environment; 'refuse' = a new object carries an identity the guard cannot check",
           "GIT_CAP_VERSION = %r" % ver, "GIT_CAPS = {"]
    for sub in sorted(table):
        out.append("    %r: {%s}," % (sub, ", ".join("%r: %r" % (m, table[sub][m]) for m in sorted(table[sub]))))
    out += ["}", END]
    return "\n".join(out)


def embedded(guard):
    with open(guard) as fh:
        text = fh.read()
    a, b = text.find(BEGIN), text.find(END)
    if a < 0 or b < 0:
        raise RuntimeError("no capability table markers in %s" % guard)
    return text, a, b + len(END)


def build(guard, evidence):
    head, recs = load(evidence)
    return render(aggregate(recs, modes(guard, recs)), head["git"], os.path.relpath(evidence, ROOT)), head


def git_version():
    r = subprocess.run(["git", "version"], capture_output=True, text=True,
                       env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C"})
    return r.stdout.strip()


def compare(a, b):
    _, ra = load(a)
    _, rb = load(b)
    def key(r):
        return {k: r[k] for k in ("id", "argv", "rc", "ok", "objects")}
    da = {r["id"]: key(r) for r in ra}
    db = {r["id"]: key(r) for r in rb}
    diff = sorted(k for k in set(da) | set(db) if da.get(k) != db.get(k))
    for k in diff:
        print("differs: %s\n  A %s\n  B %s" % (k, da.get(k), db.get(k)))
    print("cases compared %d differences %d" % (len(set(da) | set(db)), len(diff)))
    return 1 if diff else 0


ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def main(a):
    try:
        if len(a) == 3 and a[0] == "--run":
            return run_cases(a[2])
        if len(a) == 3 and a[0] == "--compare":
            return compare(a[1], a[2])
        if len(a) == 3 and a[0] in ("--write", "--check"):
            guard, ev = a[1], a[2]
            new, head = build(guard, ev)
            text, x, y = embedded(guard)
            if a[0] == "--write":
                with open(guard, "w") as fh:
                    fh.write(text[:x] + new + text[y:])
                print("capability table written to %s" % guard)
                return 0
            if text[x:y] != new:
                import difflib
                sys.stdout.writelines(difflib.unified_diff(text[x:y].splitlines(True), new.splitlines(True),
                                                           "embedded", "generated"))
                print("\ncapability table differs from the evidence")
                return 1
            print("capability table matches the evidence (%s)" % head["git"])
            return 0
    except (OSError, RuntimeError, ValueError) as exc:
        sys.stderr.write("git_capability_table: %s\n" % exc)
        return 2
    sys.stderr.write(__doc__.split("Usage:")[1].split("Exit codes")[0])
    return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
