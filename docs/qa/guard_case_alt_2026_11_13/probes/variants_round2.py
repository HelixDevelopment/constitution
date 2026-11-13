#!/usr/bin/env python3
"""variants_round2.py — round-2 own mutants (OM01-OM28) and fault injections (FI3-FI7) of the case-alternation fix.

Purpose : each OM is a one-place textual change that weakens one part of the round-2 labelling rule; the
          test file must FAIL against it (KILLED). The stage that killed it is recorded (unit: the
          in-process stage; system: guard verdicts on JSON payloads); a mutant killed in the unit stage is
          also run with CASEALT_STAGE=system, to show whether it is visible in verdicts as well.
          Each FI raises inside the new code; the guard must then fail closed: no probe that expects a
          block may be allowed unless the guard before the fix (BASE_GUARD) allows it too, and no invariant
          may be broken (genuine alternations may be blocked, that is the price). A fault that only brings
          back the BASE verdicts is reported with the list of probes it brings back.
Usage   : python3 -I variants_round2.py GUARD TEST_FILE WORKDIR OUT_TSV BASE_GUARD
Safety  : nothing here is executed by a shell; the test file sends every payload to the guard as JSON on
          stdin (§11.4.287(D)). Mutant copies are written to WORKDIR only.
Exit    : 0 every OM killed and every FI fail-closed, 1 otherwise, 2 usage error.
"""
import os
import re
import subprocess
import sys

