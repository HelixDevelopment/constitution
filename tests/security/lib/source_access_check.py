#!/usr/bin/env python3
"""AST check: no file access on a source path outside safe_open / safe_listdir (design rev 3, 7.3, T5).

check_file(path) -> list of "path:line: <call>" findings. A call is flagged when it is open, os.open, Path.open,
read_text, read_bytes, os.scandir, os.listdir, os.walk or os.stat (or os.lstat) AND its argument expressions
mention an identifier or attribute whose name looks like a source path (source, src, common, gitdir, git_dir,
alternate). Calls inside a function named safe_open or safe_listdir are allowed (that is where the access lives).
Usage: python3 -I source_access_check.py <file.py> [...]   exit 1 when anything is flagged.
"""
import ast
import re
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
SOURCE_NAME = re.compile(r"(source|src|common|gitdir|git_dir|alternate)", re.I)
FLAGGED = {"open", "read_text", "read_bytes", "scandir", "listdir", "walk", "stat", "lstat"}
ALLOWED_FUNCS = {"safe_open", "safe_listdir"}


def _names(node):
    for n in ast.walk(node):
        if isinstance(n, ast.Name):
            yield n.id
        elif isinstance(n, ast.Attribute):
            yield n.attr
        elif isinstance(n, ast.Constant) and isinstance(n.value, str):
            pass


def _call_name(call):
    f = call.func
    if isinstance(f, ast.Name):
        return f.id
    if isinstance(f, ast.Attribute):
        return f.attr
    return None


def check_file(path):
    with open(path, encoding="utf-8") as fh:
        tree = ast.parse(fh.read(), path)
    findings = []

    def visit(node, allowed):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            allowed = allowed or node.name in ALLOWED_FUNCS
        if isinstance(node, ast.Call) and not allowed:
            name = _call_name(node)
            if name in FLAGGED:
                exprs = list(node.args) + [k.value for k in node.keywords]
                # method calls (Path(src).read_text()) carry the path in the receiver
                if isinstance(node.func, ast.Attribute):
                    exprs.append(node.func.value)
                if any(SOURCE_NAME.search(nm) for e in exprs for nm in _names(e)):
                    findings.append("%s:%d: %s on a source path" % (path, node.lineno, name))
        for child in ast.iter_child_nodes(node):
            visit(child, allowed)

    visit(tree, False)
    return findings


if __name__ == "__main__":
    bad = []
    for p in sys.argv[1:]:
        bad += check_file(p)
    for b in bad:
        print(b)
    sys.exit(1 if bad else 0)
