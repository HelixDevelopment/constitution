#!/usr/bin/env python3
"""Review r7: enumerate every fallback / override / error branch in the four changed instruments.

A branch is a line matching one of the per-language MARKERS below (control flow that returns / exits a non-PASS
value, prints a fallback NOTICE / BLIND / FAIL reason, reads an override variable, or swallows an error).
Control needles (§11.4.273): a positive needle known to be present in each file must be found by the SAME
markers, and a fabricated negative needle must not; otherwise the run is BLIND (exit 2) and prints nothing else.
Usage: enumerate_error_branches.py <repo root>   -> TSV on stdout: file<TAB>line<TAB>marker<TAB>text
"""
import re
import sys

ROOT = sys.argv[1]
FILES = {
    "scripts/lib/host_capacity.sh": "sh",
    "scripts/fastcycle/review/lib/precheck_pack_run.py": "py",
    "scripts/host_limits/scan_host_literals.py": "py",
    "scripts/gates/cm_host_limits_derived.sh": "sh",
}
MARKERS = {
    "sh": [
        ("return-nonzero", re.compile(r"\breturn\s+[1-9]")),
        ("exit-nonzero", re.compile(r"\bexit\s+(?:[1-9]|\"?\$)")),
        ("or-fallback", re.compile(r"\|\|\s*(?:\{|return|exit|echo|printf|blind|[a-z_]+=)")),
        ("notice", re.compile(r"_hc_notice|NOTICE")),
        ("override-var", re.compile(r"\$\{?HELIX_[A-Z_]+")),
        ("blind", re.compile(r"\bblind\b")),
    ],
    "py": [
        ("except", re.compile(r"^\s*except\b")),
        ("return-error", re.compile(r"\breturn\s+(?:None|2|1|-1)\b")),
        ("sys-exit", re.compile(r"\bsys\.exit\(")),
        ("blind-or-fail", re.compile(r"VERDICT: (?:BLIND|FAIL)|BLIND|NOT-PRE-EXISTING|BASELINE-GREW|STALE-BASELINE")),
        ("override-env", re.compile(r"os\.environ(?:\.get)?\(|getenv\(")),
        ("fallback-word", re.compile(r"\bfallback\b|\bfall back\b", re.I)),
        # round-2 fixer: a raise is an error branch too (the first enumeration missed it: precheck line 728)
        ("raise", re.compile(r"^\s*raise\b")),
    ],
}
POS = {   # (file, text that MUST be found by some marker on its line)
    "scripts/lib/host_capacity.sh": "_hc_notice",
    "scripts/fastcycle/review/lib/precheck_pack_run.py": "except",
    "scripts/host_limits/scan_host_literals.py": "return None",
    "scripts/gates/cm_host_limits_derived.sh": "blind",
}
NEG = "zq_fabricated_branch_token_7"

rows = []
for rel, lang in FILES.items():
    try:
        lines = open(f"{ROOT}/{rel}", encoding="utf-8").read().split("\n")
    except OSError as e:
        print(f"BLIND: cannot read {rel}: {e}", file=sys.stderr)
        sys.exit(2)
    found_pos = False
    for i, line in enumerate(lines, 1):
        s = line.strip()
        if not s or s.startswith("#") and lang == "sh" and "_hc_notice" not in s:
            continue
        hit = [name for name, rx in MARKERS[lang] if rx.search(line)]
        if NEG in line:
            print(f"BLIND: negative needle matched in {rel}:{i}", file=sys.stderr)
            sys.exit(2)
        if hit:
            if POS[rel] in line:
                found_pos = True
            rows.append((rel, i, ",".join(hit), s[:160]))
    if not found_pos:
        print(f"BLIND: positive control '{POS[rel]}' not found by any marker in {rel}", file=sys.stderr)
        sys.exit(2)
# the negative needle through the same marker path: a fabricated line must match no marker
if any(rx.search(NEG) for lang in MARKERS for _n, rx in MARKERS[lang]):
    print("BLIND: negative needle matched a marker", file=sys.stderr)
    sys.exit(2)
print("file\tline\tmarker\ttext")
for r in rows:
    print("\t".join(str(x) for x in r))
counts = {}
for r in rows:
    counts[r[0]] = counts.get(r[0], 0) + 1
for k, v in counts.items():
    print(f"# {k}: {v} branch lines", file=sys.stderr)
