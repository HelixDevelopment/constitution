#!/usr/bin/env python3
"""Guard census of d20_verifier.py: every refusal the verifier can make is HIT by a fixture and KILLED when disabled.

Structural round 3 (review of 0cace7c8, finding F-G): the round-2 commit quoted census numbers from an instrument that
was never committed.  This is that instrument, committed, re-derived and with its own controls.

A GUARD is a statement of d20_verifier.py that turns a reading into a refusal, found with the ast module (never by a
regex over the text):
  - `<x>.blind.append(...)`, `<x>.breaches.append(...)`, `why.append(...)`  (a BLIND or a breach recorded)
  - `raise TraceSyntaxError(...)`                                         (THE strace scanner refusing a text)
For each guard the census records
  1. HIT: whether any fixture of test_d20_verifier.py executes the guard's first line (sys.settrace on the module);
  2. KILLED: whether at least one fixture fails once the guard alone is replaced by `pass` (line numbers kept).
Controls (§11.4.273; a census that cannot see is BLIND, never clean):
  - identity: the unmodified verifier fails no fixture (else every "kill" would be the baseline's own failure);
  - positive needle: the B1 breach guard (an exec outside the allowlist) is hit and killed;
  - negative needle: a fabricated guard on a line no fixture reaches (appended after the last function) is reported
    NOT hit and NOT killed.

Usage: d20_guard_census.py [--lines N,M,...] [--json OUT] [--tmp DIR]
  --lines   only these guard lines (the guards a change added); default: every guard
UNREACHABLE (in the source) names the fail-closed guards no trace text can reach, each with its reason; one that a
fixture hits loses that status.
Exit: 0 every selected guard hit and killed (or listed unreachable and not hit); 1 some guard not hit or not killed (listed); 2 BLIND (a control failed,
or the inputs could not be loaded); 64 usage.
Side effects: none outside one temporary directory (removed by the standard library on exit).  Runs no strace, no
jail, no network: the fixtures are text traces."""
from __future__ import annotations

import ast
import importlib.util
import json
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
GUARD_ATTRS = ("blind", "breaches")
# Fail-closed guards no trace text can reach, by construction (keyed by a unique substring of the guard line, never by a
# line number).  Each is reported UNREACH with its reason; if a fixture ever HITS one, it is no longer unreachable and is
# held to hit+killed like every other guard (a stale entry cannot hide a gap).
UNREACHABLE = {
    'raise TraceSyntaxError(f"unclosed {stack[-1]!r} at end of text")':
        "only a whole-text scan (close=None) can end with an open bracket, and every whole-text scan reads one argument "
        "the call's own argument-list scan already balanced",
    'v.blind.append(f"trace text with no single reading under the strace grammar: {exc}")':
        "parse_trace's outer catch: every TraceSyntaxError of a line is already caught per line (try_call / pass 2); "
        "kept so a future unguarded reader fails closed instead of crashing",
}


