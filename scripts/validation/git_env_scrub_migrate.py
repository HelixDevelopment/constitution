#!/usr/bin/env python3
"""git_env_scrub_migrate.py - add the canonical git-env scrub to named files (CON-653, §11.4.274).

Purpose
  Mechanical half of the git-env class fix. For each file named on the command line it inserts the canonical
  file-level scrub that scripts/validation/git_env_class_census.py recognises as HERMETIC, with the list read from
  CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh (one source of truth; never typed here):
    shell       `for _ge_v in <list>; do unset "$_ge_v"; done; unset _ge_v` at column 0, after the shebang and
                the file's leading comment block (shellcheck file-wide directives must precede every command), so only comments precede it;
    python      `import os as _ge_os` + `for _ge_v in "<list>".split(): _ge_os.environ.pop(_ge_v, None)`
                after the module docstring and any `from __future__` imports;
    javascript  `for (const _ge_v of "<list>".split(" ")) delete process.env[_ge_v];` at the top.
  A column-0 shell line of the canonical SHAPE whose list differs from the canonical list is rewritten: names not
  in the canonical list are kept in a `for _gx_v in <extras>; ...` loop at the same place (nothing the file used
  to clear stops being cleared), and the canonical line is inserted after the shebang.
  Deciding WHICH files get the scrub (not a sourced production library, not a hook that must follow its caller,
  not pinned evidence) is judgment and stays with the reviewer (§11.4.274(d)); this tool only edits.

Usage
  git_env_scrub_migrate.py [--root <repo>] [--apply] <path>...
  Without --apply it prints the planned action per path and changes nothing.

Exit codes
  0 every path handled (changed or already canonical); 1 a path could not be handled (unknown language,
  unparsable python, missing file); 2 the canonical list could not be read; 64 usage.

Side effects: with --apply, rewrites the named files in place (mode kept). Dependencies: python3 (3.8+).
The oracle is the census, never this tool's own report: tests/test_git_env_scrub_migrate.sh runs the census.
Classification: universal (§11.4.17).
"""
import os as _ge_os  # git-env-hermetic (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905
    _ge_os.environ.pop(_ge_v, None)
import ast
import os
import re
import sys

TOOL = "git-env-scrub-migrate"
SHELL_INSERT_AFTER_SHEBANG = True   # paired mutation target (tests/test_git_env_scrub_migrate.sh)
PY_INSERT_EARLY = True              # paired mutation target
TRAILER = ("git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS "
           "of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)")
CANON_SHAPE = re.compile(r"""^for _ge_v in ([A-Z_ ]+); do unset "\$_ge_v"; done; unset _ge_v(?:[ \t]+#.*)?$""")
SHELL_EXT = (".sh", ".bash", ".zsh", ".ksh", ".inc")
JS_EXT = (".js", ".mjs", ".cjs")


def canon_list(root):
    p = os.path.join(root, "scripts", "lib", "constitution_layout.sh")
    try:
        with open(p, encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r'^CL_GIT_SCRUB_VARS="([A-Z_ ]+)"\s*$', line)
                if m:
                    return m.group(1).split()
    except OSError:
        return None
    return None


def lang_of(path, text):
    first = text.split("\n", 1)[0]
    if path.endswith(".py") or (first.startswith("#!") and "python" in first):
        return "py"
    if path.endswith(JS_EXT) or (first.startswith("#!") and "node" in first):
        return "js"
    if path.endswith(SHELL_EXT) or (first.startswith("#!") and re.search(r"\b(ba|z|k|da)?sh\b", first)):
        return "sh"
    return None


def migrate_sh(text, words):
    canon_line = "for _ge_v in " + " ".join(words) + '; do unset "$_ge_v"; done; unset _ge_v  # ' + TRAILER
    lines = text.split("\n")
    changed = False
    # after the shebang AND the leading block of comment / blank lines: a shellcheck directive is file-wide only
    # while it precedes every command, and the census allows comments before the canonical line
    at = None
    if SHELL_INSERT_AFTER_SHEBANG:
        at = 1 if lines and lines[0].startswith("#!") else 0
        while at < len(lines) - 1 and (lines[at].strip() == "" or lines[at].lstrip().startswith("#")):
            at += 1
    # idempotence key: the canonical line directly after the shebang. A canonical line further down is kept, but
    # it may sit behind a preamble line the census does not model (CON-450 r4), so the early line is still added.
    has_canon = at is not None and at < len(lines) and lines[at] == canon_line
    for i, ln in enumerate(lines):
        m = CANON_SHAPE.match(ln)
        if not m:
            continue
        have = m.group(1).split()
        if have == words:
            continue
        extras = [w for w in dict.fromkeys(have) if w not in words]
        if extras:
            lines[i] = ("for _gx_v in " + " ".join(extras) + '; do unset "$_gx_v"; done; unset _gx_v'
                        "  # extra variables this file clears beyond the canonical list (CON-653)")
        else:
            lines[i] = "# (CON-653) a subset scrub stood here; the canonical line above clears all of it"
        changed = True
    if has_canon and not changed:
        return text, False
    if not has_canon:
        if at is None:
            at = len(lines) - 1 if lines and lines[-1] == "" else len(lines)
        lines.insert(at, canon_line)
    return "\n".join(lines), True


