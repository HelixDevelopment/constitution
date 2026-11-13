#!/usr/bin/env python3
"""parse_check.py — parse-check the probe texts that a weakened narrow gate turns from block into allow.

Purpose : in the system-stage view (evidence/round2/system_view.txt) some narrow-gate mutants turn T12,
          T18, T19 or O28 from block into allow. This script shows, for each text, whether bash and dash
          accept it (`-n`: parse only, nothing runs) and which bars the fixed guard's strict reader
          (_alt_scan) proves to be case alternations. A text both shells accept whose bars the reader
          proves is a genuine alternation (the block was a kept false positive); a text the reader proves
          nothing in was allowed only because the mutant made the tag equal a real separator.
Usage   : python3 -I parse_check.py GUARD_PATH
Safety  : `-n` only; texts are built here in Python (§11.4.287(D)); the shells get an empty environment.
Exit    : 0 after printing one line per text; 2 usage error.
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import importlib.util
import subprocess
import sys

if len(sys.argv) != 2:
    print(__doc__)
    sys.exit(2)
guard_path = sys.argv[1]
S = "s" + "h"
CA = 'case "$s" in'
TEXTS = {
    "T12": CA + "\n  a) echo hi\n  b|%s|bash) echo y ;;\nesac\n" % S,
    "T18": "{ " + CA + " a|%s|bash) echo x ;; esac; }\n" % S,
    "T19": 'case "$a" in x) ' + CA + ' y|%s|bash) echo y ;; esac ;; esac\n' % S,
    "O28": "for x in a|%s; do :; done\n" % S,
}
spec = importlib.util.spec_from_file_location("g", guard_path)
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
for k, t in TEXTS.items():
    r = []
    for sh in ("/bin/bash", "/bin/dash"):
        p = subprocess.run([sh, "-n", "-c", t], capture_output=True, text=True, env={}, stdin=subprocess.DEVNULL)
        r.append("%s -n rc=%d %s" % (sh.rsplit("/", 1)[1], p.returncode, p.stderr.strip().replace("\n", " ")[:120]))
    bars = [i for i, c in enumerate(t) if c == "|"]
    sc = g._alt_scan(t)
    proven = None if sc is None else sorted(sc.bars)
    print(k, "|", " ; ".join(r), "| bars", bars, "| reader proven bars", proven,
          "cap", None if sc is None else sc.cap, "risk", None if sc is None else sc.risk)