M = [
    ("OM01", "_AltTrack.ok accepts any proven bar (no agreement, cap or event check)",
     '        return (self.agree and pos < self.cap and pos in self.bars and self.k > 0\n'
     '                and self.events[self.k - 1] == ("sep", pos, "|"))\n',
     "        return pos in self.bars\n"),
    ("OM02", "an event mismatch no longer stops the tracker",
     "            else:\n                self.agree = False\n", "            else:\n                self.k += 1\n"),
    ("OM03", "$( accepted inside an unquoted ${...}",
     '                if not quoted or t.startswith("$((", q):', '                if t.startswith("$((", q):'),
    ("OM04", "$[ ... ] accepted as a word",
     '        if t.startswith("$((", p) or t.startswith("$[", p):\n            self.stop(p, "arithmetic expansion")\n'
     '        if t.startswith("$(", p):\n            return',
     '        if t.startswith("$[", p):\n            return t.find("]", p) + 1 if "]" in t[p:] else self.stop(p, "x")\n'
     '        if t.startswith("$((", p):\n            self.stop(p, "arithmetic expansion")\n'
     '        if t.startswith("$(", p):\n            return'),
    ("OM05", "backtick accepted as a quoted word",
     '            if c == "`":\n                self.stop(p, "backtick")\n',
     '            if c == "`":\n                q = t.find("`", p + 1)\n                if q < 0:\n'
     '                    self.stop(p, "backtick")\n                plain, p = False, q + 1\n                continue\n'),
    ("OM06", "a parenthesis is skipped instead of stopping the reader",
     '            if c in "()":\n                self.stop(p, "parenthesis")\n',
     '            if c in "()":\n                p += 1\n                continue\n'),
    ("OM07", "a state risk no longer limits the labels",
     "    lim = sc.cap if sc.risk is None else min(sc.cap, sc.risk)", "    lim = sc.cap"),
    ("OM08", "the risky-text flags (alias, shopt, BASH_ENV, posix ...) are ignored",
     "    if any(w in low for w in _ALT_RISK_TEXT):\n        return None\n", ""),
    ("OM09", "_alt_body labels any body, proven or not",
     '    if _ALTCTX["off"] or body not in _ALTCTX["good"] or body in _ALTCTX["bad"]:', '    if _ALTCTX["off"]:'),
    ("OM10", "a middle pattern word is analysed as a command (F1)",
     '            if _CASE_WORD_RE.fullmatch(seg_text.strip(" \\t")):\n                return None, sep, False\n',
     '            if _CASE_WORD_RE.fullmatch(seg_text.strip(" \\t")):\n                return seg_text, sep, False\n'),
    ("OM11", "the arm body after the last pattern is dropped",
     "        return (m.group(1) if m.group(1).strip() else None), sep, False", "        return None, sep, False"),
    ("OM12", "labels in every nested text (eval, sh -c, heredoc, $( ))",
     "    alt = _alt_root(text, raw) if root else (_alt_body(text) if st.alt_body else None)",
     "    alt = _alt_root(text, raw)"),
    ("OM13", "comment events are not reported to the tracker",
     '                alt.note("com", i, bool(sub or bt))', "                pass"),
    ("OM14", "a line continuation bash keeps no longer stops the reader",
     "        bad = next((c for c in self.conts if c < stop and c not in self.genuine), None)", "        bad = None"),
    ("OM15", "newline and comment accepted inside $( )",
     '            if c in "\\n#(":\n                self.stop(p, "newline, comment or paren inside $(...)")',
     '            if c in "(":\n                self.stop(p, "newline, comment or paren inside $(...)")'),
    ("OM16", "no command word is a state risk by name",
     '_ALT_DENY = frozenset(("alias", "unalias", "eval", "source", ".", "shopt", "enable", "builtin", "fc"))',
     "_ALT_DENY = frozenset()"),
    ("OM17", "trap on any signal is no state risk",
     '                    self.mark_risk(pos, "trap on a signal that can fire while later text is parsed")',
     "                    pass"),
    ("OM18", "${NAME:=...} of a parse-changing name is no state risk",
     '            self.mark_risk(p, "${...} assigns a name that changes parsing")', "            pass"),
    ("OM19", "function bodies called at any depth get labels",
     "                ch.alt_body = depth == 0", "                ch.alt_body = True"),
    ("OM20", "the case header before the first pattern is not analysed",
     "            return (head if head.strip() else None), sep, False", "            return None, sep, False"),
    ("OM21", "separator events are not reported to the tracker",
     "                alt.note(\"sep\", i, run_sep)", "                pass"),
    ("OM22", "_AltTrack.ok ignores the cap",
     "        return (self.agree and pos < self.cap and pos in self.bars", "        return (self.agree and pos in self.bars"),
    ("OM23", "segment() labels on the narrow gate alone (strict reading not consulted)",
     "                    and alt is not None and alt.ok(i):", "                    and alt is not None:"),
    ("OM24", "segment() labels on the strict reading alone (narrow gate not consulted)",
     '            if run_sep == "|" and _case_alternation(segs, "".join(cur), prev_sep, text, j) \\\n'
     "                    and alt is not None and alt.ok(i):",
     '            if run_sep == "|" and alt is not None and alt.ok(i):'),
    ("OM25", "the second reading (arm bodies' cwd put back) is never requested",
     '            _ALT_ARM["moved"] = True  # see _ALT_ARM: run() also analyses the text with this cwd put back',
     "            pass"),
    ("OM26", "the second reading's findings are dropped",
     "                findings.extend(f for f in dict.fromkeys(extra) if f not in findings)", "                pass"),
    ("OM27", "the second reading keeps the arm bodies' cwd as well",
     '(arm and _ALT_ARM["restore"])', "False"),
    ("OM28", "every reading puts the arm bodies' cwd back (the R36 hole of the old reading comes back)",
     '(arm and _ALT_ARM["restore"])', "arm"),
]

FI = [
    ("FI3", "raise in _AltScan.code (reader fails: no labels)",
     '    def code(self):\n        t, n = self.t, self.n\n',
     '    def code(self):\n        raise RuntimeError("FI3 injected")\n        t, n = self.t, self.n\n'),
    ("FI4", "raise in _AltTrack.ok", "    def ok(self, pos):\n",
     '    def ok(self, pos):\n        raise RuntimeError("FI4 injected")\n'),
    ("FI5", "raise in _alt_statement",
     "    seg_text, sep = segs[k]\n    nxt = k + 1 < len(segs) and segs[k + 1][1] == CASE_ALT_SEP\n",
     '    raise RuntimeError("FI5 injected")\n    seg_text, sep = segs[k]\n'
     "    nxt = k + 1 < len(segs) and segs[k + 1][1] == CASE_ALT_SEP\n"),
    ("FI6", "raise in _alt_root",
     "    _ALTCTX.update(off=True, good=frozenset(), bad=frozenset())\n    low = raw.lower()\n",
     '    _ALTCTX.update(off=True, good=frozenset(), bad=frozenset())\n    raise RuntimeError("FI6 injected")\n'
     "    low = raw.lower()\n"),
    ("FI7", "raise where run() starts the second reading",
     "                extra = []\n", '                raise RuntimeError("FI7 injected")\n'),
]