def load(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def guards(src: str) -> list[dict]:
    """Every guard statement: {line, end, col, end_col, text}."""
    out = []
    for node in ast.walk(ast.parse(src)):
        hit = False
        if isinstance(node, ast.Expr) and isinstance(node.value, ast.Call):
            f = node.value.func
            if isinstance(f, ast.Attribute) and f.attr == "append":
                tgt = f.value
                hit = (isinstance(tgt, ast.Name) and tgt.id == "why") or (
                    isinstance(tgt, ast.Attribute) and tgt.attr in GUARD_ATTRS)
        elif isinstance(node, ast.Raise) and isinstance(node.exc, ast.Call):
            hit = isinstance(node.exc.func, ast.Name) and node.exc.func.id == "TraceSyntaxError"
        if hit:
            lines = src.splitlines()
            out.append({"line": node.lineno, "end": node.end_lineno, "col": node.col_offset,
                        "end_col": node.end_col_offset, "text": lines[node.lineno - 1].strip()[:110]})
    return sorted(out, key=lambda g: (g["line"], g["col"]))


def disable(src: str, g: dict) -> str:
    """The source with guard g replaced by `pass`; every line number of the rest of the file kept."""
    lines = src.split("\n")
    a, b = g["line"] - 1, g["end"] - 1
    head, tail = lines[a][:g["col"]], lines[b][g["end_col"]:]
    return "\n".join(lines[:a] + [head + "pass" + tail] + [""] * (b - a) + lines[b + 1:])


def run_fixtures(t, vfile: Path, name: str, fx, base: Path, trace_lines: set[int] | None = None):
    """-> (failed fixture ids, executed line numbers of vfile or None)."""
    V = load(vfile, name)
    seen: set[int] = set()
    want = str(vfile)

    def tr(frame, event, arg):
        if frame.f_code.co_filename != want:
            return None
        if event == "line":
            seen.add(frame.f_lineno)
        return tr
    if trace_lines is not None:
        sys.settrace(tr)
    try:
        r = t.evaluate(V, fx, base)
    finally:
        sys.settrace(None)
    return [fid for fid, *_ in fx if not r[fid]], (seen if trace_lines is not None else None)


def main(argv: list[str]) -> int:
    only, jout, tmp = None, None, None
    i = 0
    while i < len(argv):
        if argv[i] == "--lines" and i + 1 < len(argv):
            only = {int(x) for x in argv[i + 1].split(",") if x}
        elif argv[i] == "--json" and i + 1 < len(argv):
            jout = Path(argv[i + 1])
        elif argv[i] == "--tmp" and i + 1 < len(argv):
            tmp = argv[i + 1]
        else:
            print(__doc__, file=sys.stderr)
            return 64
        i += 2
    with tempfile.TemporaryDirectory(prefix="d20census.", dir=tmp) as td:
        base = Path(td)
        try:
            t = load(HERE / "test_d20_verifier.py", "d20census_tests")
            rf = base / "realfile"
            rf.write_bytes(b"x")
            fx = t.fixtures(rf, "0" * 64, 1)
            src = (HERE / "d20_verifier.py").read_text()
        except Exception as exc:  # noqa: BLE001  (any load failure: the census cannot see)
            print(f"BLIND: inputs not loadable: {type(exc).__name__}: {exc}")
            return 2
        # negative needle: a fabricated guard no fixture can reach
        needle_src = src.rstrip("\n") + "\n\n\ndef _census_unreachable(v):\n    v.blind.append(\"census negative needle\")\n"
        gs = guards(needle_src)
        neg = [g for g in gs if "census negative needle" in g["text"]]
        pos = [g for g in gs if 'Breach("B1"' in g["text"]]
        if len(neg) != 1 or len(pos) != 1:
            print(f"BLIND: needles not found exactly once (negative {len(neg)}, positive {len(pos)})")
            return 2
        sel = [g for g in gs if (only is None or g["line"] in only) and g is not neg[0]]
        if only is not None and {g["line"] for g in sel} != only:
            print(f"BLIND: --lines names lines that hold no guard: {sorted(only - {g['line'] for g in sel})}")
            return 2
        vid = base / "identity.py"
        vid.write_text(needle_src)
        failed0, seen = run_fixtures(t, vid, "d20census_id", fx, base / "fx0", trace_lines=set())
        if failed0:
            print(f"BLIND: identity control fails fixtures {failed0[:8]}: every kill would be the baseline's")
            return 2
        rows = []
        for n, g in enumerate([pos[0], neg[0]] + [x for x in sel if x is not pos[0]]):
            mp = base / f"m{n}.py"
            mp.write_text(disable(needle_src, g))
            failed, _ = run_fixtures(t, mp, f"d20census_m{n}", fx, base / f"fx{n + 1}")
            rows.append({**g, "hit": g["line"] in seen, "killed": bool(failed), "killers": failed[:6]})
        pr, nr = rows[0], rows[1]
        if not (pr["hit"] and pr["killed"]):
            print(f"BLIND: positive needle (B1 guard, line {pr['line']}) hit={pr['hit']} killed={pr['killed']}")
            return 2
        if nr["hit"] or nr["killed"]:
            print(f"BLIND: negative needle (unreachable guard) hit={nr['hit']} killed={nr['killed']}")
            return 2
        body = rows[2:]
        lines_src = needle_src.splitlines()
        for r in body:
            why_u = next((w for k, w in UNREACHABLE.items() if k in lines_src[r["line"] - 1]), None)
            r["unreachable"] = why_u if (why_u and not r["hit"]) else None
            tag = "UNREACH" if r["unreachable"] else ("OK " if r["hit"] and r["killed"] else "GAP")
            print(f"{tag} line {r['line']:5d} hit={r['hit']!s:5} "
                  f"killed={r['killed']!s:5} {r['text']}  <- {r['killers'][:3]}"
                  + (f"  [{r['unreachable']}]" if r["unreachable"] else ""))
        stale = [k for k in UNREACHABLE if not any(k in lines_src[r["line"] - 1] for r in body)]
        if stale and only is None:
            print(f"BLIND: UNREACHABLE entries that name no guard (stale table): {stale}")
            return 2
        good = [r for r in body if (r["hit"] and r["killed"]) or r["unreachable"]]
        print(f"CONTROLS: identity=0-failures positive=hit+killed(line {pr['line']}) negative=not-hit+not-killed")
        print(f"CENSUS: guards={len(body)} hit={sum(r['hit'] for r in body)} killed={sum(r['killed'] for r in body)} "
              f"hit_and_killed={len(good) - sum(bool(r['unreachable']) for r in body)} "
              f"unreachable={sum(bool(r['unreachable']) for r in body)} fixtures={len(fx)}")
        if jout:
            jout.write_text(json.dumps({"rows": body, "fixtures": len(fx)}, indent=1))
        return 0 if len(good) == len(body) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
