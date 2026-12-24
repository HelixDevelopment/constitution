#!/usr/bin/env python3
"""cm_submodule_pin_not_downgraded_shards.py -- shard map and partition check of the pin mutation test (CON-PENDING-TRIAGE-B5).

Purpose   `map` prints the connected groups that MUST run in one shard; `check N` proves, without running a single mutant,
          that the N shards partition every mutant and proof exactly once, that every group is whole inside one shard,
          that no shard is empty and that the bash and python hashes agree.
Usage     shards.py map                      -> name TAB root, one line per name of a group of two or more names
          shards.py check <N> [--dir <gates dir>]   -> findings on stdout, exit 0 (clean), 1 (findings), 2 (usage or unreadable)
          shards.py names                    -> every statically registered mutant / proof name, one per line
Inputs    the test file, the inventory (rows: id, anchor, mutants, proofs, need, reason), the generated-members ledger and
          the members equivalence map, all next to this file (or under --dir).
Groups    union of the names of one inventory row (mutants and proofs), and of a generated member with its claimed proof.
          Site-table rows name one mutant each and need no group. root(name) = smallest name of the group (or the name).
Hash      pin_shard_hash: djb2 mod 2147483647 over the bytes; the same function lives in the sourced bash library.
Exit      0 clean, 1 findings, 2 usage / unreadable input.
"""
import os
import re
import subprocess
import sys

DIR = os.path.dirname(os.path.abspath(__file__))
TEST = 'cm_submodule_pin_not_downgraded_mutation_test.sh'
LIB = 'cm_submodule_pin_not_downgraded_shard_lib.sh'
SELFTESTS = ('selftest-date-skew', 'selftest-resource-failure')


def pin_shard_hash(s):
    h = 5381
    for c in s.encode('utf-8'):
        h = (h * 33 + c) % 2147483647
    return h


def pin_shard_of(root, n):
    return pin_shard_hash(root) % n + 1


def rows(path):
    out = []
    with open(path, encoding='utf-8') as fh:
        for ln in fh:
            ln = ln.rstrip('\n')
            if ln and not ln.startswith('#'):
                out.append(ln.split('\t'))
    return out


def names(d):
    t = open(os.path.join(d, TEST), encoding='utf-8').read()
    reg = set(re.findall(r'^  (?:mutant|mutf|hkmutf|eqp) ([^ \n]+)', t, re.M))
    gen = {r[0] for r in rows(os.path.join(d, 'cm_submodule_pin_not_downgraded_members.tsv')) if len(r) >= 6 and r[5] == 'viable'}
    return reg | gen | set(SELFTESTS)


def groups(d, skip_union=False):
    par = {}

    def find(x):
        par.setdefault(x, x)
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            par[max(ra, rb)] = min(ra, rb)   # the smaller name stays the root
    for r in rows(os.path.join(d, 'cm_submodule_pin_not_downgraded_inventory.tsv')):
        if len(r) != 6:
            continue
        ns = [m for m in (r[2].split(',') + r[3].split(',')) if m and m != '-']
        for m in ns:
            find(m)
        if not skip_union:
            for m in ns[1:]:
                union(ns[0], m)
    for r in rows(os.path.join(d, 'cm_submodule_pin_not_downgraded_members_eq.tsv')):
        if len(r) >= 2:
            find(r[0]); find(r[1])
            if not skip_union:
                union(r[0], r[1])
    return {x: find(x) for x in list(par)}


def cmd_map(d):
    g = groups(d)
    size = {}
    for x, r in g.items():
        size[r] = size.get(r, 0) + 1
    for x in sorted(g):
        if size[g[x]] > 1:
            print(f'{x}\t{g[x]}')
    return 0


def check(d, n):
    bad = []
    nm = names(d)
    g = groups(d)
    root = lambda x: g.get(x, x)
    # one bash process answers the bash hash of every root, from the sourced library
    roots = sorted({root(x) for x in nm})
    script = '. "$1"; shift; for r in "$@"; do printf "%s\\t%s\\n" "$r" "$(pin_shard_hash "$r")"; done'
    p = subprocess.run(['bash', '-c', script, '_', os.path.join(d, LIB)] + roots, capture_output=True, text=True)
    bh = {}
    for ln in p.stdout.splitlines():
        a, _, b = ln.partition('\t')
        bh[a] = b
    for r in roots:
        if bh.get(r) != str(pin_shard_hash(r)):
            bad.append(f'HASH {r}: bash {bh.get(r)} != python {pin_shard_hash(r)}')
    shard = {x: int(bh.get(root(x), '0')) % n + 1 for x in nm}      # the shard the BASH library assigns
    cnt = [0] * (n + 1)
    for x in nm:
        cnt[shard[x]] += 1
    for k in range(1, n + 1):
        if cnt[k] == 0:
            bad.append(f'EMPTY shard {k}/{n}')
    if sum(cnt) != len(nm):
        bad.append(f'COVER {sum(cnt)} assigned of {len(nm)} names')
    # closure, recomputed from the inventory rows themselves (independent of groups())
    for r in rows(os.path.join(d, 'cm_submodule_pin_not_downgraded_inventory.tsv')):
        if len(r) != 6:
            continue
        ns = [m for m in (r[2].split(',') + r[3].split(',')) if m and m != '-']
        ss = {shard.get(m) for m in ns}
        if len(ss) > 1:
            bad.append(f'SPLIT inventory row {r[0]}: its mutants and proofs fall into shards {sorted(s for s in ss if s)}')
        for m in ns:
            if m not in shard:
                bad.append(f'UNREG inventory row {r[0]} names {m}, which is not a registered mutant or proof')
    for r in rows(os.path.join(d, 'cm_submodule_pin_not_downgraded_members_eq.tsv')):
        if len(r) >= 2 and shard.get(r[0]) != shard.get(r[1]):
            bad.append(f'SPLIT members_eq {r[0]} and its proof {r[1]} fall into shards {shard.get(r[0])} and {shard.get(r[1])}')
    print(f'shards check: N {n}, names {len(nm)}, groups {len(set(root(x) for x in nm))}, per shard {cnt[1:]}, findings {len(bad)}')
    for b in bad:
        print('BAD  ' + b)
    return 1 if bad else 0


def main(a):
    d = DIR
    if '--dir' in a:
        i = a.index('--dir')
        d = a[i + 1] if i + 1 < len(a) else ''
        a = a[:i] + a[i + 2:]
    if not d or not os.path.isdir(d):
        print('shards.py: --dir needs a directory', file=sys.stderr)
        return 2
    try:
        if a[:1] == ['map'] and len(a) == 1:
            return cmd_map(d)
        if a[:1] == ['names'] and len(a) == 1:
            print('\n'.join(sorted(names(d))))
            return 0
        if a[:1] == ['check'] and len(a) == 2 and re.fullmatch(r'[1-9][0-9]*', a[1]):
            return check(d, int(a[1]))
    except OSError as e:
        print(f'shards.py: unreadable input: {e}', file=sys.stderr)
        return 2
    print('usage: shards.py map | names | check <N> [--dir <dir>]', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
