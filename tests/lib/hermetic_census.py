#!/usr/bin/env python3
"""tests/lib/hermetic_census.py -- the hermetic-home CENSUS (F-R4-1/-12 class, round 5).

Question it answers, for EVERY shell test, gate and mutation script in the tree: can this script reach pi, claude,
kimi, opencode, npm, npx, setup.sh, post_update_hook.sh, install_agent_extensions.sh, install_cli_agent_plugins.sh
(or the installer/updater that runs them), and if so does it use the ONE shared sandbox (tests/lib/hermetic_home.sh)?
Four review rounds each found one more script that did not; this census makes "one more script" a FAIL.

A CANDIDATE is a script whose NON-COMMENT lines match TRIGGER (a broad, over-inclusive pattern). Every candidate
needs exactly one row in the census file (TSV: path, class, sha256, note):
  HH     the file sources tests/lib/hermetic_home.sh AND calls hh_init on a code line (verified here, from text)
  INERT  reviewed: it only names the entry points as data (grep/sed/cp targets, text); the row pins the file's
         sha256, so ANY edit sends it back to review (a stale hash is a FAIL)
  OWED   reaches (or may reach) an entry point and is not yet sandboxed; the note names the tracked item. The
         number of OWED rows may never exceed the header line `#OWED_MAX=<n>` (a ratchet: it only goes down)
Verdicts: PASS (exit 0) | FAIL (exit 1: a candidate with no row, an HH row without helper+hh_init, an INERT row
whose hash drifted, a row for a missing file, an unknown class, OWED above the ratchet) | BLIND (exit 2: no
candidate found, unreadable census, or the built-in needle failed -- a scan that cannot see is never a PASS).
Usage: hermetic_census.py --root DIR --census FILE [--list FILE] | --root DIR [--list FILE] --candidates   (--list: newline-separated relative paths,
default `git ls-files` in DIR, else a walk). Python is run with -I by the caller.
"""
import hashlib, os, re, subprocess, sys

PATHSEL = re.compile(r'(^tests/|/tests/|(^|/)test_[^/]*\.sh$|_test\.sh$|mutation[^/]*\.sh$|(^|/)mutants[^/]*\.sh$)')
EXCLUDE = {'tests/lib/hermetic_home.sh', 'tests/lib/test_hermetic_home.sh',
           'tests/lib/test_hermetic_census.sh'}
TRIGGER = re.compile(
    r'(setup\.sh|post_update_hook|install_agent_extensions|install_cli_agent_plugins|install_pi_required|'
    r'update_agent_extensions|scripts/update\.sh|install_constitution\.sh|update_constitution\.sh|'
    r'\$\{?INSTALLER\}?|\$\{?UPDATER\}?|jev-setup|jev/bootstrap|'
    r'(^|[;&|(`]|\$\(|\s)(pi|claude|kimi|opencode|npm|npx)\s+(list|install|-p|run|i|exec|config|update|login)\b)')
CLASSES = {'HH', 'INERT', 'OWED'}


def code_lines(text):
    return [l for l in text.split('\n') if not l.lstrip().startswith('#')]


def is_candidate(text):
    return any(TRIGGER.search(l) for l in code_lines(text))


def strip_comment(line):
    """Drop a trailing `# ...` comment (a # at a word start, outside quotes)."""
    q = None
    for i, ch in enumerate(line):
        if q:
            if ch == q: q = None
        elif ch in '\'"': q = ch
        elif ch == '#' and (i == 0 or line[i - 1] in ' \t;'): return line[:i]
    return line


HH_CALL = re.compile(r'(^\s*|[;&|({]\s*|\b(then|do|else)\s+)hh_init\b')


def has_helper(text):
    code = [strip_comment(l) for l in code_lines(text)]
    unquoted = [re.sub(r'"[^"]*"|\'[^\']*\'', '""', l) for l in code]   # a hh_init inside a string is not a call
    return any('hermetic_home.sh' in l for l in code) and any(HH_CALL.search(l) for l in unquoted)


