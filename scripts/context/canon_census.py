#!/usr/bin/env python3
"""canon_census.py — independent census of Constitution.md against the generated rule files (WP1, review F1).

Purpose
    The generator (progressive/generate_split.py) decides what a clause heading is. A check that reuses
    that parser repeats its blind spots: when the generator did not know the numbered sections
    '## 1.' to '## 7.' (seven real canon sections, MUST text included) no test that shared its grammar
    could notice. This tool shares NOTHING with the generator. It scans the raw lines of canon with its own
    looser rule ("a line that looks like a numbered or section-signed heading") and then accounts for
    every canon line.

    Checks (all must hold, otherwise exit 1):
      C1  every heading-shaped canon line is the first line of exactly one rule in rules_manifest.json,
          and the id the census derives equals the manifest id;
      C2  every manifest rule starts on a heading-shaped canon line (no invented clause);
      C3  the rule line ranges tile canon from the first heading to the last line with no gap and no overlap;
      C4  every rule file equals its own canon line range (so every canon line after the preamble sits in
          the rule file of its own section, and only there);
      C5  every non-blank canon line after the preamble is counted once in the rule files (sum check);
      C6  control needles: a heading known to be present is found (the instrument can see), a fabricated
          id is not found (it does not match everything);
      C7  the preamble before the first heading is the title block and at most --max-preamble lines
          (default 200; the real one is about 130): a long untitled run of text there is held by no rule file.

Usage
    canon_census.py [--canon F] [--manifest F] [--rules-dir D] [--needle-present ID] [--needle-absent ID] [--max-preamble N]
    defaults: <repo>/Constitution.md, <repo>/progressive/rules_manifest.json, <repo>/progressive/rules
    The default needles are the section '§1' (present) and '§11.4.999' (absent).

Exit codes
    0 every check passed    1 a check failed (reported)    2 an input is unreadable (never a pass)

Side-effects: none (read-only).
See also: progressive/validate_structure.py, tests/context/test_build_layers.sh, docs/scripts/canon_census.md
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent

# A heading-shaped line is deliberately LOOSER than any grammar the generator has:
#   a markdown heading whose text starts with a section sign, a digit or the word Appendix,
#   or a bold clause opener '**§N — ' / '**§N - '.
HEADING_SHAPE = re.compile(r"^(#{1,6})[ \t]+(§|\d|Appendix\b)")
BOLD_SHAPE = re.compile(r"^\*\*§\d[\d.]*(?:\([A-Z]\))?[ \t]*(?:—|-)")
ID_TAIL = re.compile(r"§?(\d+(?:\.\d+)*(?:\.[A-Z])?)")
APPENDIX = re.compile(r"Appendix[ \t]+([A-Z])\b")
BOLD_ID = re.compile(r"^\*\*§(\d[\d.]*(?:\([A-Z]\))?)")


def census(lines):
    """Return [(line_no_1based, id_or_None, raw_line)] for every heading-shaped line."""
    out = []
    for n, line in enumerate(lines, 1):
        m = HEADING_SHAPE.match(line)
        if m:
            text = line[len(m.group(1)):].strip()
            a = APPENDIX.match(text)
            if a:
                out.append((n, "§Appendix." + a.group(1), line))
                continue
            t = ID_TAIL.match(text)
            if t:
                cid = t.group(1)
                # '1.' in '## 1. Title' leaves a trailing dot outside the group: fine. A bare number
                # with no dot and no section sign ('## 2024 plans') is not a clause heading.
                rest = text[t.end():]
                if text.startswith("§") or rest.startswith((".", " ", "\t", "—", "-")) or rest == "":
                    out.append((n, "§" + cid, line))
                    continue
            out.append((n, None, line))
            continue
        if BOLD_SHAPE.match(line):
            out.append((n, "§" + BOLD_ID.match(line).group(1), line))
    return out


def check(canon_text: str, manifest: dict, rule_files: dict, needle_present: str, needle_absent: str, max_preamble: int = 200):
    """rule_files: {manifest file path: bytes}. Returns (problems, stats)."""
    problems = []
    lines = canon_text.split("\n")
    cen = census(lines)
    rules = manifest.get("rules", {})
    by_start = {r["line_start"]: (rid, r) for rid, r in rules.items()}
    stats = {"census_headings": len(cen), "manifest_rules": len(rules)}
    # C1 / C2
    cen_starts = {n for n, _, _ in cen}
    for n, cid, raw in cen:
        if cid is None:
            problems.append(f"C1 line {n}: heading-shaped but no id derivable: {raw[:60]!r}")
            continue
        got = by_start.get(n)
        if got is None:
            problems.append(f"C1 line {n} ({cid}) is heading-shaped but starts no rule")
        elif got[0] != cid:
            problems.append(f"C1 line {n}: census id {cid} != manifest id {got[0]}")
    for rid, r in rules.items():
        if r["line_start"] not in cen_starts:
            problems.append(f"C2 rule {rid} starts on line {r['line_start']}, which is not heading-shaped")
    if not cen:
        problems.append("C6 the census found no heading at all (a blind instrument is not a pass)")
        return problems, stats
    first = min(n for n, _, _ in cen)
    # C7 preamble
    stats["preamble_lines"] = first - 1
    if first - 1 > max_preamble:
        problems.append(f"C7 the preamble before the first heading is {first - 1} lines, above the limit {max_preamble}: text there is held by no rule file")
    if not lines or not lines[0].startswith("# "):
        problems.append("C7 line 1 is not the document title ('# ...'): the preamble is not the title block")
    # C3 tiling
    ordered = sorted(rules.items(), key=lambda kv: kv[1]["line_start"])
    if ordered:
        if ordered[0][1]["line_start"] != first:
            problems.append(f"C3 first rule starts at line {ordered[0][1]['line_start']}, first heading is line {first}")
        for (a, ra), (b, rb) in zip(ordered, ordered[1:]):
            if ra["line_end"] + 1 != rb["line_start"]:
                problems.append(f"C3 gap or overlap between {a} (ends {ra['line_end']}) and {b} (starts {rb['line_start']})")
        if ordered[-1][1]["line_end"] != len(lines) - (1 if lines and lines[-1] == "" else 0):
            problems.append(f"C3 last rule {ordered[-1][0]} ends at line {ordered[-1][1]['line_end']}, canon has {len(lines)} lines")
    # C4 / C5
    canon_nonblank = sum(1 for l in lines[first - 1:] if l.strip())
    rule_nonblank = 0
    for rid, r in ordered:
        data = rule_files.get(r["file"])
        if data is None:
            problems.append(f"C4 rule file missing for {rid}: {r['file']}")
            continue
        want = "\n".join(lines[r["line_start"] - 1:r["line_end"]]).rstrip("\n") + "\n"
        if data != want.encode("utf-8"):
            problems.append(f"C4 rule file of {rid} is not its own canon lines {r['line_start']}-{r['line_end']}")
        rule_nonblank += sum(1 for l in data.decode("utf-8").split("\n") if l.strip())
    stats["canon_nonblank_after_preamble"] = canon_nonblank
    stats["rule_files_nonblank"] = rule_nonblank
    if canon_nonblank != rule_nonblank:
        problems.append(f"C5 canon has {canon_nonblank} non-blank lines after the preamble, rule files hold {rule_nonblank}")
    # C6 control needles
    ids = {cid for _, cid, _ in cen if cid}
    if needle_present not in ids:
        problems.append(f"C6 control needle {needle_present} (known present) not found: the census is blind")
    if needle_absent in ids:
        problems.append(f"C6 control needle {needle_absent} (known absent) was found: the census matches everything")
    stats["distinct_ids"] = len(ids)
    return problems, stats


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--canon", default=str(ROOT / "Constitution.md"))
    ap.add_argument("--manifest", default=str(ROOT / "progressive" / "rules_manifest.json"))
    ap.add_argument("--rules-dir", default=None, help="directory the manifest 'file' paths are relative to (default: repo root of the manifest's progressive/)")
    ap.add_argument("--needle-present", default="§1")
    ap.add_argument("--needle-absent", default="§11.4.999")
    ap.add_argument("--max-preamble", type=int, default=200, help="most lines allowed before the first heading (the real preamble is about 130)")
    a = ap.parse_args(argv)
    try:
        canon = Path(a.canon).read_text(encoding="utf-8")
        manifest = json.loads(Path(a.manifest).read_text(encoding="utf-8"))
        base = Path(a.rules_dir) if a.rules_dir else Path(a.manifest).resolve().parent.parent
        files = {}
        for r in manifest["rules"].values():
            p = base / r["file"]
            if p.is_file():
                files[r["file"]] = p.read_bytes()
    except (OSError, ValueError, KeyError) as e:
        print(f"canon_census: input unreadable: {e.__class__.__name__}: {e}", file=sys.stderr)
        return 2
    problems, st = check(canon, manifest, files, a.needle_present, a.needle_absent, a.max_preamble)
    print(f"census: {st.get('census_headings')} heading-shaped canon lines, {st.get('distinct_ids')} distinct ids, "
          f"{st.get('manifest_rules')} manifest rules; preamble {st.get('preamble_lines')} lines; "
          f"non-blank lines after preamble: canon {st.get('canon_nonblank_after_preamble')}, rule files {st.get('rule_files_nonblank')}")
    if problems:
        print("canon_census: FAIL", file=sys.stderr)
        for p in problems[:30]:
            print("  " + p, file=sys.stderr)
        return 1
    print("canon_census: OK (every canon line after the preamble is in its own section's rule file; control needles ok)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
