#!/usr/bin/env python3
"""tests/lib/hermetic_census.py -- the hermetic-home CENSUS, defined BY REACH (round 6, structural replacement).

Question it answers, for EVERY shell test, gate and mutation script (and test library) in the tree: can this script REACH
a real CLI that owns per-user config (pi, claude, kimi, opencode, codex, gemini, kilo, qwen, npm, npx) or an installer
that runs one (setup.sh, post_update_hook.sh, install_*.sh, ...), DIRECTLY, through a VARIABLE or WRAPPER ("$PI" --print,
cma_run, pi_doctor), or by sourcing/running another script that does? If so it needs exactly one census row.

(SRC resolves the sourced path, never a bare basename; a script classed HH or INERT does not pass reach on to its caller.)
REACH (a script is a CANDIDATE when any code line, comments stripped, shows one of):
  ENTRY  an installer/updater/hook entry-point name        CMD  a guarded CLI at command position with ANY arguments
  VAR    a CLI held in a variable ($PI, ${CLAUDE_BIN}, ...) WRAP  a wrapper (cma_run, pi_doctor, ...)
  SRC    it sources or runs another candidate (fixed point)  -- so a test that only calls a library that reaches a CLI counts
Classes (TSV: path, class, sha256, note):
  HH     sources tests/lib/hermetic_home.sh and calls hh_init. Proven AT RUN TIME, not by text: the file is run under a
         scratch HOME with a decoy environment and guard stubs first on PATH, with HH_CENSUS_PROBE set; the helper writes a
         proof right after hh_init's own assertion and exits. The census FAILs unless the proof shows: the sandbox is
         inside the scratch dir, HOME is its callerhome, every CLI in this file's own FULLSET resolves to a guard stub
         inside the sandbox (when stubs are on), every config variable in UNSET_VARS is gone, and NO guard stub was
         reached before hh_init (so hh_init after the entry point, in a never-called function, or after `exit` all FAIL).
  INERT  reviewed: only names the entry points as data. sha256-pinned (any edit sends it back to review).
  LIVE   a DELIBERATE live leg (§11.4.289: the real CLI with real config is the point). sha256-pinned, the note starts
         "live leg:" and states why; it must be in the baseline.
  OWED   reaches a CLI and is not yet sandboxed; the note names the tracked item; it must be in the baseline.
BASELINE (tests/lib/hermetic_census_baseline.txt, lines `OWED<TAB>path` / `LIVE<TAB>path`): the names of every OWED and
LIVE script ever accepted. Every OWED/LIVE row must be listed there (same class), every baseline line must have a row of
that class (adopting a script means removing it from the baseline), and `#OWED_COUNT=` / `#LIVE_COUNT=` in the census
must equal the row counts EXACTLY. With --prev-baseline FILE (the baseline of the previous commit) any name that is new
is a FAIL: an adopted script can never be swapped for a new unsandboxed one (F-R5-1e).
Verdicts: PASS (0) | FAIL (1) | BLIND (2: census/baseline unreadable, no candidate, bad counts header).
Usage: hermetic_census.py --root DIR --census FILE --baseline FILE [--prev-baseline FILE] [--list FILE] [--no-probe-timeout N]
       hermetic_census.py --root DIR [--list FILE] --candidates      (python is run with -I by the caller)
"""
import hashlib, os, re, shutil, subprocess, sys, tempfile

PATHSEL = re.compile(r'(^tests/|/tests/|(^|/)test_[^/]*\.sh$|_test\.sh$|mutation[^/]*\.sh$|(^|/)mutants[^/]*\.sh$)')
EXCLUDE = {'tests/lib/hermetic_home.sh', 'tests/lib/test_hermetic_home.sh', 'tests/lib/test_hermetic_home_mutation.sh',
           'tests/lib/test_hermetic_census.sh'}
CLIS = 'pi|claude|kimi|opencode|codex|gemini|kilo|qwen|npm|npx'
FULLSET = 'pi claude kimi opencode codex gemini kilo qwen npm npx'.split()
UNSET_VARS = 'PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME'.split()
ENTRY = re.compile(
    r'(setup\.sh|post_update_hook|install_agent_extensions|install_cli_agent_plugins|install_pi_required|'
    r'update_agent_extensions|scripts/update\.sh|install_constitution\.sh|update_constitution\.sh|'
    r'\$\{?INSTALLER\}?|\$\{?UPDATER\}?|jev-setup|jev/bootstrap)')