def list_files(root, listfile):
    if listfile:
        return [l for l in open(listfile).read().split('\n') if l]
    try:
        out = subprocess.check_output(['git', '-C', root, 'ls-files'], text=True, stderr=subprocess.DEVNULL)
        return [l for l in out.split('\n') if l]
    except Exception:
        res = []
        for d, _, fs in os.walk(root):
            for f in fs:
                res.append(os.path.relpath(os.path.join(d, f), root))
        return res


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


def main(argv):
    root = census = listfile = None
    only_candidates = '--candidates' in argv
    argv = [a for a in argv if a != '--candidates']
    i = 1
    while i < len(argv):
        if argv[i] == '--root': root = argv[i + 1]; i += 2
        elif argv[i] == '--census': census = argv[i + 1]; i += 2
        elif argv[i] == '--list': listfile = argv[i + 1]; i += 2
        else: print('usage: hermetic_census.py --root DIR --census FILE [--list FILE]', file=sys.stderr); return 2
    if only_candidates and root:
        for rel in sorted(r for r in list_files(root, listfile) if r.endswith('.sh') and r not in EXCLUDE and PATHSEL.search(r)):
            p = os.path.join(root, rel)
            if os.path.isfile(p) and is_candidate(open(p, errors='replace').read()): print(rel)
        return 0
    if not root or not census or not os.path.isfile(census):
        print('BLIND: census file missing or unreadable'); return 2
    rows, owed_max = {}, None
    for ln in open(census).read().split('\n'):
        if ln.startswith('#OWED_MAX='):
            try: owed_max = int(ln.split('=', 1)[1])
            except ValueError: print('BLIND: bad #OWED_MAX'); return 2
            continue
        if not ln.strip() or ln.startswith('#'): continue
        f = ln.split('\t')
        if len(f) < 4: print('FAIL: malformed census row: %r' % ln[:80]); return 1
        if f[0] in rows: print('FAIL: duplicate census row: %s' % f[0]); return 1
        rows[f[0]] = f
    if owed_max is None: print('BLIND: census has no #OWED_MAX header'); return 2
    cands = []
    for rel in list_files(root, listfile):
        if not rel.endswith('.sh') or rel in EXCLUDE or not PATHSEL.search(rel): continue
        p = os.path.join(root, rel)
        if not os.path.isfile(p): continue
        try: text = open(p, errors='replace').read()
        except OSError: continue
        if is_candidate(text): cands.append((rel, text, p))
    if not cands: print('BLIND: no candidate script found (a scan that cannot see is not a PASS)'); return 2
    bad, seen, owed = [], set(), 0
    for rel, text, p in cands:
        seen.add(rel)
        r = rows.get(rel)
        if r is None: bad.append('%s: candidate with NO census row (reaches an entry point or CLI; classify it)' % rel); continue
        cls = r[1]
        if cls not in CLASSES: bad.append('%s: unknown class %r' % (rel, cls)); continue
        if cls == 'HH' and not has_helper(text): bad.append('%s: class HH but it does not source hermetic_home.sh and call hh_init on a code line' % rel)
        if cls == 'INERT' and r[2] != sha(p): bad.append('%s: class INERT but the file changed since its review (sha256 drift); re-review and update the row' % rel)
        if cls == 'OWED': owed += 1
    for rel in rows:
        if rel not in seen:
            # a row for a file that is gone, or that no longer matches TRIGGER, is stale
            bad.append('%s: stale census row (file absent or no longer a candidate)' % rel)
    if owed > owed_max: bad.append('OWED rows %d exceed the ratchet #OWED_MAX=%d' % (owed, owed_max))
    n = {c: sum(1 for r in rows.values() if r[1] == c) for c in CLASSES}
    if bad:
        for b in bad: print('FAIL: ' + b)
        print('CENSUS FAIL candidates=%d HH=%d INERT=%d OWED=%d' % (len(cands), n['HH'], n['INERT'], n['OWED'])); return 1
    print('CENSUS PASS candidates=%d HH=%d INERT=%d OWED=%d (ratchet %d)' % (len(cands), n['HH'], n['INERT'], n['OWED'], owed_max)); return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
