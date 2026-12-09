#!/usr/bin/env python3
"""Parse-site census for the D20 trace readers (structural round 3, review of 0cace7c8, findings F-A/F-B/F-C/F-G).

Lists every place in the D20 harness files that finds structure in text with a pattern of its own: a call of
re.compile / match / search / fullmatch / findall / finditer / sub / split, and a call of the string methods
find, rfind, split, rsplit, partition, rpartition, removesuffix, removeprefix, startswith, endswith, index, rindex,
replace.  The sites are found with the ast module, never by a regex over the source.  The output is the INPUT of the
hand classification in docs/qa/claude_live/PARSE_CLASS_INVENTORY.md: every site must be put in one group there.

Controls (§11.4.201(7)(b), §11.4.273; a census that cannot see is BLIND, never clean):
  - positive needle: the pattern text of d20_verifier.RESTART_RE (a known parse site) MUST be listed;
  - negative needle: a fabricated token that occurs in no file MUST NOT be listed.

Usage: d20_parse_sites.py [--out FILE]
Output: one line per site `file:line<TAB>callee<TAB>source text`, then `COUNTS {...} TOTAL N` and `CONTROL ...`.
Exit: 0 listed with both controls good; 2 BLIND (a file missing or unparsable, or a control failed); 64 usage.
Side effects: none (reads the files, writes only --out when given).  Runs no strace, no jail, no network."""
from __future__ import annotations

import ast
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
FILES = ("d20_verifier.py", "d20_syscall_inventory.py", "d20_jail.py", "live_claude_matrix.py",
         "summarize_matrix_run.py", "test_d20_verifier.py")
RE_FUNCS = {"compile", "match", "search", "fullmatch", "findall", "finditer", "sub", "subn", "split"}
STR_METHODS = {"find", "rfind", "split", "rsplit", "partition", "rpartition", "removesuffix", "removeprefix",
               "startswith", "endswith", "index", "rindex", "replace"}
NEGATIVE_NEEDLE = "D20-PARSE-SITES-NEGATIVE-NEEDLE-" + "7f3c"  # split so this file never contains it whole


def sites(path: Path) -> list[tuple[int, str, str]]:
    src = path.read_text()
    tree = ast.parse(src, filename=str(path))
    out = []
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call) or not isinstance(node.func, ast.Attribute):
            continue
        attr, base = node.func.attr, node.func.value
        if isinstance(base, ast.Name) and base.id == "re" and attr in RE_FUNCS:
            callee = f"re.{attr}"
        elif attr in STR_METHODS:
            callee = f".{attr}"
        elif attr in RE_FUNCS and not (isinstance(base, ast.Name) and base.id in {"os", "shutil", "subprocess"}):
            callee = f".{attr}"  # a compiled pattern's method (X_RE.match(...)) or str.split
        else:
            continue
        out.append((node.lineno, callee, (ast.get_source_segment(src, node) or "")[:160]))
    return sorted(out)


def main(argv: list[str]) -> int:
    out_path = None
    if argv[:1] == ["--out"] and len(argv) == 2:
        out_path = Path(argv[1])
    elif argv:
        print(__doc__, file=sys.stderr)
        return 64
    lines, counts = [], {}
    for f in FILES:
        p = HERE / f
        try:
            s = sites(p)
        except (OSError, SyntaxError) as exc:
            print(f"BLIND: cannot read {f}: {type(exc).__name__}: {exc}")
            return 2
        counts[f] = len(s)
        lines += [f"{f}:{ln}\t{callee}\t{text!r}" for ln, callee, text in s]
    # positive needle: the line of the `RESTART_RE = re.compile(...)` assignment, found by its own AST walk
    vsrc = (HERE / "d20_verifier.py").read_text()
    restart_lines = [n.value.lineno for n in ast.walk(ast.parse(vsrc)) if isinstance(n, ast.Assign)
                     and any(isinstance(t, ast.Name) and t.id == "RESTART_RE" for t in n.targets)
                     and isinstance(n.value, ast.Call)]
    body = "\n".join(lines)
    pos_found = len(restart_lines) == 1 and f"d20_verifier.py:{restart_lines[0]}\tre.compile\t" in body
    neg_found = NEGATIVE_NEEDLE in body
    total = sum(counts.values())
    tail = [f"COUNTS {counts} TOTAL {total}",
            f"CONTROL positive(RESTART_RE) {'FOUND' if pos_found else 'MISSING'} "
            f"negative {'FOUND' if neg_found else 'absent'}"]
    text = body + "\n" + "\n".join(tail) + "\n"
    if out_path:
        out_path.write_text(text)
    print(text, end="")
    if not pos_found or neg_found or total == 0:
        print("BLIND: a control failed (the census cannot be trusted)")
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