CMD = re.compile(r'(^\s*|[;&|({`]\s*|\$\(\s*|\b(then|do|else|exec|time|command|timeout|nice|env)\s+(\S+\s+)*?)(%s)(?=\s|$|;|\)|")' % CLIS)
_VARTOK = (r'"?\$\{?(PI|CLAUDE|KIMI|OPENCODE|NPM|NPX|CODEX|GEMINI|[A-Z_]+_(PI|CLAUDE|KIMI|NPM)(_BIN|_CMD)?|'
           r'(PI|CLAUDE|KIMI|NPM)_(BIN|CMD|EXE))\}?"?(?=\s|$|;|\))')
# a CLI held in a variable counts when the variable is USED as a command (`"$PI" --print`, `timeout 5 "$PI" ...`), not when
# it is assigned or defaulted (`PI="${PI:-pi}"`)
VAR = re.compile(r'(^\s*|[;&|({`]\s*|\$\(\s*|\b(then|do|else|exec|time|command|timeout|nice|env)\s+(\S+\s+)*?)' + _VARTOK)
LOOKUP = re.compile(r'\b(command\s+-[vV]|type(\s+-[tPp])?|which|hash)\s+(%s)\b' % CLIS)   # `command -v pi`: a lookup, not a run
WRAP = re.compile(r'\b(cma_run|cma_run_provider|pi_doctor|claude_run|kimi_run|run_pi)\b')
CLASSES = {'HH', 'INERT', 'LIVE', 'OWED'}


def code_lines(text):
    return [l for l in text.split('\n') if not l.lstrip().startswith('#')]


def strip_comment(line):
    """Drop a trailing `# ...` comment (a # at a word start, outside quotes)."""
    q = None
    for i, ch in enumerate(line):
        if q:
            if ch == q: q = None
        elif ch in '\'"': q = ch
        elif ch == '#' and (i == 0 or line[i - 1] in ' \t;'): return line[:i]
    return line


def direct_reach(text):
    """Kinds of direct reach found on code lines (empty set = none)."""
    kinds = set()
    for l in code_lines(text):
        l = LOOKUP.sub('', strip_comment(l))
        if ENTRY.search(l): kinds.add('ENTRY')
        if CMD.search(l): kinds.add('CMD')
        if VAR.search(l): kinds.add('VAR')
        if WRAP.search(l): kinds.add('WRAP')
    return kinds


def is_candidate(text):
    return bool(direct_reach(text))


SRC_CALL = re.compile(r'(?:^|[\s;&|(`"\'=])(?:\.|source|bash|sh|exec)\s+(.*)$')
SH_TOKEN = re.compile(r'(?:\$\{?[A-Za-z_][A-Za-z0-9_]*\}?)?([A-Za-z0-9_./+-]+\.sh)\b')


def sourced_tails(text):
    """The path tail of every .sh file named after a sourcing/running word on a code line (`. "$(dirname "$0")/lib.sh"`
    -> `lib.sh`; `bash "$ROOT/tests/x/t.sh"` -> `tests/x/t.sh`): leading `/`, `./` and `../` are dropped."""
    out = set()
    for l in code_lines(text):
        l = strip_comment(l)
        for m in SRC_CALL.finditer(l):
            for tok in SH_TOKEN.findall(m.group(1)):
                t = re.sub(r'^(/|\./|\.\./)+', '', tok)
                if t: out.add(t)
    return out


FUNC_START = re.compile(r'^(\s*)(?:function\s+)?([A-Za-z_][A-Za-z0-9_:.-]*)\s*\(\)\s*\{(.*)$|^(\s*)function\s+([A-Za-z_][A-Za-z0-9_:.-]*)\s*\{?(.*)$')


def reaching_functions(text):
    """-> (names of functions whose body has a direct-reach line, True if a reaching line sits OUTSIDE every function).
    Handles one-line bodies (`f() { cmd; }`) and multi-line bodies closed by a `}` at the opening indent."""
    names, toplevel, cur, indent = set(), False, None, ''
    for l in text.split('\n'):
        if cur is None:
            m = FUNC_START.match(l)
            if m:
                name = m.group(2) or m.group(5); rest = m.group(3) if m.group(2) else m.group(6)
                ind = m.group(1) if m.group(2) else m.group(4)
                if rest is not None and rest.rstrip().endswith('}') and rest.strip() != '':
                    if direct_reach(strip_comment(rest)): names.add(name)      # a one-line function
                else:
                    cur, indent = name, ind or ''
                    if rest and direct_reach(strip_comment(rest)): names.add(name)
                continue
            if not l.lstrip().startswith('#') and direct_reach(strip_comment(l)): toplevel = True
        else:
            if l.rstrip() == indent + '}': cur = None; continue
            if not l.lstrip().startswith('#') and direct_reach(strip_comment(l)): names.add(cur)
    return names, toplevel


