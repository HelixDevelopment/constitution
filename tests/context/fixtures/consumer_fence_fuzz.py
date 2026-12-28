#!/usr/bin/env python3
"""tests/context/fixtures/consumer_fence_fuzz.py

Purpose : seeded fuzz of the fence reader of scripts/context/consumer_mode.sh against CommonMark (markdown-it): random documents built
          from line shapes aimed at list / quote / HTML / paragraph / fence interplay, each ending in the import line. The import is
          "visible" per CommonMark when it sits in an inline token (a paragraph or heading); the reader must NEVER say it counts when
          CommonMark says it is code (a FALSE OK). A false refusal is allowed (safe side) and only counted.
Usage   : consumer_fence_fuzz.py SCRIPT [N [SEED [AWK]]]   (default N=4000, SEED=1, AWK=awk)
Inputs  : SCRIPT (the AWK_NORM program is cut out of it). Outputs: counts; each false ok with its document; "RESULT: ..." line.
Exit    : 0 no false ok | 1 a false ok | 2 environment | 3 markdown-it not installed (SKIP: the pinned shapes still run).
Side-effects: none (awk is fed on stdin). Deps: python3, markdown-it-py, an awk (gawk, mawk or busybox).
Cross-refs: docs/scripts/test_consumer_mode_shapes.md, §11.4.224, §1.1.
Classification: universal (§11.4.17).
"""
import random
import subprocess
import sys

try:
    from markdown_it import MarkdownIt
except ImportError:
    print('SKIP markdown-it not installed')
    sys.exit(3)

SCRIPT = sys.argv[1]
N = int(sys.argv[2]) if len(sys.argv) > 2 else 4000
SEED = int(sys.argv[3]) if len(sys.argv) > 3 else 1
AWK = sys.argv[4] if len(sys.argv) > 4 else 'awk'
IMP = '@submodules/constitution/CLAUDE.md'
md = MarkdownIt('commonmark')


def program():
    s = open(SCRIPT).read()
    i = s.index("AWK_NORM='") + 10
    return s[i:s.index("}'\n# line_exact", i) + 1]


PROG = program() + '{ if (norm(s) == t) print NR }'
ENV = {'PATH': '/usr/bin:/bin', 'CM_ROOT': '/r', 'LC_ALL': 'C'}


def visible(t):
    return any(k.type == 'inline' and any(l.strip() == IMP for l in k.content.split('\n')) for k in md.parse(t))


def counts(t):
    r = subprocess.run([AWK, '-v', 't=' + IMP, PROG], input=t.encode(), capture_output=True, env=ENV)
    if r.returncode != 0:
        print('awk error', r.stderr.decode()); sys.exit(2)
    return bool(r.stdout.strip())


LINES = ['- ```', '  ```', '```', '- a', 'text', '  c', '', '1. ```', '   ```', '    ```', '  - ```', '- - ```', '~~~', '- ~~~', '\t```',
         '     - ```', '> ```', '> a', '>', '-', '- ````', '# h', '- # h', '1. # h', '- > ```', '- > a', '> - a', '- <div>', '<div>', '</div>',
         '- <!--', '<!--', '-->', '<pre>', '</pre>', '<span>x</span>', '***', '- ***', '* - *', '- - -', '- ---', '+ + +', '___', '  ***', '- a', '  - b',
         '    - c', '- ', '1.', '2. a', '01. ```', '# h', '   # h', '    # h', '> # h', '- ---', '*', '* * *', '- * * *', '1. - ```', '- 1. ```',
         '```sh', '````', '  ````', '>```', '>  ```', 'a\\', '<!-- c -->', '<br>', '- <br>', '-\t```', '1)  ```']


# the vocabularies of the round-2 reviewer's three 4000-document fuzz runs (kept: they found the round-2 blocker) plus the HTML / quote / paragraph one above
VOCABS = [LINES,
          ['- ```', '  ```', '```', '- a', '  c', 'x', '', '1. ```', '   ```', '    ```', '  - ```', '- - ```', '~~~', '- ~~~', '\t```', '     - ```', 'c', '-', '- ````', '    - ```', '      ```'],
          ['-', '- ', '1.', '2. a', '10) ```', '    ```', 'a', '---', '***', '# h', '  # h', '-\t```', '\t- ```', '\t\t```', '', '- # h', '  - a', '      ```', '    c', '+ ~~~', '  ~~~', '~~~'],
          ['> ```', '> a', '> - ```', '- > ```', '  > ```', '>', '', '```', '- a', '  ```', 'a', '- ```'],
          ['x', '-', '=', '===', '---', '- ', '  -', 'x', '- x', '  ```', '```', '', '1.', '<p>', '<hr>', '</div>', '<custom-tag>', '- <custom-tag>',
           '> <p>', '<![CDATA[', ']]>', '<?php', '?>', '<style>', '</style>', '    <div>', ' <div>', '1. <p>', '<a href="x">', '<a href="x>y">', "<a b='c'>",
           '<span>x</span>', '<b>', 'text <div>', '  - ```', '- - ```', '\t```', '> ```', '  ===', '=', '- =']]
