#!/usr/bin/env python3
"""tests/context/fixtures/consumer_mutants.py

Purpose : mutant table of the WP12 mutation runner (tests/context/test_consumer_mode_mutation.sh). Each row is one edit of a
          shipped script: name, source file, the suite kind that must kill it, the exact old text (must occur exactly once), the new text.
Usage   : consumer_mutants.py list                  -> "name kind" per line
          consumer_mutants.py apply NAME OUTFILE    -> writes the mutated copy of the source, prints the source path
          consumer_mutants.py verify                -> checks every edit applies exactly once
Exit    : 0 ok | 1 an edit did not apply exactly once | 2 usage.
Side-effects: apply writes OUTFILE only. Reads the shipped scripts (cwd = repo root).
Cross-refs: docs/scripts/test_consumer_mode_mutation.md, §1.1, §11.4.224.
Classification: universal (§11.4.17).
"""
import sys

CM = 'scripts/context/consumer_mode.sh'
M = []


def add(name, src, kind, old, new):
    M.append((name, src, kind, old, new))


# Rows are filled by consumer_mutants_rows.py (kept separate so each edit is one readable line).
sys.path.insert(0, 'tests/context/fixtures')
import consumer_mutants_rows as R  # noqa: E402

R.fill(add, CM)


def main(a):
    if len(a) >= 2 and a[1] == 'list':
        for n, s, k, o, nw in M:
            print(n, k)
        return 0
    if len(a) >= 2 and a[1] == 'verify':
        rc = 0
        for n, s, k, o, nw in M:
            c = open(s).read().count(o)
            if c != 1:
                print('%s: old text occurs %d times' % (n, c))
                rc = 1
        return rc
    if len(a) == 4 and a[1] == 'apply':
        for n, s, k, o, nw in M:
            if n == a[2]:
                t = open(s).read()
                if t.count(o) != 1:
                    print('edit applies %d times' % t.count(o), file=sys.stderr)
                    return 1
                open(a[3], 'w').write(t.replace(o, nw))
                print(s)
                return 0
        print('unknown mutant', file=sys.stderr)
        return 2
    print('usage: consumer_mutants.py list | verify | apply NAME OUTFILE', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv))