ENV = {"PATH": "/usr/bin:/bin", "HOME": "/ho" + "me/casealt-user"}


def runtest(test, path, stage="all"):
    env = dict(ENV, GUARD=path, CASEALT_STAGE=stage, CASEALT_JOBS="3")
    p = subprocess.run([sys.executable, "-I", test], capture_output=True, text=True, env=env, timeout=3600)
    lines = p.stdout.splitlines()
    return p.returncode, (lines or [""])[-1], [l for l in lines if l.startswith("FAIL")]


def key(fail_line):
    """The probe key of a FAIL line: `FAIL [R36 label/Bash] rc=0 want=2` -> `R36/Bash`."""
    m = re.match(r"FAIL \[(\S+) .*/(\w+)\] rc=", fail_line)
    return "%s/%s" % m.groups() if m else fail_line


def main():
    if len(sys.argv) != 6:
        print(__doc__)
        return 2
    guard, test, work, out, base = sys.argv[1:]
    src = open(guard, encoding="utf-8").read()
    os.makedirs(work, exist_ok=True)
    rows, bad = [], 0
    for mid, desc, old, new in M:
        n = src.count(old)
        if n != 1:
            rows.append((mid, "NOT-APPLIED(%d)" % n, "-", desc, ""))
            bad += 1
            print("\t".join(rows[-1]), flush=True)
            continue
        path = os.path.join(work, "own_%s.py" % mid)
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        rc, last, fails = runtest(test, path)
        if rc == 0:
            rows.append((mid, "SURVIVED", "-", desc, last))
            bad += 1
        elif "unit stage FAILED" in last:
            src2, last2, fails2 = runtest(test, path, "system")
            sysv = "system also kills (%d)" % len(fails2) if src2 else "system does not kill"
            rows.append((mid, "KILLED", "unit; " + sysv, desc, (fails[0] if fails else last)[:150]))
        else:
            rows.append((mid, "KILLED", "system (%d)" % len(fails), desc, (fails[0] if fails else last)[:150]))
        print("\t".join(rows[-1]), flush=True)
    _rcb, _lastb, base_fails = runtest(test, base, "system")
    base_allowed = set(key(f) for f in base_fails if re.search(r"\] rc=(?!2 )\d+ want=2", f))
    for fid, desc, old, new in FI:
        n = src.count(old)
        if n != 1:
            rows.append((fid, "NOT-APPLIED(%d)" % n, "-", desc, ""))
            bad += 1
            print("\t".join(rows[-1]), flush=True)
            continue
        path = os.path.join(work, "own_%s.py" % fid)
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        rc, last, fails = runtest(test, path, "system")
        unsafe, as_base = [], []
        for f in fails:
            m = re.search(r"\] rc=(\d+) want=(\d+)", f)
            if m and m.group(2) == "2" and m.group(1) != "2":
                (as_base if key(f) in base_allowed else unsafe).append(f)
            m = re.search(r"with case rc=(\d+) .*without rc=(\d+)", f)
            if m and m.group(1) != "2" and m.group(2) == "2":
                unsafe.append(f)
        blocked_genuine = sum(1 for f in fails if re.search(r"rc=2 want=0", f))
        verdict = "FAIL-CLOSED" if not unsafe else "UNSAFE"
        bad += bool(unsafe)
        note = "; base verdict back on %d: %s" % (len(as_base), " ".join(sorted(set(key(f) for f in as_base)))) if as_base else ""
        rows.append((fid, verdict, "system: %d fails, %d genuine blocked%s" % (len(fails), blocked_genuine, note), desc,
                     (unsafe[0] if unsafe else last)[:150]))
        print("\t".join(rows[-1]), flush=True)
    with open(out, "w", encoding="utf-8") as fh:
        fh.write("id\tresult\tstage\tdescription\tevidence\n")
        for r in rows:
            fh.write("\t".join(r) + "\n")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
