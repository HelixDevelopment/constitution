#!/usr/bin/env python3
"""sourced_shell_libs.py — resolve which shell files the corpus SOURCES.

Purpose
-------
The `weak_spot` audit class in `zero_findings_sweep.sh` reports "shell
ENTRYPOINT never enables set -u". That advice is INVERTED for a file that is
sourced: `set -u` in a sourced file mutates the CALLER's shell, so recommending
it there is a behaviour change, not hardening. A filename cannot answer "is this
file sourced?" — only the corpus text can. This tool derives the answer from the
text and prints the repository-relative path of every shell file that at least
one other shell file sources.

What counts as a sourcing target
--------------------------------
Only the FIRST word of a `.`/`source` statement is a target, cut at an unquoted
`;`, `&&` or `||` at parenthesis depth 0. That rule matters: a fixture shim of
the shape

    . "$1"; . "$u" "$@"; sh shim.sh "$here/run_all.sh"

sources an ARGUMENT, and a naive "any *.sh token on the line" extractor reads
`run_all.sh` as sourced and silently EXCLUDES a real entrypoint from the finding
— a false-negative instrument defect (§11.4.201(6)). Likewise `. "$1"` (a
positional) resolves to nothing and excludes nothing.

Resolution
----------
A target's leading `$(dirname ...)/`, `$(cd ... && pwd)/`, `${VAR}/` and
`$VAR/` wrappers are peeled; `. "$VAR"` is resolved through `VAR`'s own
`*.sh` assignment in the same file. The remaining relative path is resolved
against, in order: the sourcing file's own directory, the repository root,
`scripts/` and `tests/`. A target that does not resolve to an existing file
excludes NOTHING (§11.4.6 — an unproven exclusion is not an exclusion).

Usage
-----
    sourced_shell_libs.py --root <project-root> [--debug]

Inputs   : the shell files under <root>/scripts and <root>/tests.
Outputs  : one repository-relative path per line, sorted, on stdout.
Exit     : 0 resolved (possibly with an empty set); 2 BLIND (root or corpus
           unreadable) — a caller MUST NOT read 2 as an empty set.

Side-effects : none (read-only).
Dependencies : python3 standard library only.
Cross-refs   : scripts/audit/zero_findings_sweep.sh (the consumer),
               tests/audit/test_sourced_shell_libs.py (the paired test),
               §11.4.201(4)/(6), §11.4.6, §11.4.273.
"""

from __future__ import annotations

import argparse
import os
import re
import sys

SHELL_SUFFIXES = (".sh", ".bash")

_SOURCE_LINE = re.compile(r"^[ \t]*(?:\.|source)[ \t]+(\S.*)$")
_ASSIGN = re.compile(r"^[ \t]*(?:export[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)=(\S.*)$")
_SH_TOKEN = re.compile(r"[A-Za-z0-9_${}./-]*\.sh")
_BARE_VAR = re.compile(r'"?\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?"?')
_WRAPPER = re.compile(
    r"^(?:\$\(\s*(?:dirname|cd)\b[^)]*\)"  # $(dirname ...) / $(cd ... && pwd)
    r"|\$\{[A-Za-z_][A-Za-z0-9_]*[^}]*\}"  # ${VAR} with any modifier
    r"|\$[A-Za-z_][A-Za-z0-9_]*)"  # $VAR
)


def _first_word(rest: str) -> str:
    """The first shell word of a sourcing statement.

    Cut at an unquoted `;`, `&&` or `||` that sits at parenthesis depth 0, so a
    later `.sh` ARGUMENT on the same line is never mistaken for the target.
    """
    depth = 0
    quote = ""
    for i, ch in enumerate(rest):
        if quote:
            if ch == quote:
                quote = ""
            continue
        if ch in ("'", '"'):
            quote = ch
            continue
        if ch == "(":
            depth += 1
            continue
        if ch == ")":
            if depth:
                depth -= 1
            continue
        if depth == 0:
            if ch == ";":
                return rest[:i]
            if ch in "&|" and i + 1 < len(rest) and rest[i + 1] == ch:
                return rest[:i]
            # a TRAILING COMMENT is not part of the target
            if ch == "#" and (i == 0 or rest[i - 1] in " \t"):
                return rest[:i]
    return rest