def calls_any(text, names):
    pat = re.compile(r'(?<![A-Za-z0-9_])(%s)(?![A-Za-z0-9_])' % '|'.join(re.escape(n) for n in sorted(names))) if names else None
    return bool(pat and any(pat.search(strip_comment(l)) for l in code_lines(text)))


def resolves(rel, tail, cand):
    """Is `cand` the file that `tail` (sourced from `rel`) names? A bare name must sit beside the sourcing file."""
    if '/' not in tail: return os.path.dirname(cand) == os.path.dirname(rel) and os.path.basename(cand) == tail
    return cand == tail or cand.endswith('/' + tail)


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


def scan(root, listfile, terminal=()):
    """-> {rel: (text, path, kinds)} for every candidate, by direct reach then the SRC fixed point."""
    files = {}
    for rel in list_files(root, listfile):
        if not rel.endswith('.sh') or rel in EXCLUDE or not PATHSEL.search(rel): continue
        p = os.path.join(root, rel)
        if not os.path.isfile(p): continue
        try: files[rel] = (open(p, errors='replace').read(), p)
        except OSError: continue
    cands = {rel: set(direct_reach(t)) for rel, (t, _) in files.items()}
    cands = {k: v for k, v in cands.items() if v}
    srcs = {rel: sourced_tails(t) for rel, (t, _) in files.items()}
    rf = {}
    changed = True
    while changed:
        changed = False
        live = [c for c in cands if c not in terminal]   # a file classed HH/INERT does not pass reach on to its caller
        for rel in files:
            if rel in cands: continue
            for tl in srcs[rel]:
                hit = False
                for c in live:
                    if c == rel or not resolves(rel, tl, c): continue
                    if c not in rf: rf[c] = reaching_functions(files[c][0])
                    fn, top = rf[c]
                    # reach passes on when the library reaches at top level (sourcing it runs it) or the caller
                    # mentions a function of it that reaches; a library that merely CONTAINS a reaching function
                    # does not make every sourcing test a candidate
                    if top or calls_any(files[rel][0], fn): hit = True; break
                if hit: cands[rel] = {'SRC'}; changed = True; break
    return {rel: (files[rel][0], files[rel][1], k) for rel, k in cands.items()}