def migrate_py(text, words):
    tree = ast.parse(text)
    block = ["import os as _ge_os  # " + TRAILER,
             "for _ge_v in \"" + " ".join(words) + "\".split():  # noqa: SIM905 -- the census detects this exact form",
             "    _ge_os.environ.pop(_ge_v, None)"]
    lines = text.split("\n")
    for i in range(len(lines) - 2):
        if lines[i:i + 3] == block:
            return text, False   # idempotence key: this tool's own block; an older, ineffective form is kept
    at = 0
    while at < len(lines) and at < 2 and lines[at].startswith("#"):
        at += 1           # shebang / coding line
    if PY_INSERT_EARLY:
        body = tree.body
        k = 0
        if body and isinstance(body[0], ast.Expr) and isinstance(body[0].value, ast.Constant) \
                and isinstance(body[0].value.value, str):
            at = body[0].end_lineno
            k = 1
        while k < len(body) and isinstance(body[k], ast.ImportFrom) and body[k].module == "__future__":
            at = body[k].end_lineno
            k += 1
    else:
        at = len(lines) - 1 if lines and lines[-1] == "" else len(lines)
    lines[at:at] = block
    new = "\n".join(lines)
    # post-condition (CON-653 round 2, F3): the block must not have landed inside the docstring or ahead of a
    # `from __future__` import, and the module docstring must be unchanged; otherwise refuse (SyntaxError -> FAIL)
    try:
        t2 = ast.parse(new)
    except SyntaxError as e:
        raise SyntaxError("scrub block would break the module: " + str(e))
    if ast.get_docstring(t2, clean=False) != ast.get_docstring(tree, clean=False):
        raise SyntaxError("scrub block would land inside the module docstring")
    seen_other = False
    for node in t2.body[1 if ast.get_docstring(t2, clean=False) is not None else 0:]:
        if isinstance(node, ast.ImportFrom) and node.module == "__future__":
            if seen_other:
                raise SyntaxError("scrub block would precede a __future__ import")
        else:
            seen_other = True
    return new, True


def migrate_js(text, words):
    line = 'for (const _ge_v of "' + " ".join(words) + '".split(" ")) delete process.env[_ge_v];  // ' + TRAILER
    if line in text.split("\n"):
        return text, False
    lines = text.split("\n")
    at = 1 if lines and lines[0].startswith("#!") else 0
    lines.insert(at, line)
    return "\n".join(lines), True


def main(argv):
    root = "."
    apply = False
    paths = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--root" and i + 1 < len(argv):
            root = argv[i + 1]
            i += 2
            continue
        if a == "--apply":
            apply = True
        elif a in ("-h", "--help"):
            print(__doc__)
            return 0
        elif a.startswith("-"):
            print(f"{TOOL}: unknown option {a}", file=sys.stderr)
            return 64
        else:
            paths.append(a)
        i += 1
    if not paths:
        print(f"{TOOL}: usage: git_env_scrub_migrate.py [--root <repo>] [--apply] <path>...", file=sys.stderr)
        return 64
    words = canon_list(root)
    if not words:
        print(f"{TOOL}: BLIND - cannot read CL_GIT_SCRUB_VARS from {root}/scripts/lib/constitution_layout.sh", file=sys.stderr)
        return 2
    bad = 0
    for p in paths:
        full = os.path.join(root, p)
        try:
            with open(full, encoding="utf-8", newline="") as fh:
                text = fh.read()
        except (OSError, UnicodeDecodeError) as e:
            print(f"{TOOL}: FAIL {p}: {e}", file=sys.stderr)
            bad += 1
            continue
        lang = lang_of(p, text)
        try:
            if lang == "sh":
                new, ch = migrate_sh(text, words)
            elif lang == "py":
                new, ch = migrate_py(text, words)
            elif lang == "js":
                new, ch = migrate_js(text, words)
            else:
                print(f"{TOOL}: FAIL {p}: no canonical scrub form for this language", file=sys.stderr)
                bad += 1
                continue
        except SyntaxError as e:
            print(f"{TOOL}: FAIL {p}: python does not parse: {e}", file=sys.stderr)
            bad += 1
            continue
        print(f"{'changed' if ch else 'unchanged'}\t{lang}\t{p}")
        if ch and apply:
            mode = os.stat(full).st_mode
            with open(full, "w", encoding="utf-8", newline="") as fh:
                fh.write(new)
            os.chmod(full, mode)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
