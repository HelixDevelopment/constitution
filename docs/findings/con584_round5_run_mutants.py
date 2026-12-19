#!/usr/bin/env python3
"""Runs the round-5 mutants of docs/findings/con584_round5_mutants.json in a COPY of
scripts/workable-items (never in the tree), one exact-once replacement at a time, and
prints KILLED/SURVIVED per mutant. usage: run_mutants.py <copy-dir> <test-runner-script>
The runner is called as: <runner> ./cmd/workable-items -run <regexp> -count=1 -failfast
with the copy as its working tree (see the runner's own HOME/TMPDIR handling)."""
import json, os, shutil, subprocess, sys, pathlib
copy, runner = pathlib.Path(sys.argv[1]), sys.argv[2]
specs = json.load(open(pathlib.Path(__file__).with_suffix('.json').with_name('con584_round5_mutants.json')))
d = copy / 'cmd' / 'workable-items'
only = os.environ.get('MUT_IDS')  # optional: comma-separated ids to run
for m in specs:
    if only and m['id'] not in only.split(','):
        continue
    f = d / m['file']
    orig = f.read_text()
    assert orig.count(m['old']) == 1, (m['id'], orig.count(m['old']))
    f.write_text(orig.replace(m['old'], m['new']))
    try:
        r = subprocess.run([runner, './cmd/workable-items', '-run', m['tests'], '-count=1', '-failfast'], capture_output=True, text=True)
        tail = [l for l in (r.stdout + r.stderr).splitlines() if l.startswith(('--- FAIL', 'ok', 'FAIL'))][:3]
        print(m['id'], 'KILLED' if r.returncode != 0 else 'SURVIVED', tail, flush=True)
    finally:
        f.write_text(orig)