def _peel(word: str) -> str:
    """Strip leading `$(dirname ...)/`, `$(cd ... && pwd)/`, `${VAR}/`, `$VAR/`."""
    word = word.strip('"').strip("'")
    for _ in range(8):
        m = _WRAPPER.match(word)
        if not m:
            break
        word = word[m.end() :].lstrip("/")
    return word


def _resolve(rel: str, src_dir: str, root: str) -> str | None:
    """Resolve a peeled relative target to a repository-relative path, or None."""
    if not rel.endswith(SHELL_SUFFIXES) or rel.startswith(("/", "$")):
        return None
    for base in (
        os.path.join(root, src_dir),
        root,
        os.path.join(root, "scripts"),
        os.path.join(root, "tests"),
    ):
        cand = os.path.normpath(os.path.join(base, rel))
        if os.path.isfile(cand):
            try:
                return os.path.relpath(cand, root)
            except ValueError:
                return None
    return None


def _shell_files(root: str) -> list[str]:
    out: list[str] = []
    for top in ("scripts", "tests"):
        for dirpath, _dirs, names in os.walk(os.path.join(root, top)):
            for name in names:
                if name.endswith(SHELL_SUFFIXES):
                    out.append(os.path.relpath(os.path.join(dirpath, name), root))
    return sorted(out)


def resolve(root: str, debug: bool = False) -> list[str]:
    files = _shell_files(root)
    if not files:
        raise SystemExit(2)

    # pass 1 — every NAME=<...x.sh...> assignment, so `. "$VAR"` can be resolved
    assignments: dict[str, set[str]] = {}
    for rel in files:
        try:
            with open(os.path.join(root, rel), "r", errors="replace") as fh:
                text = fh.read()
        except OSError:
            continue
        for line in text.splitlines():
            m = _ASSIGN.match(line)
            if not m:
                continue
            for tok in _SH_TOKEN.findall(m.group(2)):
                assignments.setdefault(m.group(1), set()).add(tok.strip("\"'"))

    # pass 2 — the sourcing statements themselves
    sourced: set[str] = set()
    for rel in files:
        src_dir = os.path.dirname(rel)
        try:
            with open(os.path.join(root, rel), "r", errors="replace") as fh:
                text = fh.read()
        except OSError:
            continue
        for lineno, line in enumerate(text.splitlines(), 1):
            m = _SOURCE_LINE.match(line)
            if not m:
                continue
            word = _first_word(m.group(1)).strip()
            bare = _BARE_VAR.fullmatch(word)
            if bare:
                candidates = sorted(assignments.get(bare.group(1), ()))
            else:
                # peel the leading wrapper, then take the FIRST whitespace-
                # delimited piece: `. "$_d/x.sh" 2>/dev/null || exit 0` and
                # `. "$(dirname "$0")/x.sh"   # comment` both leave trailing
                # text the target must not absorb
                peeled = _peel(word).split()
                cand = peeled[0].strip("\"'") if peeled else ""
                if not _SH_TOKEN.fullmatch(cand):
                    # a target that is not a literal *.sh word (positional,
                    # computed, glob) resolves to nothing — excludes nothing
                    candidates = []
                else:
                    candidates = [cand]
            for cand in candidates:
                hit = _resolve(_peel(cand), src_dir, root)
                if hit:
                    sourced.add(hit)
                    if debug:
                        print(f"{rel}:{lineno}: sources {hit}", file=sys.stderr)
                    break
    return sorted(sourced)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(
        description="resolve which shell files the corpus sources"
    )
    ap.add_argument("--root", default=".", help="project root (default: .)")
    ap.add_argument(
        "--debug", action="store_true", help="print each resolution site to stderr"
    )
    args = ap.parse_args(argv)

    root = os.path.abspath(args.root)
    if not os.path.isdir(root):
        print(
            f"sourced_shell_libs: BLIND — root not a directory: {root}", file=sys.stderr
        )
        return 2
    if not (
        os.path.isdir(os.path.join(root, "scripts"))
        and os.path.isdir(os.path.join(root, "tests"))
    ):
        print(
            "sourced_shell_libs: BLIND — scripts/ or tests/ missing under the root",
            file=sys.stderr,
        )
        return 2
    try:
        for rel in resolve(root, args.debug):
            print(rel)
    except SystemExit:
        print(
            "sourced_shell_libs: BLIND — no shell files found under the root",
            file=sys.stderr,
        )
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
