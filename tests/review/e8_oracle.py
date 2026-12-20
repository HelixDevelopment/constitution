#!/usr/bin/env python3
"""Independent reference oracle for rule e8 of scripts/review/pre_review_checklist.sh (test-side only).

Written from the rule text in the script header (section "Checks and rule ids", e-userpath) and the guide, NOT from the
awk: an occurrence of a local account name in a changed path is a finding iff the byte before it and the byte after it
are both not in [0-9A-Za-z] (ASCII); path start and path end count as not alphanumeric; every occurrence is judged;
adjacent occurrences border each other and are not flagged; matching is case-sensitive. TAB, LF and CR in a path are
replaced by '?' first, and the printed path has every name replaced by <U> (names in the given order).
No regular expression and no index()/find(): every start offset is compared byte by byte.

  e8_oracle.py PATHS.nul     names from env ORACLE_NAMES (newline-separated); prints the redacted path of every cell that
                             the rule flags, one per line (unsorted). Exit 2 (BLIND) when there is no name or no input.
"""
import os
import sys


def is_alnum(b):
    return (0x30 <= b <= 0x39) or (0x41 <= b <= 0x5A) or (0x61 <= b <= 0x7A)


def flagged(p, name):
    n = len(name)
    for i in range(0, len(p) - n + 1):
        same = True
        for j in range(n):
            if p[i + j] != name[j]:
                same = False
                break
        if not same:
            continue
        pre = p[i - 1] if i > 0 else None
        post = p[i + n] if i + n < len(p) else None
        if (pre is None or not is_alnum(pre)) and (post is None or not is_alnum(post)):
            return True
    return False


def sanitize(p):
    return bytes(63 if c in (9, 10, 13) else c for c in p)


def main():
    names = [x for x in os.environb.get(b"ORACLE_NAMES", b"").split(b"\n") if x]
    if not names:
        print("BLIND: no names", file=sys.stderr)
        return 2
    data = open(sys.argv[1], "rb").read()
    paths = [p for p in data.split(b"\0") if p]
    if not paths:
        print("BLIND: empty input", file=sys.stderr)
        return 2
    out = sys.stdout.buffer
    for p in paths:
        d = sanitize(p)
        if any(flagged(d, nm) for nm in names):
            r = d
            for nm in names:
                r = r.replace(nm, b"<U>")
            out.write(r + b"\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
