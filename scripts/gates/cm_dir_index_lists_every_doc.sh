#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_dir_index_lists_every_doc.sh — CM-DIR-INDEX-LISTS-EVERY-DOC (§11.4.212).
#
# Purpose: a directory README that CLAIMS to index every Markdown document of
# its directory ("Index of every Markdown document under `docs/x/`") must in
# fact link every direct-child document of that directory. The whole-tree reachability gate
# (CM-README-DOC-ENTRYPOINT-COMPLETE) is ratcheted and slow; this gate is fast,
# strict (zero tolerance) and names each orphan, so a claim of completeness that
# is false cannot persist.
#
# Usage: cm_dir_index_lists_every_doc.sh [--root <dir>] [--quiet]
# Output: `DIRINDEX-ORPHAN<TAB><index><TAB><doc>` per orphan, then
#         `DIRINDEX-VERDICT<TAB>PASS|FAIL|BLIND|SKIP<TAB><indexes><TAB><orphans>`
# Exit: 0 PASS, 1 FAIL, 2 BLIND (a claiming index found but a control needle,
#       the index's own link to a known-linked doc, was not seen), 3 SKIP (no
#       claiming index at all).
# Side effects: none (read-only). Deps: bash, python3.
# Cross-refs: §11.4.212, §11.4.201(6)/(7) (control needle), §1.1 (paired
# mutation test cm_dir_index_lists_every_doc_mutation_test.sh).
set -u
root=""; quiet=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) root="${2:-}"; shift 2 ;;
    --quiet) quiet=1; shift ;;
    -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "CM-DIR-INDEX-LISTS-EVERY-DOC: unknown arg '$1'" >&2; exit 2 ;;
  esac
done
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
[ -n "$root" ] || root="$(cd "$here/../.." && pwd)"
[ -d "$root/docs" ] || { echo "CM-DIR-INDEX-LISTS-EVERY-DOC: BLIND — no docs/ in $root" >&2; exit 2; }
exec python3 -I - "$root" "$quiet" <<'PY'
import os, re, sys
root, quiet = sys.argv[1], sys.argv[2] == "1"
CLAIM = re.compile(r"Index of every Markdown document under")
LINK = re.compile(r"\]\(([^)#\s]+)(?:#[^)]*)?\)")
indexes = orphans = 0
blind = False
out = []
docs = os.path.join(root, "docs")
for name in sorted(os.listdir(docs)):
    d = os.path.join(docs, name)
    idx = os.path.join(d, "README.md")
    if not os.path.isfile(idx):
        continue
    text = open(idx, encoding="utf-8", errors="replace").read()
    if not CLAIM.search(text):
        continue
    indexes += 1
    linked = set()
    for t in LINK.findall(text):
        if "://" in t or t.startswith("mailto:"):
            continue
        p = os.path.normpath(os.path.join(d, t))
        linked.add(p)
        if os.path.isdir(p):
            linked.add(os.path.join(p, "README.md"))
    members = []
    # scope: the DIRECT child documents the index claims to list; deeper trees
    # are CM-README-DOC-ENTRYPOINT-COMPLETE's (ratcheted, transitive) concern.
    for f in os.listdir(d):
        if f.endswith(".md") and os.path.isfile(os.path.join(d, f)):
            members.append(os.path.join(d, f))
    # control needle: the index must link at least one member (instrument can see)
    if members and not any(m in linked for m in members if m != idx):
        if len(members) > 1:
            blind = True
            out.append("DIRINDEX-BLIND\t%s\tno member link recognised" % os.path.relpath(idx, root))
    for m in sorted(members):
        if m == idx or m in linked:
            continue
        # a doc inside a subdirectory is covered when that subdir's own README is linked
        sub = os.path.dirname(m)
        if sub != d and os.path.join(sub, "README.md") in linked and os.path.join(sub, "README.md") != m:
            continue
        if sub != d and sub in linked and os.path.basename(m) != "README.md":
            continue
        orphans += 1
        out.append("DIRINDEX-ORPHAN\t%s\t%s" % (os.path.relpath(idx, root), os.path.relpath(m, root)))
if indexes == 0:
    print("DIRINDEX-VERDICT\tSKIP\t0\t0"); sys.exit(3)
if not quiet:
    for l in out: print(l)
if blind:
    print("DIRINDEX-VERDICT\tBLIND\t%d\t%d" % (indexes, orphans)); sys.exit(2)
v = "PASS" if orphans == 0 else "FAIL"
print("DIRINDEX-VERDICT\t%s\t%d\t%d" % (v, indexes, orphans))
sys.exit(0 if orphans == 0 else 1)
PY
