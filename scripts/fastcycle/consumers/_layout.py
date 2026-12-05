"""_layout.py - the constitution checkout paths for the consumer tools.

Purpose: one place (for the Python consumer tools: _enumerate_impl.py,
audit.py) that knows where a consumer keeps the constitution: the standard
`submodules/constitution` first, then the legacy `constitution`. The list is
READ from the ONE layout resolver, scripts/lib/constitution_layout.sh
(CONSTITUTION_LAYOUT_RELS), so it can never drift from the shell scripts.
Fails loudly (exit 2) when that file is unreadable -- never a silently
narrowed probe set (§11.4.201(6)).
Also owns the ambient-git-environment scrub (round 8): GIT_DIR / GIT_WORK_TREE /
GIT_INDEX_FILE & co. choose WHICH repository `git -C <path>` reads (GIT_DIR beats
-C), so every consumer tool calls scrub_git_env() before its first git call. The
variable list is READ from the same file (CL_GIT_SCRUB_VARS), never copied.
Usage: from _layout import LAYOUT_RELS, local_gitlink, scrub_git_env
Tests: tests/layout/test_fastcycle_layout.sh
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)  # noqa: I001 -- this exact source text is a mutation-test target; it must stay byte-identical
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split(): _ge_os.environ.pop(_ge_v, None)  # noqa: SIM905 -- the git-env hermetic scrub line must keep this exact ".split()" form: scripts/validation/git_env_class_census.py accepts HERMETIC only in that shape, and a list literal reads as UNSCRUBBED (measured in CON-674)
import os
import re
import subprocess
import sys

_LIB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib", "constitution_layout.sh")


def layout_rels(lib=_LIB):
    try:
        with open(lib, "r", encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r'^CONSTITUTION_LAYOUT_RELS="([^"]+)"\s*$', line)
                if m:
                    return tuple(m.group(1).split())
    except OSError:
        pass
    print(f"consumers/_layout.py: cannot read CONSTITUTION_LAYOUT_RELS from {lib}", file=sys.stderr)
    sys.exit(2)


LAYOUT_RELS = layout_rels()


def git_scrub_vars(lib=_LIB):
    try:
        with open(lib, "r", encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r'^CL_GIT_SCRUB_VARS="([^"]+)"\s*$', line)
                if m:
                    return tuple(m.group(1).split())
    except OSError:
        pass
    print(f"consumers/_layout.py: cannot read CL_GIT_SCRUB_VARS from {lib}", file=sys.stderr)
    sys.exit(2)


GIT_SCRUB_VARS = git_scrub_vars()


def scrub_git_env(notice=True):
    """Drop every ambient repository-locating GIT_* variable from os.environ
    (unset-and-proceed); one stderr notice names them (never their values)."""
    dropped = [v for v in GIT_SCRUB_VARS if v in os.environ]
    for v in dropped:
        del os.environ[v]
    if dropped and notice:
        print("[constitution] NOTICE: ignoring the ambient git environment ({}): "
              "the repository is discovered from the path, never from these variables.".format(" ".join(dropped)),
              file=sys.stderr)
    return dropped


def git_env():
    """A copy of os.environ without the repository-locating GIT_* variables
    (for a direct subprocess call that runs before / without scrub_git_env)."""
    return {k: v for k, v in os.environ.items() if k not in GIT_SCRUB_VARS}


def local_gitlink(checkout, timeout=5):
    """Return (rel, sha) of the first layout holding a gitlink at HEAD in a
    local checkout, or (None, None)."""
    for rel in LAYOUT_RELS:
        try:
            proc = subprocess.run(  # noqa: PLW1510 -- this exact source text is a mutation-test target; it must stay byte-identical
                ["git", "-C", checkout, "ls-tree", "HEAD", "--", rel],
                capture_output=True, text=True, timeout=timeout, env=git_env(),
            )
        except (OSError, subprocess.TimeoutExpired):
            continue
        if proc.returncode == 0 and "160000 commit" in proc.stdout:
            parts = proc.stdout.split()
            if len(parts) >= 3:
                return rel, parts[2]
    return None, None
