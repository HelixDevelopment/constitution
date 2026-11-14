"""fill_readme.py - round-3 fixer: put the measured fragments into the round-3 README.

Usage: python3 -I fill_readme.py README FRAG_DIR
  README    docs/qa/guard_case_alt_2026_11_13/round3/README.md (edited in place)
  FRAG_DIR  a directory with one Markdown file per placeholder: @@NAME@@ <- NAME.lower() + ".md". A fragment
            that is one line is put in the running text; a longer one is put in as a block. Fragments are
            made from measured outputs (frag_red.py, frag_inventory.py, score_devstdin.py, sets_table.py, ...)
            or written by hand from them (see the README's Files section).
Exits 1 when a fragment is missing or empty, or when any @@...@@ is left; the README is written only when
every placeholder was filled.
"""
import os
import re
import sys


def main():
    readme, frag = sys.argv[1:3]
    text = open(readme, encoding="utf-8").read()
    names = sorted(set(re.findall(r"@@([A-Z_0-9]+)@@", text)))
    for name in names:
        p = os.path.join(frag, name.lower() + ".md")
        if not os.path.isfile(p) or not open(p, encoding="utf-8").read().strip():
            print("MISSING fragment %s" % p, file=sys.stderr)
            return 1
        text = text.replace("@@%s@@" % name, open(p, encoding="utf-8").read().strip("\n"))
        print("filled %s" % name)
    left = re.findall(r"@@[A-Z_0-9]+@@", text)
    if left:
        print("LEFT: %s" % ", ".join(left), file=sys.stderr)
        return 1
    open(readme, "w", encoding="utf-8").write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
