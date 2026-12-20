#!/usr/bin/env python3
"""Round-7 (vehicle gates-main-structural) META cases for CM-KILLPG-PGID-GUARD (§11.4.263): the string pipeline's
prefix-case, whitespace-class and quoting-class members, one case per member (review r5 R5-04: MK1 'r' vs 'R' prefix,
MK2 the blank class of a list item, MK6 the item quoting, R-KR5F the backslash escape).

Built in Python so no destructive payload sits in a shell heredoc or string (§11.4.287(D)).
Usage:  killpg_round7_cases.py <outdir>   writes <outdir>/<id>/<path> and <outdir>/MANIFEST.tsv
        MANIFEST.tsv rows: id <TAB> expected_rc <TAB> required output substrings joined by '|' (empty here)
Control needle c00: a shape every earlier gate version already caught, proving the instrument sees this class.
"""
import itertools
import os
import sys

CASES = []


def add(i, text, rc, rel='a.py'):
    CASES.append((i, rel, text, rc, ''))


add('c00', 'import os\nos.system("kill -9 -1")\n', 1)

# ---- prefix class: every case spelling of r / f / b prefixes (raw keeps its backslash-n: one command) ----------
raw_f = ['rf', 'rF', 'Rf', 'RF', 'fr', 'fR', 'Fr', 'FR']
for n, pre in enumerate(raw_f):
    add('u1%d' % n, 'import os\nos.system(%s"echo {x}\\nkill -9 -1")\n' % pre, 0)   # raw: golden-FALSE
for n, pre in enumerate(['f', 'F']):
    add('u2%d' % n, 'import os\nos.system(%s"echo {x}\\nkill -9 -1")\n' % pre, 1)  # not raw: a second command
for n, pre in enumerate(['rb', 'rB', 'Rb', 'RB', 'br', 'bR', 'Br', 'BR']):
    add('u3%d' % n, 'import os\nos.system(%s"kill -s 0 1\\nkill -9 -1")\n' % pre, 0)
for n, pre in enumerate(['b', 'B']):
    add('u4%d' % n, 'import os\nos.system(%s"kill -s 0 1\\nkill -9 -1")\n' % pre, 1)
for n, pre in enumerate(['r', 'R']):
    add('u5%d' % n, 'import os\nos.system(%s"echo a\\nkill -9 -1")\n' % pre, 0)
for n, pre in enumerate(['u', 'U']):
    add('u6%d' % n, 'import os\nos.system(%s"echo a\\nkill -9 -1")\n' % pre, 1)

# ---- blank class of a list item: one argument holding any whitespace is ONE argument (quoted in the record) ------
for n, (name, esc) in enumerate([('tab', '\\t'), ('vt', '\\x0b'), ('ff', '\\x0c'), ('nbsp', '\\xa0'), ('sp', ' ')]):
    sp = esc
    add('w1%d' % n, 'import subprocess\nsubprocess.run(["pkill", "-f", "a%s-g%s1"])\n' % (sp, sp), 0)      # a pattern
    add('w2%d' % n, 'import subprocess\nsubprocess.run(["pkill", "-f", "a%s-b", "-g", "1"])\n' % sp, 1)     # then a real -g 1
add('w30', 'import subprocess\nsubprocess.run(["pkill", "-f", "a\t-g\t1"])\n', 0)      # a literal TAB in the source
add('w31', 'import subprocess\nsubprocess.run(["pkill", "-f", "a\t-b", "-g", "1"])\n', 1)

# ---- quoting class of a list item: every quote or backslash inside a blank-holding item is neutralised ----------
add('q10', 'import subprocess\nsubprocess.run(["pkill", "-f", "x\' -g 1 \'y"])\n', 0)               # single quotes
add('q11', 'import subprocess\nsubprocess.run(["pkill", "-f", "x\' \\" -g 1 \\" \'y"])\n', 0)        # both kinds
add('q12', 'import subprocess\nsubprocess.run(["pkill", "-f", "x\' -b", "-g", "1"])\n', 1)
add('q20', 'import subprocess\nsubprocess.run(["pkill", "-f", "x -g 1\\\\", "-g", "1"])\n', 1)        # value ends in a backslash
add('q21', 'import subprocess\nsubprocess.run(["pkill", "-f", "a\\\\\\" -g 1"])\n', 0)               # value a\" -g 1: one pattern
add('q22', 'import subprocess\nsubprocess.run(["pkill", "-f", "a\\\\b -g 1"])\n', 0)                 # backslash in the middle
add('q23', 'import subprocess\nsubprocess.run(["pkill", "-f", "a\\\\ -g 1", "-g", "1"])\n', 1)       # a\ then a real -g 1
add('q24', 'import subprocess\nsubprocess.run(["pkill", "-f", "$a -g 1"])\n', 0)                    # a $ is the shell's: but inside quotes it is a pattern
add('q25', 'import subprocess\nsubprocess.run(["pkill", "-f", "`x` -g 1"])\n', 0)                   # a backtick inside the quoted pattern


def main():
    out = sys.argv[1]
    man = []
    for i, rel, text, rc, outreq in CASES:
        p = os.path.join(out, i, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w', encoding='utf-8', newline='') as fh:
            fh.write(text)
        man.append('%s\t%d\t%s' % (i, rc, outreq))
    with open(os.path.join(out, 'MANIFEST.tsv'), 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(man) + '\n')


if __name__ == '__main__':
    main()