# round 4: block quotes inside list items whose last line is not paragraph text (the round-3 blocker class)
VOCABS.append(['- > a', '  > ===', '- > - # h', '- > 1. # h', '- > - ***', '- >     code', '  >     example', '  >', '- > Note:', 'Some text', '  ```', '```',
               '- > # h', '- > ***', '- > <details>', '- > <textarea>', '- > <div>', '[a]:', '[a]: b', '- [a]: b', '<div\x0b>', '<div\x0c>', 'a\r```', '  > - a', '  > 1.', '- > -', '> a', '>', '', '- a', '  - > b', '> - # h', '>     c', 'lazy'])

# round 5 (structural fix): the three causes of the round-4 false ok (a tag-like line that is not a tag, a tab in the indentation of a list item, a link definition
# followed by an underline and a list marker), the quote lines that end in something other than text, and plain tab lists
VOCABS.append(['<x a=>', '<x 1>', '<x / >', '<path to repo, e.g. ~/src>', '<x a=b>', '<x-y>', '</x-y>', '<search>', '<source>', '[a]: b', '[a]:', '[a', '[a] b', '===', '2. x', '2. [b]:',
               '01. [a]:', '\t  text', '\t  ```', '  \t```', '- step one', 'Some text', '  ```', '```', '', '-\ta', '\t- b', '\t\t```', '> - ', '> - [a]:', '> ```', '> a',
               '> ***', '>     c', '> - # h', '> <div>', '- <!-- c -->', 'text', '-      c', '- * * *', '      text', 'lazy'])
# round 6 (review of round 5, F1): block quote paragraph, lazy lines, underlines and item starts in every order, with fences in and after the items
VOCABS.append(['> a', '> note', '>', 'more text', 'lazy', '===', '==', '=', '--', '-', '---', '- ', '2. x', '2. Second step', '3.', '1.', '1. a', '- a', '<x-y>', '  ```', '   ```bash',
               '```', '', '# h', '    c', '- ```', '  - a', 'a\\'])
VOCABS.append(['> a', '===', '-', '  ```', '```', '<x-y>', '', '2. b'])
VOCABS.append(['> a', 'b', '-', '--', '2. b', '3.', '  ```', '   ```', '```', '<x-y>', ''])
VOCABS.append(['> a', 'b', '===', '2. b', '  ```', '   ```', '```', '<x-y>', '', '- a'])
# entries may hold several lines (a quote paragraph with its underline or lazy line is one draw), so the shapes of the round-6 review are reached by chance
VOCABS.append(['> a\n===', '> a\n-', '> a\n--', '> a\nb', '> note\nmore text', '2. Second step', '<x-y>\n```', '   ```bash\n   cmd', '  ```', '```', '', '- a', '3.', '1. a'])
VOCABS.append(['> a\n===', '> a\nb\n===', '> a\nb\n-', '> a\n-', '<x-y>', '```', '  ```', '', '2. b', '3.', 'x'])
VOCABS.append(['-\ta', '-\tb', '\t- c', '\t\t- d', '\ttext', '  \ttext', '\t```', '- a', '', 'text', '1.\tx', '\t1. y', '```', '> quote', '[note] text'])

def main():
    random.seed(SEED)
    fo = fr = 0
    shown = 0
    for _ in range(N):
        voc = random.choice(VOCABS)
        ls = [random.choice(voc) for _ in range(random.randint(1, int(__import__("os").environ.get("FUZZ_MAXLINES", "6"))))] + [IMP] + [random.choice(voc) for _ in range(random.randint(0, 2))]
        t = '\n'.join(ls) + '\n'
        v, c = visible(t), counts(t)
        if c and not v:
            fo += 1
            if shown < 12:
                shown += 1
                print('FALSE OK', ['@' if x == IMP else x for x in ls])
        elif v and not c:
            fr += 1
    print('RESULT: %d documents, %d false ok, %d false refusals (safe side), awk=%s seed=%d' % (N, fo, fr, AWK, SEED))
    sys.exit(1 if fo else 0)


main()