def probe_hh(root, rel, timeout):
    """Run an HH file to its hh_init under a decoy environment; return (ok, why)."""
    base = tempfile.mkdtemp(prefix='hh-probe.')
    try:
        pre = os.path.join(base, 'preguard'); os.makedirs(pre); home = os.path.join(base, 'home'); os.makedirs(home)
        tmp = os.path.join(base, 'tmp'); os.makedirs(tmp); log = os.path.join(base, 'preguard.log'); open(log, 'w').close()
        for c in FULLSET:
            with open(os.path.join(pre, c), 'w') as f:
                f.write('#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "%s"\nexit 97\n' % (c, log))
            os.chmod(os.path.join(pre, c), 0o755)
        proof = os.path.join(base, 'proof')
        env = {'HOME': home, 'PATH': pre + ':/usr/local/bin:/usr/bin:/bin', 'TMPDIR': tmp, 'HH_CENSUS_PROBE': proof,
               'HH_CENSUS_REQUIRE_STUBS': ' '.join(FULLSET), 'HH_CENSUS_REQUIRE_UNSET': ' '.join(UNSET_VARS),
               'LANG': 'C.UTF-8'}
        for v in UNSET_VARS: env[v] = '/decoy/' + v          # the helper must clear every one of them
        env['npm_config_cache'] = '/decoy/npm'; env['XDG_CONFIG_HOME'] = '/decoy/xdg'
        try:
            r = subprocess.run(['bash', '-c', 'printf %s "$$" > "$HH_CENSUS_PROBE.arm"; exec bash "$1"', 'hh-probe', os.path.join(os.path.abspath(root), rel)], cwd=tmp, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout, start_new_session=True)
        except subprocess.TimeoutExpired:
            return False, 'the file did not reach hh_init within %ds' % timeout
        calls = open(log).read().strip()
        if calls: return False, 'a guarded CLI was reached BEFORE hh_init (%s)' % calls.split('\n')[0][:80]
        if not os.path.isfile(proof):
            return False, 'hh_init was never reached at run time (rc=%d; in an uncalled function, after exit, or refused): %s' % (
                r.returncode, r.stdout.decode(errors='replace').strip().split('\n')[-1][:100] if r.stdout else '')
        kv = dict(l.split('=', 1) for l in open(proof).read().split('\n') if '=' in l)
        sb = os.path.realpath(kv.get('HH_SB', ''))
        if not sb or not (sb + '/').startswith(os.path.realpath(tmp) + '/') or sb == os.path.realpath(tmp):
            return False, 'sandbox [%s] is not a directory inside the scratch dir' % sb
        if os.path.realpath(kv.get('HOME', '')) != os.path.join(sb, 'callerhome'): return False, 'HOME [%s] is not <sandbox>/callerhome' % kv.get('HOME')
        stubs = kv.get('STUBS')
        if stubs not in ('0', '1'): return False, 'proof lacks STUBS'
        if stubs == '1':
            bad = [c for c in FULLSET if kv.get('stub:' + c) != 'guard']
            if bad: return False, 'no guard stub resolves first for: %s' % ' '.join(bad)
        bad = [v for v in UNSET_VARS if kv.get('cfg:' + v) != 'unset']
        if bad: return False, 'config variable(s) survived the sandbox: %s' % ' '.join(bad)
        if kv.get('ASSERT') != 'ok': return False, 'proof lacks the helper assertion'
        if kv.get('TOP') != 'yes': return False, 'hh_init ran outside the top-level shell (TOP=%s): its HOME dies with that process' % kv.get('TOP')
        if r.returncode != 87: return False, 'the probe did not stop the file at hh_init (rc=%d, want 87): a stray or unarmed probe cannot pass a suite' % r.returncode
        return True, ''
    finally:
        if os.path.realpath(base).startswith(os.path.realpath(tempfile.gettempdir()) + '/hh-probe.') or base.startswith(tempfile.gettempdir()):
            shutil.rmtree(base, ignore_errors=True)


def read_baseline(path):
    names = {}
    for ln in open(path).read().split('\n'):
        if not ln.strip() or ln.startswith('#'): continue
        f = ln.split('\t')
        if len(f) != 2 or f[0] not in ('OWED', 'LIVE'): raise ValueError('malformed baseline line: %r' % ln[:80])
        if f[1] in names: raise ValueError('duplicate baseline name: %s' % f[1])
        names[f[1]] = f[0]
    return names


