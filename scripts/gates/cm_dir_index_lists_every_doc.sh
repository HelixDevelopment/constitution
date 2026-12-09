#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_dir_index_lists_every_doc.sh — CM-DIR-INDEX-LISTS-EVERY-DOC (§11.4.212).
#
# Purpose: a README under docs/ that CLAIMS to index its subtree ("Index of
# every Markdown document under `docs/x/`") must reach every Markdown document
# of that subtree. "Reach" is a link walk from the index that stays inside the
# subtree: a document linked by a sub-index the index links counts as reached.
# The whole-tree gate (CM-README-DOC-ENTRYPOINT-COMPLETE) is ratcheted and slow;
# this one is fast, zero-tolerance and names each orphan, so a false claim of
# completeness cannot persist.
#
# Scope: every README.md (any letter case) at any depth under docs/ with a line
# that starts with the claim phrase (outside fenced code, comments, code spans). Members: every *.md / *.markdown file (any letter
# case) in the subtree, symbolic links included (a dangling one is reported as
# DIRINDEX-DANGLING and counted). Directory symlinks are not descended.
# Links are read by scripts/lib/md_links.py (inline links with titles, angle
# brackets, used reference definitions, HTML <a href>, percent-encoding;
# fenced code, HTML comments, code spans, unused and footnote definitions are
# not links). --quiet keeps the orphan lines when the verdict is BLIND.
#
# Usage: cm_dir_index_lists_every_doc.sh [--root <dir>] [--quiet] [-h|--help]
# Output: `DIRINDEX-ORPHAN<TAB><index><TAB><doc>` per unreached member,
#         `DIRINDEX-DANGLING<TAB><index><TAB><doc>` per dangling symlink member,
#         `DIRINDEX-BLIND<TAB><where><TAB><reason>`, then always
#         `DIRINDEX-VERDICT<TAB>PASS|FAIL|BLIND|SKIP<TAB><indexes><TAB><orphans>`
#         (<orphans> counts index/member pairs; --quiet drops the per-orphan
#         lines only).
# Exit: 0 PASS, 1 FAIL, 2 BLIND (the link reader failed its self-test, or an
#       index reaches none of its other members), 3 SKIP (no claiming index),
#       64 usage error.
# Side effects: none (read-only). Deps: bash, python3, scripts/lib/md_links.py.
# Cross-refs: §11.4.212, §11.4.201(6)/(7) (control needles), §1.1 (paired
# mutation test cm_dir_index_lists_every_doc_mutation_test.sh).
set -u
usage(){ echo "usage: cm_dir_index_lists_every_doc.sh [--root <dir>] [--quiet]" >&2; exit 64; }
root=""; root_set=0; quiet=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] && [ -n "$2" ] || usage  # MUT:arity
            root="$2"; root_set=1; shift 2 ;;
    --quiet) quiet=1; shift ;;
    -h|--help) sed -n '3,34p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "CM-DIR-INDEX-LISTS-EVERY-DOC: unknown argument '$1'" >&2; usage ;;
  esac
done
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
[ "$root_set" = 1 ] || root="$(cd "$here/../.." && pwd)"
lib="$here/../lib/md_links.py"
[ -f "$lib" ] || { echo "CM-DIR-INDEX-LISTS-EVERY-DOC: BLIND — link reader missing: $lib" >&2; printf 'DIRINDEX-VERDICT\tBLIND\t0\t0\n'; exit 2; }
[ -d "$root/docs" ] || { echo "CM-DIR-INDEX-LISTS-EVERY-DOC: BLIND — no docs/ in $root" >&2; printf 'DIRINDEX-VERDICT\tBLIND\t0\t0\n'; exit 2; }
exec python3 -I - "$root" "$quiet" "$lib" <<'PY'
import importlib.util, os, re, sys
root, quiet, lib = os.path.abspath(sys.argv[1]), sys.argv[2] == "1", sys.argv[3]
spec = importlib.util.spec_from_file_location("md_links", lib)
md = importlib.util.module_from_spec(spec); spec.loader.exec_module(md)
# the claim is a statement at the start of a line, outside code and comments; a
# table cell or a guide quoting the phrase is a carrier, not a claim (§11.4.201(7)(a))
CLAIM = re.compile(r"^Index of every Markdown document under", re.M)  # MUT:claim-anchor
out = []
def verdict(v, i, o, code):
    if not quiet or v == "BLIND":
        for l in out: print(l)
    else:
        for l in out:
            if not l.startswith("DIRINDEX-ORPHAN"): print(l)
    print("DIRINDEX-VERDICT\t%s\t%d\t%d" % (v, i, o)); sys.exit(code)
problems = md.self_test()
if problems:
    out.append("DIRINDEX-BLIND\tscripts/lib/md_links.py\t%s" % "; ".join(problems))
    verdict("BLIND", 0, 0, 2)
docs = os.path.join(root, "docs")
def is_md(name):
    n = name.lower(); return n.endswith(".md") or n.endswith(".markdown")
rel = lambda p: os.path.relpath(p, root)
claiming = []
for dp, dirnames, files in os.walk(docs):
    dirnames.sort()  # MUT:claim-discovery
    for f in sorted(files):
        if f.lower() != "readme.md": continue
        p = os.path.join(dp, f)
        try: text = open(p, encoding="utf-8", errors="replace").read()
        except OSError: continue
        if CLAIM.search(md.strip_carriers(text)): claiming.append(p)  # MUT:claim-carrier
indexes = orphans = 0
blind = False
for idx in claiming:
    d = os.path.dirname(idx)
    indexes += 1
    members = []
    for dp, dirnames, files in os.walk(d):
        dirnames.sort()  # MUT:recursive
        for name in sorted(files):
            if not is_md(name): continue  # MUT:members-filter
            members.append(os.path.join(dp, name))
    # link walk from the index, staying inside the claimed subtree
    seen, stack = {idx}, [idx]
    while stack:
        cur = stack.pop()
        try: text = open(cur, encoding="utf-8", errors="replace").read()
        except OSError: continue
        for t in md.targets(text):
            p = md.resolve(t, os.path.dirname(cur), root)
            if p is None: continue
            if os.path.isdir(p):
                p = md.dir_readme(p)
                if p is None: continue
            if not (p == d or p.startswith(d + os.sep)): continue
            if p in seen: continue
            seen.add(p)
            if is_md(p) and os.path.isfile(p): stack.append(p)  # MUT:subtree-walk
    others = [m for m in members if m != idx]
    if others and not any(m in seen for m in others):  # MUT:blind-cond
        blind = True
        out.append("DIRINDEX-BLIND\t%s\tthe index reaches none of its %d other documents" % (rel(idx), len(others)))
    for m in others:
        if os.path.islink(m) and not os.path.exists(m):
            orphans += 1
            out.append("DIRINDEX-DANGLING\t%s\t%s" % (rel(idx), rel(m)))
            out.append("DIRINDEX-ORPHAN\t%s\t%s" % (rel(idx), rel(m)))
            continue
        if m in seen: continue
        orphans += 1
        out.append("DIRINDEX-ORPHAN\t%s\t%s" % (rel(idx), rel(m)))
if indexes == 0:
    verdict("SKIP", 0, 0, 3)
if blind:
    verdict("BLIND", indexes, orphans, 2)
v = "PASS" if orphans == 0 else "FAIL"  # MUT:verdict-label
code = 0 if orphans == 0 else 1  # MUT:exit-code
verdict(v, indexes, orphans, code)
PY
