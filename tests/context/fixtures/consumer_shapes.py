#!/usr/bin/env python3
"""tests/context/fixtures/consumer_shapes.py

Purpose : table-driven shape runner of tests/context/test_consumer_mode_shapes.sh (context-efficiency WP12 follow-ups, round 2).
          (1) 161 hook-command shapes: each command is EXECUTED with bash in its own fixture whose hook file leaves a marker, then
          given to `consumer_mode.sh check`; the verdict must be "ok" only for a command that really ran the hook (soundness, no
          exception) and for exactly the closed templates (precision: everything else is refused, the documented safe side).
          (2) 36 fence shapes: whether the import line counts is compared with CommonMark (the verdict was computed once with a
          CommonMark parser and is pinned in consumer_shapes_data.py). (3) the exact-match table: tie of FILE to COMMAND, CRLF,
          a last row without a newline, a multi-line command, an event mismatch. (4) the registered path must exist (F2).
Usage   : consumer_shapes.py SCRIPT   (SCRIPT = scripts/context/consumer_mode.sh or a mutant copy)
Inputs  : consumer_shapes_data.py (the shapes), SCRIPT. Outputs: "ok"/"FAIL" per case and "RESULT: P passed, F failed".
Exit    : 0 all pass | 1 a case failed | 2 environment.
Side-effects: one mktemp sandbox (env -i, temporary HOME), removed at the end. Never touches a real project or HOME.
Deps    : python3 (standard library), bash, jq, nice.
Cross-refs: docs/scripts/test_consumer_mode_shapes.md, §11.4.224, §11.4.289 (fixture tests of the decision, not a live session).
Classification: universal (§11.4.17).
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from consumer_shapes_data import FENCE_SHAPES, HOOK_SHAPES, MUST_REFUSE, SAFE_REFUSALS  # noqa: E402

SCRIPT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else sys.exit(2)
BASE = tempfile.mkdtemp(prefix='cshapes.', dir=os.environ.get('TMPDIR') or '/tmp')
HOME = os.path.join(BASE, 'home')
os.makedirs(HOME)
ENV = {'PATH': '/usr/bin:/bin', 'HOME': HOME, 'TMPDIR': BASE, 'LC_ALL': 'C'}
REL = 'submodules/constitution'
IMP = '@' + REL + '/CLAUDE.md'
HEAD = '## INHERITED FROM ' + REL + '/CLAUDE.md\n\n'
H = 'scripts/context/hooks/a.sh'
Q = '"$CLAUDE_PROJECT_DIR/' + REL + '/' + H + '"'
RL = REL + '/' + H
P = F = 0
N = 0


def ok(msg):
    global P
    P += 1
    print('ok   ' + msg)


def bad(msg):
    global F
    F += 1
    print('FAIL ' + msg)


def w(path, text):
    with open(path, 'w', newline='') as f:
        f.write(text)


def mk(claude, cmd=None, cmd2=None, table=None, form='core'):
    """A consumer fixture; returns its root. cmd is registered for SessionStart and (cmd2 or cmd) for PreToolUse."""
    global N
    N += 1
    r = '%s/c%d' % (BASE, N)
    c = '%s/%s' % (r, REL)
    for d in ('carriers/full', 'config', 'scripts/context/hooks'):
        os.makedirs('%s/%s' % (c, d))
    w(c + '/Constitution.md', '#\n')
    w(c + '/carriers/full/CLAUDE.full.md', '# full\n')
    w(c + '/CLAUDE.md', '# full\n')
    w(c + '/config/carrier_forms.tsv', 'CLAUDE.md\t%s\tx\n' % form)
    if table is not None:
        w(c + '/config/ctx_hook_commands.tsv', table)
    for h in ('a.sh', 'p.sh'):
        p = '%s/scripts/context/hooks/%s' % (c, h)
        w(p, '[ -n "$RAN" ] && : >"$RAN"\nexit 0\n')
        os.chmod(p, 0o755)
    w(c + '/scripts/context/hooks/h.py', 'import os\nif os.environ.get("RAN"): open(os.environ["RAN"], "w").close()\n')
    w(c + '/scripts/context/hooks/h.js', 'if (process.env.RAN) require("fs").writeFileSync(process.env.RAN, "");\n')
    w(c + '/scripts/context/other.sh', 'exit 0\n')
    w(c + '/scripts/context/hooks/b.bash', 'exit 0\n')
    w(c + '/scripts/context/hooks/a.sh.bak', 'exit 0\n')
    os.symlink('a.sh', c + '/scripts/context/hooks/lnk.sh')
    os.symlink('gone.sh', c + '/scripts/context/hooks/dang.sh')
    w(r + '/CLAUDE.md', claude)
    if cmd is not None:
        os.makedirs(r + '/.claude')
        hooks = {e: [{'hooks': [{'type': 'command', 'command': x}]}] for e, x in (('SessionStart', cmd), ('PreToolUse', cmd2 or cmd))}
        with open(r + '/.claude/settings.json', 'w') as f:
            json.dump({'hooks': hooks}, f)
    return r


def check(r):
    p = subprocess.run(['nice', '-n', '15', 'bash', SCRIPT, 'check', '--root', r], env=ENV, stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=120)
    return p.returncode


def pin(r):
    p = subprocess.run(['bash', SCRIPT, 'pin-full', '--root', r], env=ENV, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
    return p.returncode


TABLE = ''.join('%s\tbash "$CLAUDE_PROJECT_DIR/{REL}/%s"\t%s\n' % (e, H, H) for e in ('SessionStart', 'PreToolUse'))
PREFIX = r'(?:timeout [1-9][0-9]*[smhd]? )?(?:bash|sh|python3|node) '
# the oracle of PRECISION, written independently of the script: the closed templates, pointing at the declared hook file
VAR = r'(?:\$CLAUDE_PROJECT_DIR|\$\{CLAUDE_PROJECT_DIR\})'
TEMPLATE = re.compile('^' + PREFIX + '(?:"' + VAR + '/' + re.escape(RL) + '"|' + VAR + '/' + re.escape(RL) + '|' + re.escape(RL) + ')$')


def expand(c):
    return c.replace('@@Q@@', Q).replace('@@RL@@', RL).replace('@@h@@', H)


def hook_shapes():
    seen_ok = seen_refuse = 0
    for raw in HOOK_SHAPES:
        c = expand(raw)
        r = mk(HEAD + IMP + '\n', c, table=TABLE)
        ran = r + '/RAN'
        env = dict(ENV, CLAUDE_PROJECT_DIR=r, RAN=ran, SHELL='/bin/bash')
        subprocess.run(['bash', '-c', c], env=env, cwd=r, stdin=subprocess.DEVNULL, capture_output=True, timeout=30)
        if '&' in c:
            time.sleep(0.2)
        did_run = os.path.exists(ran)
        got = check(r) == 0
        want = did_run and bool(TEMPLATE.match(c))
        label = raw.replace('\n', '\\n')[:90]
        if got and not did_run:
            bad('SOUNDNESS: accepted a command that does not run the hook: %r' % label)
        elif got != want:
            bad('precision: %r ran=%s accepted=%s expected=%s' % (label, did_run, got, want))
        else:
            ok('hook shape %s: %r' % ('accepted' if got else 'refused', label))
        seen_ok += got
        seen_refuse += (not got)
    # the oracle must see both outcomes (a runner that never sees an accept proves nothing)
    (ok if seen_ok >= 3 and seen_refuse >= 100 else bad)('the shape table holds accepted (%d) and refused (%d) commands' % (seen_ok, seen_refuse))


AWKS = [a for a in ('gawk', 'mawk') if shutil.which(a, path='/usr/bin:/bin:/usr/local/bin')]
if len(AWKS) < 2:
    print('note: only %s found; the other awk dialect is not exercised here' % (AWKS or 'no awk variant'))
CUR_AWK = ''


def use_awk(name):
    """Put an `awk` symlink to the named variant first on the sandbox PATH (None: the system awk again)."""
    global CUR_AWK
    d = os.path.join(BASE, 'awkbin')
    shutil.rmtree(d, ignore_errors=True)
    if name:
        os.makedirs(d)
        os.symlink(shutil.which(name, path='/usr/bin:/bin:/usr/local/bin'), os.path.join(d, 'awk'))
        ENV['PATH'] = d + ':/usr/bin:/bin'
    else:
        ENV['PATH'] = '/usr/bin:/bin'
    CUR_AWK = name or ''


def fence_shapes():
    for name, body, visible in FENCE_SHAPES:
        t = HEAD + body.replace('@@IMP@@', IMP) + '\nend\n'
        r = mk(t, None)
        # pin-full swaps the thin import line when the import counts (exit 0); with no counted import there is nothing to pin (exit 2)
        got_visible = pin(r) == 0
        if name in MUST_REFUSE:
            (ok if not got_visible else bad)('fence shape %s [%s]: the documented refusal still holds' % (name, CUR_AWK))
            continue
        if got_visible == visible:
            ok('fence shape %s [%s]: import %s' % (name, CUR_AWK, 'counts' if visible else 'is inside code'))
        elif got_visible and not visible:
            bad('fence shape %s: FALSE OK (an import inside code counted)' % name)
        elif name in SAFE_REFUSALS:
            ok('fence shape %s: safe-side refusal (documented)' % name)
        else:
            bad('fence shape %s: false refusal (a real import did not count)' % name)


def exact_cases():
    def row(c, f=H, ev=('SessionStart', 'PreToolUse')):
        return ''.join('%s\t%s\t%s\n' % (e, c, f) for e in ev)
    T = 'bash -c "{REL}/%s"' % H
    X = 'bash -c "%s/%s"' % (REL, H)
    cases = [
        ('exact form', 0, row(T), X, None),
        ('one character changed', 1, row(T), X + ' ', None),
        ('case', 1, row(T), X.replace('bash', 'Bash'), None),
        ('declared for SessionStart only', 1, row(T, ev=('SessionStart',)), X, None),
        ('event swapped (a row for another event)', 1, 'SessionStart\t%s\t%s\nPreToolUse\tq x\t%s\n' % (T, H, H), X, X),
        ('file missing', 1, row(T, 'scripts/none.sh'), X, None),
        ('empty FILE', 1, row(T, ''), X, None),
        ('FILE is a directory', 1, row(T, 'scripts'), X, None),
        ('commented rows', 1, row(T).replace('Se', '#Se').replace('Pre', '#Pre'), X, None),
        ('last row without a newline', 0, row(T)[:-1], X, None),
        ('CRLF table', 0, row(T).replace('\n', '\r\n'), X, None),
        ('FILE not tied to COMMAND (true / Constitution.md)', 1, row('true', 'Constitution.md'), 'true', None),
        ('FILE with ..', 1, row('true', '../../CLAUDE.md'), 'true', None),
        ('FILE with .. that resolves to an existing file, tied to the command', 1, row('bash -c "{REL}/scripts/../%s"' % H, 'scripts/../' + H), 'bash -c "%s/scripts/../%s"' % (REL, H), None),
        ('FILE absolute that resolves under the constitution, tied to the command', 1, row('bash -c "{REL}//%s"' % H, '/' + H), 'bash -c "%s//%s"' % (REL, H), None),
        ('FILE absolute', 1, row('true', '/etc/passwd'), 'true', None),
        ('empty table', 1, '', X, None),
        ('a multi-line command whose last line is the declared form', 1, row(T), 'exit 0\n' + X, None),
        ('a here-document that holds the declared form', 1, row(T), 'cat <<E\n' + X + '\nE', None),
        ('the declared form followed by a second line', 1, row(T), X + '\nexit 0', None),
        ('the unexpanded {REL} registered', 1, row(T), T, None),
    ]
    cases.append(('R2-7 FILE a.sh tied by a command that names a.sh.bak (a substring, not the file)', 1, row('bash "{REL}/%s.bak"' % H), 'bash "%s/%s.bak"' % (REL, H), None))
    cases.append(('R4 FILE a.sh not tied by a command whose path follows a letter (x<REL>/a.sh)', 1, row('bash "x{REL}/%s"' % H), 'bash "x%s/%s"' % (REL, H), None))
    cases.append(('R6 FILE a.sh not tied by a command whose path continues with a slash (a.sh/x)', 1, row('bash "{REL}/%s/x"' % H), 'bash "%s/%s/x"' % (REL, H), None))
    cases.append(('R2-7 FILE tied by the whole token (control)', 0, row('bash "{REL}/%s"' % H), 'bash "%s/%s"' % (REL, H), None))
    for name, want, table, c, c2 in cases:
        r = mk(HEAD + IMP + '\n', c, c2, table)
        got = check(r)
        (ok if got == want else bad)('exact table: %s (want %d, got %d)' % (name, want, got))


def hook_files():
    # F2: the registered path must exist relative to the project root as the hook runs
    r = mk(HEAD + IMP + '\n', 'bash ' + H, table=TABLE)   # constitution-relative path: exits 127 from the project root
    p = subprocess.run(['bash', '-c', 'bash ' + H], cwd=r, env=ENV, capture_output=True)
    (ok if p.returncode == 127 and check(r) == 1 else bad)('F2 a constitution-relative path (exit %d from the project root) is refused' % p.returncode)
    r = mk(HEAD + IMP + '\n', 'bash ' + RL, table=TABLE)
    p = subprocess.run(['bash', '-c', 'bash ' + RL], cwd=r, env=dict(ENV, RAN=r + '/RAN'), capture_output=True)
    (ok if p.returncode == 0 and os.path.exists(r + '/RAN') and check(r) == 0 else bad)('F2 the real project-relative path runs the hook (exit 0) and is accepted')
    r = mk(HEAD + IMP + '\n', 'bash ' + RL, table=TABLE)
    os.remove('%s/%s/%s' % (r, REL, H))
    (ok if check(r) == 1 else bad)('F2 the registered path does not exist: refused')
    r = mk(HEAD + IMP + '\n', 'bash ' + RL, table='')   # a table that declares nothing
    (ok if check(r) == 1 else bad)('a table that declares nothing: templates are refused (a broken table is not "no table")')
    r = mk(HEAD + IMP + '\n', 'bash ' + RL)   # no table at all: the tolerant route
    (ok if check(r) == 0 else bad)('no table at all: the template with an existing project-relative file is accepted')
    # path forms that exist on disk but are outside the closed list (no table: only the template rules decide)
    for what, rel in (('a .. segment', '%s/scripts/context/hooks/../hooks/a.sh' % REL), ('a double slash', '%s/scripts//context/hooks/a.sh' % REL)):
        r = mk(HEAD + IMP + '\n', 'bash ' + rel)
        p = subprocess.run(['bash', '-c', 'bash ' + rel], cwd=r, env=dict(ENV, RAN=r + '/RAN'), capture_output=True)
        (ok if p.returncode == 0 and check(r) == 1 else bad)('F2 an existing path with %s runs but is refused (closed list, safe side)' % what)
    # an unquoted $CLAUDE_PROJECT_DIR in a root with a space would split: refused; the quoted form of the same root is accepted
    r0 = mk(HEAD + IMP + '\n', None)
    r = BASE + '/with space/p'
    os.makedirs(BASE + '/with space')
    shutil.copytree(r0, r, symlinks=True)
    for form, want in (('bash $CLAUDE_PROJECT_DIR/' + RL, 1), ('bash "$CLAUDE_PROJECT_DIR/' + RL + '"', 0)):
        os.makedirs(r + '/.claude', exist_ok=True)
        w(r + '/.claude/settings.json', json.dumps({'hooks': {e: [{'hooks': [{'type': 'command', 'command': form}]}] for e in ('SessionStart', 'PreToolUse')}}))
        (ok if check(r) == want else bad)('a project root with a space: %s (want %d)' % (form.split('/')[0], want))
    r = mk(HEAD + IMP + '\n', 'bash ' + RL, table=TABLE)
    w(r + '/.claude/settings.json', json.dumps({'hooks': {e: [{'hooks': [{'type': 'command', 'command': 'exit 0\nbash ' + RL}]}] for e in ('SessionStart', 'PreToolUse')}}))
    (ok if check(r) == 1 else bad)('a registered command of two lines is refused as a whole')
    # R2-5: the harness may reach the project through a symlink whose name holds a space: the unquoted expansion would split there
    r = mk(HEAD + IMP + '\n', 'bash $CLAUDE_PROJECT_DIR/' + RL, table=TABLE)
    os.symlink(r, BASE + '/ln with space')
    (ok if check(BASE + '/ln with space') == 1 else bad)('R2-5 an unquoted $CLAUDE_PROJECT_DIR reached through a symlink with a space is refused')
    (ok if check(r) == 0 else bad)('R2-5 the same fixture reached by its plain path is accepted')
    # R4 (n8): the project given as `.` while the shell sits in the symlink with a space: only the logical working directory (PWD) shows the space
    pl = subprocess.run(['bash', SCRIPT, 'check', '--root', '.'], env=dict(ENV, PWD=BASE + '/ln with space'), cwd=BASE + '/ln with space', stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
    (ok if pl.returncode == 1 else bad)('R4 an unquoted $CLAUDE_PROJECT_DIR with the root given as . inside a symlink with a space is refused (logical root)')
    # R2-7: a NUL byte in a registered command (a C string would end there) is refused
    r = mk(HEAD + IMP + '\n', 'bash ' + RL + '\x00 x', table=TABLE)
    (ok if check(r) == 1 else bad)('R2-7 a registered command with a NUL byte is refused')
    # R4 (w18): a NUL at the very end: bash `read` would drop it and leave an accepted command, so only the NUL test refuses it
    r = mk(HEAD + IMP + '\n', 'bash ' + RL + '\x00', table=TABLE)
    (ok if check(r) == 1 else bad)('R4 a registered command ending in a NUL byte is refused')
    # R2-3: an unreadable hook file does not run: refused (with and without a table)
    for tb in (TABLE, None):
        r = mk(HEAD + IMP + '\n', 'bash ' + RL, table=tb)
        os.chmod('%s/%s/%s' % (r, REL, H), 0)
        (ok if os.geteuid() == 0 or check(r) == 1 else bad)('R2-3 an unreadable hook file is refused (table=%s)' % ('yes' if tb else 'no'))


def interpreters():
    # the interpreter must fit the file: python3 with .py (runs), node with .js (runs where node is on the sandbox PATH), mismatches refused
    for intr, f in (('python3', 'h.py'), ('node', 'h.js')):
        rel = '%s/scripts/context/hooks/%s' % (REL, f)
        tab = ''.join('%s\t%s %s\t%s\n' % (e, intr, rel, 'scripts/context/hooks/' + f) for e in ('SessionStart', 'PreToolUse'))
        cmd = intr + ' "$CLAUDE_PROJECT_DIR/' + rel + '"'
        r = mk(HEAD + IMP + '\n', cmd, table=tab)
        if shutil.which(intr, path=ENV['PATH']) is None:
            ok('SKIP (%s is not on the sandbox PATH) interpreter fits file: %s' % (intr, f))
            continue
        p = subprocess.run(['bash', '-c', cmd], cwd=r, env=dict(ENV, CLAUDE_PROJECT_DIR=r, RAN=r + '/RAN'), capture_output=True)
        (ok if p.returncode == 0 and os.path.exists(r + '/RAN') and check(r) == 0 else bad)('%s runs %s and is accepted' % (intr, f))
    for cmd in ('bash "$CLAUDE_PROJECT_DIR/%s/scripts/context/hooks/h.py"' % REL, 'python3 "$CLAUDE_PROJECT_DIR/%s/scripts/context/hooks/a.sh"' % REL):
        tab = ''.join('%s\t%s\t%s\n' % (e, 'true %s/scripts/context/hooks/h.py %s/scripts/context/hooks/a.sh' % (REL, REL), 'scripts/context/hooks/' + ('h.py' if 'h.py' in cmd else 'a.sh')) for e in ('SessionStart', 'PreToolUse'))
        r = mk(HEAD + IMP + '\n', cmd, table=tab)
        (ok if check(r) == 1 else bad)('an interpreter that does not fit the file is refused: %s' % cmd.split('"')[0] + cmd.rsplit('/', 1)[-1])

    # v3: sh runs only .sh files; a .bash file needs bash (no table: the interpreter rule alone decides)
    for intr, want in (('bash', 0), ('sh', 1)):
        cmd = intr + ' "$CLAUDE_PROJECT_DIR/%s/scripts/context/hooks/b.bash"' % REL
        r = mk(HEAD + IMP + '\n', cmd)
        (ok if check(r) == want else bad)('%s with a .bash hook file is %s' % (intr, 'accepted' if want == 0 else 'refused'))

    # v6: a project-relative path may not start with a dot (no table, so only the closed template can refuse it)
    cmd = 'bash ./%s/scripts/context/hooks/a.sh' % REL
    r = mk(HEAD + IMP + '\n', cmd)
    (ok if check(r) == 1 else bad)('a path with a leading dot is refused when no table exists')
    cmd = 'bash %s/scripts/context/hooks/a.sh' % REL
    r = mk(HEAD + IMP + '\n', cmd)
    (ok if check(r) == 0 else bad)('control: the same path without the dot is accepted when no table exists')


def eol_cases():
    # R4: a heading inserted before a last-line import without a line end takes the file's own line end
    for name, first, want_cr in (('LF file', 'x\n', False), ('CRLF file', 'x\r\n', True)):
        r = mk(first + IMP, None)
        rc = pin(r)
        data = open(r + '/CLAUDE.md', 'rb').read()
        (ok if rc == 0 and ((b'\r' in data.split(IMP.encode())[0].split(b'\n', 1)[1]) == want_cr) else bad)('R4 %s: the inserted heading takes the file line end (rc %d)' % (name, rc))


def pointer_cases():
    # setup.sh's text pointer `> Base agent rules: <path>`: relative and absolute-under-the-root spellings are the same pointer
    for name, spell in (('relative', REL + '/CLAUDE.md'), ('absolute under the root', '@ROOT@/' + REL + '/CLAUDE.md')):
        r = mk('x\n', None, form='core')
        txt = '## INHERITED FROM %s/CLAUDE.md\n\n> Base agent rules: %s\n' % (REL, spell.replace('@ROOT@', r))
        w(r + '/CLAUDE.md', txt)
        p = subprocess.run(['bash', SCRIPT, 'check', '--root', r], env=ENV, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        (ok if p.returncode == 1 and 'text-pointer' in p.stdout + p.stderr else bad)('text pointer (%s) is recognised as inheritance by pointer (rc %d)' % (name, p.returncode))


try:
    hook_shapes()
    pointer_cases()
    eol_cases()
    interpreters()
    for _awk in AWKS:
        use_awk(_awk)
        fence_shapes()
    use_awk(None)
    exact_cases()
    hook_files()
finally:
    assert BASE.startswith('/') and os.path.basename(BASE).startswith('cshapes.')
    shutil.rmtree(BASE, ignore_errors=True)
print('RESULT: %d passed, %d failed' % (P, F))
sys.exit(1 if F else 0)