def main(argv):
    root = census = listfile = baseline = prev = None
    timeout = 40
    only_candidates = '--candidates' in argv
    argv = [a for a in argv if a != '--candidates']
    i = 1
    while i < len(argv):
        k = argv[i]
        if k in ('--root', '--census', '--list', '--baseline', '--prev-baseline', '--probe-timeout') and i + 1 < len(argv):
            v = argv[i + 1]
            if k == '--root': root = v
            elif k == '--census': census = v
            elif k == '--list': listfile = v
            elif k == '--baseline': baseline = v
            elif k == '--prev-baseline': prev = v
            else: timeout = int(v)
            i += 2
        else: print('usage: hermetic_census.py --root DIR --census FILE --baseline FILE [--prev-baseline FILE] [--list FILE]', file=sys.stderr); return 2
    if only_candidates and root:
        for rel, (_, _, k) in sorted(scan(root, listfile).items()): print('%s\t%s' % (rel, ','.join(sorted(k))))
        return 0
    if not root or not census or not os.path.isfile(census):
        print('BLIND: census file missing or unreadable'); return 2
    if not baseline or not os.path.isfile(baseline):
        print('BLIND: baseline file missing or unreadable'); return 2
    try: base = read_baseline(baseline)
    except ValueError as e: print('BLIND: ' + str(e)); return 2
    prevn = None
    if prev:
        if not os.path.isfile(prev): print('BLIND: --prev-baseline file unreadable'); return 2
        try: prevn = read_baseline(prev)
        except ValueError as e: print('BLIND: previous ' + str(e)); return 2
    rows, counts = {}, {}
    for ln in open(census).read().split('\n'):
        m = re.match(r'#(OWED|LIVE)_COUNT=(.*)$', ln)
        if m:
            try: counts[m.group(1)] = int(m.group(2))
            except ValueError: print('BLIND: bad #%s_COUNT' % m.group(1)); return 2
            continue
        if not ln.strip() or ln.startswith('#'): continue
        f = ln.split('\t')
        if len(f) < 4: print('FAIL: malformed census row: %r' % ln[:80]); return 1
        if f[0] in rows: print('FAIL: duplicate census row: %s' % f[0]); return 1
        rows[f[0]] = f
    if 'OWED' not in counts or 'LIVE' not in counts: print('BLIND: census lacks #OWED_COUNT= / #LIVE_COUNT= header'); return 2
    cands = scan(root, listfile, {k for k, r in rows.items() if r[1] in ('HH', 'INERT')})
    if not cands: print('BLIND: no candidate script found (a scan that cannot see is not a PASS)'); return 2
    bad, seen = [], set()
    for rel, (text, p, kinds) in sorted(cands.items()):
        seen.add(rel)
        r = rows.get(rel)
        if r is None: bad.append('%s: candidate (%s) with NO census row; classify it' % (rel, ','.join(sorted(kinds)))); continue
        cls = r[1]
        if cls not in CLASSES: bad.append('%s: unknown class %r' % (rel, cls)); continue
        if cls == 'HH':
            if not has_helper(text): bad.append('%s: class HH but it does not source hermetic_home.sh and call hh_init on a code line' % rel)
            else:
                ok, why = probe_hh(root, rel, timeout)
                if not ok: bad.append('%s: class HH but the run-time proof failed: %s' % (rel, why))
        if cls in ('INERT', 'LIVE') and r[2] != sha(p): bad.append('%s: class %s but the file changed since its review (sha256 drift); re-review and update the row' % (rel, cls))
        if cls == 'LIVE' and not r[3].startswith('live leg:'): bad.append('%s: class LIVE needs a note starting "live leg:" that states why' % rel)
        if cls in ('OWED', 'LIVE') and base.get(rel) != cls: bad.append('%s: class %s is not in the baseline (a new %s needs a recorded operator decision)' % (rel, cls, cls))
    for rel in rows:
        if rel not in seen: bad.append('%s: stale census row (file absent or no longer a candidate)' % rel)
    n = {c: sum(1 for r in rows.values() if r[1] == c) for c in CLASSES}
    for rel, c in base.items():
        if rows.get(rel, [None, None])[1] != c: bad.append('%s: the baseline lists it as %s but its census row is %s; remove the baseline line (adoption must shrink it)' % (rel, c, rows.get(rel, [None, 'absent'])[1]))
    for c in ('OWED', 'LIVE'):
        if counts[c] != n[c]: bad.append('#%s_COUNT=%d but the census has %d %s rows (the count must be exact)' % (c, counts[c], n[c], c))
    if prevn is not None:
        added = sorted((c, rel) for rel, c in base.items() if prevn.get(rel) != c)
        if added:
            # F-S1-7: growth of the baseline is an OPERATOR decision. The baseline must carry `#OPERATOR_ACK=<id>:<sha8>` where <id> is the
            # operator's recorded decision id and <sha8> the first 8 hex of sha256 of the added `CLASS<TAB>path` lines (sorted, newline-joined).
            # The id is never invented here: with no matching line the gate refuses and prints the digest the operator must acknowledge.
            digest = hashlib.sha256('\n'.join('%s\t%s' % x for x in added).encode()).hexdigest()[:8]
            acks = [ln for ln in open(baseline).read().split('\n') if ln.startswith('#OPERATOR_ACK=')]
            good = [a for a in acks if re.match(r'^#OPERATOR_ACK=[A-Za-z0-9._-]+:' + digest + r'$', a)]
            if not good:
                for c, rel in added: bad.append('%s: new in the baseline (%s) compared with the previous baseline' % (rel, c))
                bad.append('baseline grew by %d name(s) and carries no matching `#OPERATOR_ACK=<operator-decision-id>:%s` line: adding it is an operator decision (an adopted script also cannot be swapped for a new one)' % (len(added), digest))
    if bad:
        for b in bad: print('FAIL: ' + b)
        print('CENSUS FAIL candidates=%d HH=%d INERT=%d LIVE=%d OWED=%d' % (len(cands), n['HH'], n['INERT'], n['LIVE'], n['OWED'])); return 1
    print('CENSUS PASS candidates=%d HH=%d INERT=%d LIVE=%d OWED=%d (baseline %d)' % (len(cands), n['HH'], n['INERT'], n['LIVE'], n['OWED'], len(base))); return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
