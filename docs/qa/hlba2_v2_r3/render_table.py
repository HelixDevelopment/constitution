#!/usr/bin/env python3
"""Renders decision_table.tsv as the Markdown table of the proposal. `--check DOC` verifies that the
text between the two DECISION-TABLE marker comments of DOC is byte-identical to the rendering."""
import csv, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
def render():
    rows = list(csv.DictReader(open(os.path.join(HERE, "decision_table.tsv")), delimiter="\t"))
    out = ["| Row | Gate | Exit | Waiver scope | Fires when | Trigger fixtures | Near-miss fixtures (must not fire) | Also fires |", "| --- | --- | --- | --- | --- | --- | --- | --- |"]
    for r in rows:
        low = r["id"].lower().replace("-", "_")
        f = lambda s: ", ".join(f"`{x}`" for x in s.split(",") if x) or "-"
        out.append(f"| {r['id']} | {r['gate']} | {r['exit']} | {r['scope']} | {r['condition']} | {f(r['trigger'])} | {f(r['near'])} | {r['also'] or '-'} |")
    return "\n".join(out)
if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        t = open(sys.argv[2]).read()
        a = t.index("<!-- DECISION-TABLE BEGIN -->\n") + len("<!-- DECISION-TABLE BEGIN -->\n"); b = t.index("\n<!-- DECISION-TABLE END -->")
        ok = t[a:b] == render(); print("DOC TABLE MATCHES decision_table.tsv" if ok else "DOC TABLE DIFFERS"); sys.exit(0 if ok else 1)
    print(render())
